param([switch]$Online)
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. "$base\src\Packages.ps1"
. "$base\src\AppUpdates.ps1"
$opt=@{CatalogKey=[IO.File]::ReadAllText("$base\assets\publisher.xml");Force=$false}
$data=[IO.File]::ReadAllText("$base\assets\catalog.hbs")
$feed=Read-AppFeed $data
if($feed.Count -ne 29){throw 'Catalog count'}
$bad=$false
try{Read-AppFeed ($data.Substring(0,$data.Length-4)+'AAAA')}catch{$bad=$true}
if(!$bad){throw 'Invalid catalog accepted'}
if($Online){
    $live=Read-AppFeed (Get-AppFeed)
    if($live.Count -lt 28){throw 'Empty remote catalog'}
    $wg=Get-WinGetInfo $live['RARLab.WinRAR']
    if(!$wg.version){throw 'Missing WinGet version'}
    "Online signed catalog $($live.Count), WinGet WinRAR $($wg.version)"
}
$control=@{Cancel=$false;Restart=$false}
$root=Join-Path "$base\obj" ('Updates-'+[guid]::NewGuid().ToString('N'))
$work=Join-Path $root 'temp'
$tech=$true
$id='7zip.7zip'
$dir=Join-Path $root "Packages\$id"
$save="$dir\install.msi";$pending="$dir\candidate.msi"
[void][IO.Directory]::CreateDirectory($dir)
[void][IO.Directory]::CreateDirectory($work)
[IO.File]::WriteAllText($save,'v1')
[IO.File]::WriteAllText("$root\new",'v2')
$p=@{key=$id;type='wix';version='1.0';sha=(Digest $save);url='https://example.invalid/a'}
$new=@{key=$id;type='wix';version='2.0';sha=(Digest "$root\new");url='https://example.invalid/b'}
$packages=@{$id=$p}
function Log($s){$script:logLines+="$s|"}
function Warn($s){throw $s}
function Get-AppFeed {throw 'Offline'}
function Get-WinGetInfo($pkg){if(!$offline){return $new}}
function Fetch($url,$file){
    if($offline -or $noDownload){throw 'Offline'}
    [IO.File]::Copy("$root\new",$file,$true)
    $script:downloads++
}
function Get-InstalledApp($key){if($version){return @{Version=$version}}}
function Start-Sleep {}
function Invoke-AppInstaller($pkg,$file){
    $value=[IO.File]::ReadAllText($file)
    $script:calls+=$value
    if($fail -and $value -eq 'v2'){throw 'Failed v2'}
    if(!$missing){$script:version=if($value -eq 'v1'){'1.0'}else{'2.0'}}
}
try{
    $script:feedChecked=$true
    $script:feedItems=@{$id=$new}
    $offline=$true
    if((Get-AppTarget $p).version -ne '2.0'){throw 'Feed upgrade ignored'}
    $script:feedItems=@{$id=$p}
    if((Get-AppTarget $new).version -ne '2.0'){throw 'Feed downgrade'}
    $script:feedChecked=$false
    $mode='install';$calls='';$downloads=0;$offline=$true
    InstallApp $id
    if($calls -ne 'v1' -or $downloads){throw 'Offline'}
    $offline=$false;$noDownload=$true;$calls='';$version=$null
    InstallApp $id
    if($calls -ne 'v1' -or $downloads){throw 'Failed download should retain USB'}
    $noDownload=$false
    $offline=$false;$mode='refresh'
    InstallApp $id
    if((Digest $save) -ne $p.sha -or (Digest $pending) -ne $new.sha -or $calls -ne 'v1'){throw 'Premature overwrite'}
    $mode='install';$version='3.0';$opt.Force=$true
    InstallApp $id
    if($calls -ne 'v1' -or (Digest $save) -ne $p.sha){throw 'Downgrade'}
    $version=$null;$fail=$true;$opt.Force=$false
    InstallApp $id
    if($calls -ne 'v1v2v1' -or $version -ne '1.0' -or (Digest $save) -ne $p.sha){throw 'Recovery'}
    $control.Restart=$true;$version=$null;$calls=''
    try{InstallApp $id}catch{}
    if($calls -ne 'v2'){throw 'Retry during reboot'}
    $control.Restart=$false;$fail=$false;$missing=$true;$calls=''
    try{InstallApp $id}catch{}
    if($calls -ne 'v2v1' -or (Digest $save) -ne $p.sha){throw 'Unverified install'}
    $missing=$false;$calls='';$version='1.0'
    InstallApp $id
    if($calls -ne 'v2' -or $downloads -ne 1 -or (Digest $save) -ne $new.sha -or (Test-Path $pending)){throw 'Promotion'}
    $tech=$false;$version=$null;$calls=''
    InstallApp $id
    if($calls -ne 'v2' -or $downloads -ne 2){throw 'Customer cache'}
    $control.Cancel=$true;$calls=''
    try{InstallApp $id}catch{}
    if($calls){throw 'Installed while cancelled'}
    'Signed feed, cache, upgrade, downgrade protection, rollback and customer mode OK'
}finally{
    if((Split-Path $root) -eq "$base\obj" -and (Split-Path $root -Leaf) -match '^Updates-[a-f0-9]{32}$'){[IO.Directory]::Delete($root,$true)}
}
