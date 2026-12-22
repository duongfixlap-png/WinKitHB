param([string]$Fixture,[string]$Installer)
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. "$base\src\Packages.ps1"
function Get-WinRARPaths {return $script:paths}
$paths=@('C:\Missing\WinRAR.exe')
$script:installed=@('WinRAR 7.30 (64-bit)')
if(AppPresent 'RARLab.WinRAR'){throw 'Stale registry accepted'}
if($Fixture){
    $paths=@((Resolve-Path "$Fixture\WinRAR.exe").Path)
    $expected=Get-WinRARVersion (Resolve-Path $Installer).Path
    if(!$expected -or (Find-WinRAR).Version -ne $expected){throw 'Payload version mismatch'}
    "Verified extracted WinRAR $expected"
}
$id='RARLab.WinRAR'
$packages=@{$id=@{name='WinRAR'}}
$mode='install'
$opt=@{Force=$true}
$control=@{Cancel=$false}
function GetPackage($pkg,$refresh){return 'test.exe'}
function Get-WinRARVersion($file){return [version]'7.30.0'}
function Exec($file,$arguments){
    if($arguments -ne '-s1' -or $file -ne 'test.exe'){throw 'Wrong silent command'}
    $script:runs++
}
function Log($s){$script:lastLog=$s}
function Warn($s){$script:warningText=$s}
function Start-Sleep($Milliseconds){$script:delay+=$Milliseconds}
function Find-WinRAR {
    if($delay -ge $visible){return @{Version=$version;Path='D:\Apps\WinRAR.exe'}}
}
$runs=0;$delay=0;$visible=1500;$version=[version]'7.30.0'
InstallApp $id
if($runs -ne 1 -or $delay -ne 1500 -or $warningText -or $lastLog -notlike '*7.30.0*WinRAR.exe*'){throw 'Delayed detection'}
$opt.Force=$false
InstallApp $id
if($runs -ne 1){throw 'Existing installation not skipped'}
$delay=0;$visible=30000
InstallApp $id
if($delay -ne 20000 -or $warningText -notlike '*WinRAR.exe*' -or $runs -ne 2){throw 'Missing installation'}
$opt.Force=$true;$delay=0;$visible=0;$version=[version]'6.23.0'
InstallApp $id
if($warningText -notlike '*6.23.0*7.30.0*' -or $runs -ne 3){throw 'Stale version'}
$mode='refresh'
InstallApp $id
if($runs -ne 3){throw 'Installer ran in cache mode'}
'WinRAR checks OK'
