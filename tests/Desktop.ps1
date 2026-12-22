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
$domain=$false
foreach($edition in 'Core','Professional','Enterprise','Education'){
    foreach($build in 19045,26100){
        $values=@{};$warning=$false
        Set-HBPrivacy 'diagnosticMin' $build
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
