param([string]$Usb,[switch]$Online)
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
$release=Join-Path (Split-Path $base) 'Release'
$test=Join-Path $base ('obj\delivery-'+[guid]::NewGuid().ToString('N'))
$desktop=Join-Path $test 'Desktop'
[void][IO.Directory]::CreateDirectory($desktop)
$code=[IO.File]::ReadAllText("$base\obj\engine.ps1")
$code=$code.Replace('$env:LOCALAPPDATA ''Programs\MayTinhCuongHB''','$test ''Programs\MayTinhCuongHB''').Replace('[Environment]::GetFolderPath($where)','$desktop').Replace("[Environment]::GetFolderPath('DesktopDirectory')",'$desktop')
$reg='Software\HBTest'+[guid]::NewGuid().ToString('N')
$code=$code.Replace('$fontDir=Join-Path $env:windir ''Fonts''','$fontDir=Join-Path $test ''Fonts''').Replace('HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts',"HKCU:\$reg")
if(!$code.Contains('Join-Path $test ''Programs') -or !$code.Contains('$folder=$desktop') -or !$code.Contains('$fontDir=Join-Path $test') -or !$code.Contains("HKCU:\$reg")){throw 'Unsafe fixture'}
$assembly=[Reflection.Assembly]::Load([IO.File]::ReadAllBytes("$release\WinKitHB.exe"))
$stream=$assembly.GetManifestResourceStream('client')
$buffer=New-Object IO.MemoryStream
$stream.CopyTo($buffer);$stream.Dispose()
$manifest=[IO.File]::ReadAllText("$base\assets\fonts-hb.json")
$req=@{Tech=$true;Root=$test;Options=@{FontManifest=$manifest};Mode='install';Tasks=@('client');Packages='[]';Tweaks='{}';Client=$buffer.ToArray()}
$ctrl=@{Cancel=$false;Restart=$false}
function Test-DeliveryRun {
    $events=New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
    & ([scriptblock]::Create($code)) $req $ctrl $events
    $output=$events.ToArray()
    if(!($output -match '^done\|')){throw ($output -join ' ')}
    $output|Select-Object -Last 3
}
try{
    Test-DeliveryRun
    $shortcut=Join-Path $desktop 'Hỗ trợ - Máy Tính Cường HB.lnk'
    $dest=Join-Path $test 'Programs\MayTinhCuongHB\HoTroHB.exe'
    if(!(Test-Path -LiteralPath $shortcut) -or (Get-FileHash $dest).Hash -ne (Get-FileHash "$release\HoTroHB.exe").Hash){throw 'Wrong delivery'}
    [IO.File]::Delete($shortcut)
    Test-DeliveryRun
    if(!(Test-Path -LiteralPath $shortcut)){throw 'Missing shortcut'}
    $req.Tasks=@('fontfull')
    $req.Tech=[bool]$Usb
    if($Usb){$req.Root=$Usb}
    if(!$Usb -and !$Online){$code+=' ';$code=$code.Replace('function GetPackage($p,[bool]$refresh=$false){','function GetPackage($p,[bool]$refresh=$false){return "$release\Bo_Font_Full.zip";')}
    [void][IO.Directory]::CreateDirectory("$test\Fonts")
    [void][IO.File]::WriteAllText("$test\Fonts\arial.ttf",'protected')
    [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($reg).Dispose()
    Test-DeliveryRun
    if((Get-ChildItem "$test\Fonts" -File).Count -ne 784 -or [IO.File]::ReadAllText("$test\Fonts\arial.ttf") -ne 'protected'){throw 'Font count or system font protection failed'}
    'Delivery and font fixtures OK'
}finally{
    if($reg -match '^Software\\HBTest[a-f0-9]{32}$'){[Microsoft.Win32.Registry]::CurrentUser.DeleteSubKey($reg,$false)}
    if((Split-Path $test) -eq (Join-Path $base 'obj') -and (Split-Path $test -Leaf) -match '^delivery-[a-f0-9]{32}$'){[IO.Directory]::Delete($test,$true)}
}
