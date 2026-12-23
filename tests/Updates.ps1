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
    if($criteria -match 'IsAssigned'){throw 'secondary failure'}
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
