# Windows PowerShell 5.1. Kiểm thử bằng gói giả, không gọi trình cài Windows.
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
$root=Join-Path $base ('obj\plan-'+[guid]::NewGuid().ToString('N'))
$work=$root
$null=[IO.Directory]::CreateDirectory($work)
$script:commands=@()
$mode='install';$tech=$true
$opt=@{Year='2024';Arch='64';Edition='Volume';Language='vi-vn';Extras=@('Outlook');Force=$true}
$packages=@{}
foreach($pkg in (ConvertFrom-Json -InputObject ([IO.File]::ReadAllText("$base\obj\catalog.json")))){$packages[$pkg.key]=$pkg}
function Log($s){}
function Warn($s){}
. "$base\src\Packages.ps1"
function GetPackage($p,$refresh){return "$work\$($p.key).$(PkgExt $p)"}
function TrustedSetup($file,$pattern){}
function AppPresent($id){return $true}
function Get-WinRARVersion($file){return [version]'7.30.0'}
function Find-WinRAR {return @{Version=[version]'7.30.0';Path='C:\Test\WinRAR.exe'}}
function Add-AppxPackage($Path){$script:commands+="APPX $Path"}
function Exec($file,$arguments){
    $script:commands+="$file $arguments"
    if($arguments -like '/download *'){
        $xml=[xml]([IO.File]::ReadAllText("$work\Office.xml"))
        $a=$xml.Configuration.Add
        if($a.Channel -ne 'PerpetualVL2024' -or $a.Product.ID -ne 'ProPlus2024Volume' -or $a.Product.ExcludeApp.ID -contains 'Outlook' -or $a.Product.ExcludeApp.ID -notcontains 'Access'){throw 'Cấu hình Office 2024 sai.'}
        [void][IO.Directory]::CreateDirectory("$($a.SourcePath)\Office\Data")
    }
}
InstallOffice
InstallOffice
if(@($commands -match '/download ').Count -ne 1 -or @($commands -match '/configure ').Count -ne 2){throw 'ODT không tái sử dụng nguồn.'}
foreach($id in $packages.Keys){
    if($id -notin 'Microsoft.OfficeDeploymentTool','lamquangminh.EVKey','dx','unicode'){
        $prior=$commands.Count
        InstallApp $id
        if($commands.Count -ne ($prior+1)){throw "Thiếu lệnh $id"}
    }
}
$fake='app:7zip.7zip'
$events=New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
$req=@{Tech=$true;Root=$root;Tasks=@($fake);Options=$opt;Mode='preview';Packages=[IO.File]::ReadAllText("$base\obj\catalog.json");Tweaks=[IO.File]::ReadAllText("$base\obj\tweaks.json")}
$control=@{Cancel=$false;Restart=$false}
& ([scriptblock]::Create([IO.File]::ReadAllText("$base\obj\engine.ps1"))) $req $control $events
if("done|$fake" -notin $events.ToArray()){throw 'Không kiểm tra được cấu hình.'}
'OK • 2 lượt Office, 26 cách gọi bộ cài và kiểm tra cấu hình'
