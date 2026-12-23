$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
foreach($file in 'WindowsUpdates','System'){. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\$file.ps1")))}
function Log($s){}
function Start-Sleep {}
function Warn($s){$script:warning=$true}
function RestartNeeded {$control.Restart=$true}
function New-HBFinalSession {
    $session=[pscustomobject]@{}
    $session|Add-Member ScriptMethod CreateUpdateInstaller {return @{IsBusy=($case -eq 'busy');RebootRequiredBeforeInstallation=$false}}
    return $session
}
function Test-HBRebootPending {return ($case -eq 'reboot')}
function Invoke-HBPatchRounds($session,$kind,$optional){$script:extra=$kind}
function Scan($final){if(!$final){throw 'Expected final scan'}}
function Find-HBPatches($session,$kind,$optional){
    $script:queries+=$kind
    if($case -eq 'offline'){throw 'offline'}
    if($case -eq 'partial'){Warn 'partial'}
    if($case -eq 'cancelLate'){$control.Cancel=$true}
    if($kind -eq $case){@{Title='Pending'}}
    if($case -eq 'late' -and $kind -eq 'Driver' -and $queries.Length -gt 14 -and !$extra){@{Title='New driver'}}
    if($kind -eq 'Driver' -and !$optional){throw 'Missing optional scope'}
}
function Get-CimInstance($name){return @{Caption='Microsoft Windows 11 Pro';PartOfDomain=($case -eq 'domain')}}
function Get-ItemProperty($LiteralPath){
    if($LiteralPath -like '*CurrentVersion'){return @{EditionID=if($case -eq 'home'){'Core'}else{'Professional'}}}
    if($case -eq 'wsus'){return @{WUServer='managed'}}
    if($case -eq 'mdm'){return @{AllowAutoUpdate_ProviderSet=1}}
    if($LiteralPath -like '*\AU' -and $case -eq 'protected'){return @{AUOptions=4;NoAutoUpdate=0}}
    if($LiteralPath -like '*\AU' -and $case -eq 'readback'){return $null}
    return $script:reg[$LiteralPath]
}
function SetValue($path,$key,$value){
    if(!$reg[$path]){$reg[$path]=@{}}
    $reg[$path][$key]=$value
}
$tasks=@('wu','winpatch','optional','rescan','pending','canon:2900','setupManual')
foreach($case in 'normal','late','client','preview','failed','printer','missing','busy','cancel','cancelLate','reboot','offline','partial','Software','Driver','home','domain','wsus','mdm','protected','readback'){
    $extra=''
    $tech=$case -ne 'client';$mode=if($case -eq 'preview'){'preview'}else{'install'}
    $reg=@{};$warning=$false;$queries='';$errorText=''
    $control=@{Cancel=($case -eq 'cancel');Restart=$false}
    $results=@{wu=$true;winpatch=$true;rescan=$true;pending=$true;optional=$true;'canon:2900'=$true}
    if($case -eq 'failed'){$results.wu=$false}
    if($case -eq 'printer'){$results['canon:2900']=$false}
    if($case -eq 'missing'){$results.Remove('pending')}
    try{Complete-HBSetupUpdate $results}catch{$errorText=$_.Exception.Message}
    if($case -eq 'normal'){
        if($reg.Count -ne 2 -or $errorText -or $warning -or $queries -ne ('SoftwareDriver'*2)){throw "Manual transition failed $errorText"}
        foreach($row in $reg.Values){if($row.AUOptions -ne 2 -or $row.NoAutoUpdate -ne 0){throw 'Wrong policy'}}
    }elseif($case -eq 'late'){
        if($reg.Count -ne 2 -or $errorText -or $warning -or $queries -ne ('SoftwareDriver'*4) -or $extra -ne 'Driver'){throw "Late driver $errorText"}
    }elseif($case -eq 'readback'){
        if(!$errorText -or !$reg.Count){throw 'Missing readback'}
    }elseif($reg.Count){throw "Unexpected policy change $case"}
    if($case -eq 'reboot' -and !$control.Restart){throw 'Missing restart'}
    if($case -in 'failed','printer','missing','busy','cancel','cancelLate','reboot','partial','Software','Driver' -and !$warning){throw "Missing warning $case $errorText"}
    if($case -in 'offline','client','preview','protected' -and !$errorText){throw "Missing error $case"}
}
$engine=[IO.File]::ReadAllText("$base\src\Engine.ps1")
$fake=@'
function LocalSetup($item){if($item -eq 'pending' -and $req.Reboot){RestartNeeded}}
function Complete-HBSetupUpdate($state){if(!$state.wu -or !$state.winpatch -or !$state.pending){throw 'Order'}}
'@
foreach($reboot in $true,$false){
    $req=@{Tech=$true;Tasks=@('wu','winpatch','rescan','pending','setupManual','info');Mode='install';Options=@{};Packages='[]';Tweaks='{}';Reboot=$reboot}
    $ctrl=@{Cancel=$false;Restart=$false}
    $events=New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
    & ([scriptblock]::Create($engine.Replace('#modules',$fake))) $req $ctrl $events
    $done=@($events.ToArray() -match '^done\|')
    if($reboot -and ($done.Count -ne 4 -or !$ctrl.Restart)){throw 'Early handoff'}
    if(!$reboot -and $done.Count -ne 6){throw 'Missing handoff'}
}
'Setup Windows Update policy and resume checks OK'
