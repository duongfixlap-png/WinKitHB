$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
$folder=Join-Path $base ('obj\test-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($folder)
$req=@{Tech=$true;Root=$folder;Packages=[IO.File]::ReadAllText("$base\obj\catalog.json");Tweaks=[IO.File]::ReadAllText("$base\obj\tweaks.json");Mode='cache';Tasks=@('app:7zip.7zip');Options=@{}}
$ctrl=@{Cancel=$false;Restart=$false}
function Run-JobTest([string]$expected){
    $q=New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
    & ([scriptblock]::Create([IO.File]::ReadAllText("$base\obj\engine.ps1"))) $req $ctrl $q
    $ev=$q.ToArray()
    $ev|Write-Host
    if(!($ev -match $expected)){throw "Không khớp $expected"}
}
$req.Tasks=@('app:7zip.7zip','app:lamquangminh.EVKey','app:Microsoft.OfficeDeploymentTool','unicode','app:DucFabulous.UltraViewer')
Run-JobTest '^done\|'
$file=Join-Path $folder 'Packages\7zip.7zip\install.msi'
if(!(Test-Path $file)){throw 'Cache missing'}
$hash=(Get-FileHash $file).Hash
$req.Packages=$req.Packages.Replace('https://github.com/','https://invalid.invalid/')
Run-JobTest 'Kho USB'
foreach($id in 'lamquangminh.EVKey','Microsoft.OfficeDeploymentTool','unicode','DucFabulous.UltraViewer'){
    if(!(Test-Path (Join-Path $folder "Packages\$id\install.*"))){throw "Missing $id"}
}
if((Get-FileHash $file).Hash -ne $hash){throw 'Đã tải lại'}
$req.Tasks=@('app:not.a.package','app:7zip.7zip')
Run-JobTest 'done\|app:7zip'
$req.Tech=$false
try{Run-JobTest 'done';throw 'Cache allowed'}catch{if($_.Exception.Message -notlike '*không có kho*'){throw}}
$req.Mode='preview';$ctrl.Cancel=$true
$q=New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
& ([scriptblock]::Create([IO.File]::ReadAllText("$base\obj\engine.ps1"))) $req $ctrl $q
if($q.Count){throw 'Cancellation failed'}
'OK'
