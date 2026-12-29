$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\WindowsUpdates.ps1")))
function Log($s){}
function Warn($s){$script:warning=$true}
function RestartNeeded {$script:restart=$true}
$control=@{Cancel=$false}
function Start-Sleep {}
foreach($blocked in @(
    @{Title='Dell, Inc. Driver Update (0.1.50.0)';DriverClass='System';DriverHardwareID='ACPI\Dell'},
    @{Title='Dell, Inc. Driver Update (0.1.50.0)';DriverClass='Firmware';DriverHardwareID='USB\A'},
    @{Title='Dell';DriverClass='System';DriverHardwareID='UEFI\RES_1'},
    @{Title='Dell';DriverClass='Extension';DriverHardwareID='PCI\A';BundledUpdates=@(@{Title='System BIOS'})},
    @{Title='Dell';DriverClass='System';DriverHardwareID='PCI\A';Categories=@(@{Name='Firmware'})}
)){
    if((Test-HBStandardPatch $blocked) -or (Test-HBDriver $blocked $true '') -or (Test-HBDriver $blocked $false '' $true)){throw 'Firmware accepted'}
    $rejected=$false
    try{Install-HBPatch $null $blocked}catch{$rejected=$_.Exception.Message -like '*BIOS*'}
    if(!$rejected){throw 'Missing final gate'}
}
if(Test-HBDriver @{Title='Dell, Inc. Driver Update';IsDownloaded=$true} $true ''){throw 'Unknown driver class'}
$net=@{Title='Intel - net - 23.160.0.4';DriverClass='Net';DriverHardwareID='PCI\VEN_8086';IsDownloaded=$true;Identity=@{UpdateID='net'}}
if(!(Test-HBDriver $net $false '')){throw 'Missing pending driver'}
$searcher=[pscustomobject]@{Online=$false}
$searcher|Add-Member ScriptMethod Search {param($criteria)
    if($criteria -match 'IsAssigned'){return @{ResultCode=2;Updates=@()}}
    return @{ResultCode=2;Updates=@($net,$blocked)}
}
$fake=[pscustomobject]@{}
$fake|Add-Member ScriptMethod CreateUpdateSearcher {return $searcher}
if(@(Find-HBPatches $fake 'Driver').Count -ne 1){throw 'Wrong driver search'}
$hpSoftware=foreach($kb in 'KB890830','KB5066791','KB4023057'){
    @{Title=$kb;Identity=@{UpdateID=$kb};IsDownloaded=$true}
}
$hpDrivers=foreach($class in 'Net','SCSIAdapter','Firmware'){
    @{Title="HP - $class";Identity=@{UpdateID=$class};IsDownloaded=$true;DriverClass=$class;DriverHardwareID="PCI\$class"}
}
$searcher|Add-Member -Force ScriptMethod Search {param($criteria)
    if($criteria -match 'IsAssigned'){
        if($scenario -in 'secondary','excluded'){throw 'secondary failure'}
        return @{ResultCode=2;Updates=@()}
    }
    if($this.Online){
        if($scenario -eq 'offline'){throw 'offline'}
        if($scenario -eq 'partial'){return @{ResultCode=3;Updates=@($hpSoftware[0])}}
        if($scenario -eq 'secondary'){return @{ResultCode=2;Updates=@($hpDrivers[0])}}
        if($scenario -eq 'excluded'){return @{ResultCode=2;Updates=@(@{Title='Firmware';Identity=@{UpdateID='Net'}})}}
        return @{ResultCode=2;Updates=@()}
    }
    if($criteria -match 'Driver'){return @{ResultCode=2;Updates=$hpDrivers}}
    return @{ResultCode=2;Updates=$hpSoftware+@(@{Title='Stale';Identity=@{UpdateID='old'}})}
}
foreach($scenario in 'empty','offline','secondary','partial','excluded'){
    $warning=$false
    if($scenario -in 'empty','offline','partial'){
        $found=@(Find-HBPatches $fake 'Software')
        if(($found.Title -join ',') -ne 'KB890830,KB5066791,KB4023057'){throw "HP software $scenario"}
    }
    if($scenario -ne 'partial'){
        $found=@(Find-HBPatches $fake 'Driver')
        $expected=if($scenario -eq 'excluded'){'SCSIAdapter'}else{'Net,SCSIAdapter'}
        if(($found.DriverClass -join ',') -ne $expected){throw "HP driver $scenario"}
    }
    if($warning -ne ($scenario -ne 'empty')){throw "Verification state $scenario"}
}
$pending=$net.Clone()
$pending.BrowseOnly=$true
$pending.Identity=@{UpdateID='win11';RevisionNumber=5}
$unloaded=$pending.Clone()
$unloaded.IsDownloaded=$false
$assignedOnly=$unloaded.Clone()
$assignedOnly.BrowseOnly=$false
$assignedOnly.Identity=@{UpdateID='assignedOnly';RevisionNumber=3}
$firmware=$pending.Clone()
$firmware.Title='HP Inc. - Firmware'
$firmware.Identity=@{UpdateID='fw';RevisionNumber=1}
$unknown=$pending.Clone()
$unknown.DriverClass=''
$searcher|Add-Member -Force ScriptMethod Search {param($criteria)
    $rows=@()
    if($criteria -match 'IsAssigned'){
        if($scenario -eq 'assignedOnly'){$rows=@($assignedOnly,$firmware)}
    }elseif($this.Online){
        if($scenario -in 'unloaded','cache','older'){$rows=@($unloaded)}
        if($scenario -eq 'both'){$rows=@($pending)}
        if($scenario -eq 'unknown'){$rows=@($unknown)}
    }else{
        if($scenario -in 'both','cache','local'){$rows=@($pending,$firmware)}
        if($scenario -eq 'older'){
            $older=$pending.Clone()
            $older.Identity=@{UpdateID='win11';RevisionNumber=4}
            $rows=@($older)
        }
    }
    return @{ResultCode=2;Updates=$rows}
}
foreach($scenario in 'local','both','unloaded','cache','older','assignedOnly','unknown'){
    $warning=$false
    $found=@(Find-HBPatches $fake 'Driver')
    $expected=if($scenario -in 'unloaded','older','unknown'){0}else{1}
    if($found.Count -ne $expected -or $warning -ne ($scenario -eq 'unknown')){throw "Windows 11 pending $scenario"}
    if($found.Count -and (($found[0].Title -match 'Firmware') -or (!$found[0].IsDownloaded -and $scenario -ne 'assignedOnly'))){throw "Wrong driver $scenario"}
}
& {
    function Install-HBPatch($session,$patch){
        if($patch.Identity.UpdateID -ne 'win11'){throw 'Unexpected driver'}
        $script:driverInstalls++
        $script:scenario='empty'
        return 'done'
    }
    $script:scenario='cache'
    $script:driverInstalls=0
    $script:warning=$false
    Invoke-HBPatchRounds $fake 'Driver'
    if($driverInstalls -ne 1 -or $script:warning){throw 'Pending driver installation and rescan'}
}
& {
    $driver=$unloaded.Clone()
    $driver.DriverClass='USBConnectorManager'
    $driver.EulaAccepted=$true
    $bios=$firmware.Clone()
    $bios.IsDownloaded=$false
    $script:trace=''
    $script:warning=$false
    $searcher|Add-Member -Force ScriptMethod Search {param($criteria)
        if($this.Online -and $criteria -match 'BrowseOnly=1' -and !$driver.IsInstalled){
            return @{ResultCode=2;Updates=@($driver,$bios,$driver)}
        }
        return @{ResultCode=2;Updates=@()}
    }
    $download=[pscustomobject]@{Updates=$null}
    $download|Add-Member ScriptMethod Download {
        if($this.Updates.Count -ne 1 -or $this.Updates[0].Identity.UpdateID -ne 'win11'){throw 'Wrong download'}
        $this.Updates[0].IsDownloaded=$true
        $script:trace+='D'
    }
    $installer=[pscustomobject]@{Updates=$null;AllowSourcePrompts=$true}
    $installer|Add-Member ScriptMethod Install {
        if(!$this.Updates[0].IsDownloaded){throw 'Download required'}
        $this.Updates[0].IsInstalled=$true
        $script:trace+='I'
        $result=[pscustomobject]@{RebootRequired=$false}
        $result|Add-Member ScriptMethod GetUpdateResult {return @{ResultCode=2}}
        return $result
    }
    $fake|Add-Member ScriptMethod CreateUpdateDownloader {return $download}
    $fake|Add-Member ScriptMethod CreateUpdateInstaller {return $installer}
    function New-Object($ComObject){
        if($ComObject -ne 'Microsoft.Update.UpdateColl'){throw 'Unexpected COM'}
        return ,([Collections.ArrayList]::new())
    }
    Invoke-HBPatchRounds $fake 'Driver' $true
    if($script:warning -or $trace -ne 'DI' -or !$driver.IsInstalled -or $bios.IsDownloaded){throw "Optional driver download/install $trace"}
}
if(!(Wait-HBInstaller @{IsBusy=$false})){throw 'Installer ready'}
$timedOut=$false
try{Wait-HBInstaller @{IsBusy=$true}}catch{$timedOut=$true}
if(!$timedOut){throw 'Busy installer'}
foreach($title in 'Cumulative Update Preview','Firmware','BIOS','Windows 11, version 25H2','Feature update to Windows 11','Insider preview'){
    if(Test-HBStandardPatch @{Title=$title}){throw $title}
}
if(Test-HBStandardPatch @{Title='Update';BrowseOnly=$true}){throw 'Optional'}
if(Test-HBStandardPatch @{Title='Windows';Categories=@(@{CategoryID='3689BDC8-B205-4AF4-8D4A-A63924C5E9D5'})}){throw 'Upgrade'}
if(!(Test-HBStandardPatch @{Title='2026-12 Cumulative Update for .NET Framework'})){throw 'Missing standard patch'}
function Find-HBPatches($session){
    $script:scans++
    if($scans -le 2 -or $case -in 'stuck','failure'){
        $id=if($case -in 'stuck','failure','retry'){1}else{$scans}
        [pscustomobject]@{Title="Update $id";Identity=@{UpdateID=$id;RevisionNumber=1};InstallationBehavior=@{CanRequestUserInput=$false}}
    }
}
function Install-HBPatch($session,$patch){
    $script:installs++
    if($case -eq 'restart'){return 'restart'}
    if($case -eq 'failure' -or ($case -eq 'retry' -and $installs -eq 1)){throw 'test'}
    return 'done'
}
foreach($case in 'normal','stuck','restart','failure','retry','cancel'){
    $scans=0;$installs=0;$restart=$false;$warning=$false;$control.Cancel=$case -eq 'cancel'
    Invoke-HBPatchRounds 'mock'
    switch($case){
        normal {if($scans -ne 3 -or $installs -ne 2 -or $warning){throw $case}}
        stuck {if($installs -ne 2 -or !$warning){throw $case}}
        restart {if(!$restart -or $installs -ne 1){throw $case}}
        failure {if(!$warning -or $installs -ne 2){throw $case}}
        retry {if($warning -or $installs -ne 2){throw $case}}
        cancel {if($scans -or $installs){throw $case}}
    }
}
'Windows Update fixtures OK'
