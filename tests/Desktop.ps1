$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
$src=[IO.File]::ReadAllText("$base\src\Desktop.ps1")
$src=$src.Replace("[Environment]::GetFolderPath('DesktopDirectory')",'$personal').Replace("[Environment]::GetFolderPath('CommonDesktopDirectory')",'$shared')
. ([scriptblock]::Create($src))
function Log($s){}
function Warn($s){$script:warning=$true}
function Get-CimInstance { @{PartOfDomain=$domain} }
function Get-ItemProperty { @{EditionID=$edition;AllowTelemetry=$prior} }
function SetValue($path,$name,$value){$script:values[$name]=$value}
function Get-ItemPropertyValue($LiteralPath,$Name){return $values[$Name]}
$domain=$false
foreach($edition in 'Core','Professional','Enterprise','Education'){
    foreach($build in 19045,26100){
        $values=@{};$warning=$false
        Set-HBPrivacy 'diagnosticMin' $build
        if($warning -or $values.Value -ne 'Deny' -or ($edition -ne 'Core' -and $values.LetAppsGetDiagnosticInfo -ne 2)){throw 'App diagnostics'}
        Set-HBPrivacy 'backgroundOff' $build
        $target=if($edition -in 'Enterprise','Education'){0}else{1}
        if($values.AllowTelemetry -ne $target -or $values.TailoredExperiencesWithDiagnosticDataEnabled -ne 0){throw "Diagnostics $edition"}
        if($edition -eq 'Core'){
            if($values.GlobalUserDisabled -ne 1 -or $warning -ne ($build -ge 22000)){throw 'Home'}
        }elseif($values.LetAppsRunInBackground -ne 2){throw 'Apps'}
    }
}
$values=@{};$domain=$true
Set-HBPrivacy 'diagnosticMin' 26100
Set-HBPrivacy 'backgroundOff' 26100
if($values.Count){throw 'Managed device'}
Set-HBChromeVietnamese
if($values.Count){throw 'Managed Chrome'}
$domain=$false
& {
    . ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\System.ps1")))
    function SetValue($path,$name,$value){$script:values[$name]=$value}
    function InstallApp($id){if($id -ne 'Google.Chrome'){throw 'Package'}}
    function Test-Path {return $true}
    function Get-ChildItem { @(@{PSPath='trayApp'},@{PSPath='shell'}) }
    function Get-ItemProperty($LiteralPath){
        if($LiteralPath -eq 'shell'){return @{IsPromoted=1;ExecutablePath='C:\Windows\explorer.exe'}}
        if($LiteralPath -eq 'trayApp'){return @{IsPromoted=1;ExecutablePath='example.exe'}}
        return @{CurrentBuildNumber=26100}
    }
    $control=@{Cancel=$false}
    foreach($mode in 'cache','refresh','install'){
        LocalSetup 'app:Google.Chrome'
        if(($mode -eq 'install') -ne ($values.ApplicationLocaleValue -eq 'vi')){throw "Chrome $mode"}
    }
    Set-HBTray 19045
    if($values.EnableAutoTray -ne 1 -or $values.DisableNotificationCenter -ne 1 -or $values.ContainsKey('IsPromoted')){throw 'Windows 10 tray'}
    LocalSetup 'compactTray'
    if($values.IsPromoted -ne 0 -or $values.ShowNotificationIcon -ne 0){throw 'Windows 11 tray'}
    . ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\StoreSetup.ps1")))
    $items=foreach($id in 'MSEdge','Microsoft.Copilot_8wekyb3d8bbwe!App','Explorer'){
        $entry=[pscustomobject]@{Name=$id;Path=$id;Pinned=$true}
        $entry|Add-Member ScriptMethod Verbs {
            if($this.Pinned){
                $verb=[pscustomobject]@{Name='Unpin from &taskbar';Target=$this}
                $verb|Add-Member ScriptMethod DoIt {$this.Target.Pinned=$false}
                $verb
            }
        }
        $entry
    }
    $fakeShell=[pscustomobject]@{}
    $fakeShell|Add-Member ScriptMethod Namespace {return $this}
    $fakeShell|Add-Member ScriptMethod Items {return $items}
    $fakeShell|Add-Member ScriptMethod ParseName {param($id) $items|Where-Object Path -eq $id}
    function New-Object($ComObject){if($ComObject -ne 'Shell.Application'){throw 'Shell'};return $fakeShell}
    function Start-Sleep {}
    Optimize-HBPins
    if($items[0].Pinned -or $items[1].Pinned -or !$items[2].Pinned -or $values.ShowCopilotButton -ne 0){throw 'Pins'}
}
$domain=$false;$prior=0;$edition='Professional'
Set-HBPrivacy 'diagnosticMin' 26100
if($values.ContainsKey('AllowTelemetry')){throw 'Overrode stricter setting'}
function Get-AppxPackage {if($present){@{Name='Cortana'}}}
function Get-ItemPropertyValue {return $values.AllowCortana}
function Get-ComputerRestorePoint {if($points){@{SequenceNumber=1}}}
function Disable-ComputerRestore($Drive,$Confirm){if($Drive -ne ($env:SystemDrive+'\')){throw 'Wrong drive'};$script:disabled++}
function Enable-ComputerRestore($Drive){if($Drive -ne ($env:SystemDrive+'\')){throw 'Wrong drive'};$script:enabled++}
$values=@{};$present=$false
Set-HBCortana
if($values.ContainsKey('AllowCortana')){throw 'Missing app'}
$present=$true;$edition='Core';$warning=$false
Set-HBCortana
if(!$warning -or $values.ContainsKey('AllowCortana')){throw 'Home Cortana'}
$edition='Professional'
Set-HBCortana
if($values.AllowCortana -ne 0 -or $values.ShowCortanaButton -ne 0){throw 'Cortana policy'}
$disabled=0;$enabled=0;$req=@{ConfirmRestoreOff=$true};$mode='install';$tasks=@('restoreOff')
$points=$true;Set-HBRestore 'restoreOff'
$points=$false;$domain=$true;Set-HBRestore 'restoreOff'
$domain=$false
foreach($case in 'preview','conflict','noConsent'){
    $req.ConfirmRestoreOff=$case -ne 'noConsent'
    $tasks=if($case -eq 'conflict'){@('restore','restoreOff')}else{@('restoreOff')}
    $mode=if($case -eq 'preview'){'preview'}else{'install'}
    $rejected=$false
    try{Set-HBRestore 'restoreOff'}catch{$rejected=$true}
    if(!$rejected){throw "Expected rejection $case"}
}
if($disabled -or $enabled){throw 'Unexpected restore setting'}
$req.ConfirmRestoreOff=$true
Set-HBRestore 'restoreOff'
Set-HBRestore 'restoreOn'
if($disabled -ne 1 -or $enabled -ne 1){throw 'Expected both restore actions'}
$personal=Join-Path $base ('obj\desktop-'+[guid]::NewGuid().ToString('N'))
$shared=Join-Path $personal 'Public'
$control=@{Cancel=$false}
function Find-HBApp($exe,$dirs){if($exe -ne 'Zalo.exe'){return $exe}}
function Shortcut($name,$path,$where){[IO.File]::WriteAllText("$personal\$name.lnk",$path)}
try{
    [void][IO.Directory]::CreateDirectory($shared)
    [IO.File]::WriteAllText("$shared\Word.lnk",'original')
    [IO.File]::WriteAllText("$personal\Excel.lnk",'original')
    Add-HBDesktopApps
    Add-HBDesktopApps
    if((Get-ChildItem $personal -File).Count -ne 6 -or (Test-Path "$personal\Word.lnk") -or (Test-Path "$personal\Zalo.lnk") -or [IO.File]::ReadAllText("$personal\Excel.lnk") -ne 'original'){throw 'Unexpected shortcut'}
    'Desktop and privacy fixtures OK'
}finally{
    if((Split-Path $personal) -eq (Join-Path $base 'obj') -and (Split-Path $personal -Leaf) -match '^desktop-[a-f0-9]{32}$'){[IO.Directory]::Delete($personal,$true)}
}
