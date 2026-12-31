#requires -RunAsAdministrator
$ErrorActionPreference='Stop'
$homeDir=Split-Path $PSScriptRoot
$tool=Join-Path $homeDir 'src\Media.ps1'
$tmp=Join-Path $homeDir ('obj\media-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path "$tmp\in","$tmp\out","$tmp\apply"
try{
    $path="$tmp\test.wim"
    'Bộ cài mẫu'|Set-Content "$tmp\in\test.txt" -Encoding UTF8
    New-WindowsImage -ImagePath $path -CapturePath "$tmp\in" -Name 'HB-1' -CheckIntegrity|Out-Null
    'Đúng bản thứ hai'|Set-Content "$tmp\in\test.txt" -Encoding UTF8
    Add-WindowsImage -ImagePath $path -CapturePath "$tmp\in" -Name 'HB-2' -CheckIntegrity|Out-Null
    $result=& $tool inspect $path|ConvertFrom-Json
    if($result.images.Count -ne 2){throw 'Missing image'}
    $hash=& $tool export $path $result.hash 2 "$tmp\out"
    if($hash -ne (Get-FileHash "$tmp\out\install.wim").Hash){throw 'Hash mismatch'}
    Expand-WindowsImage -ImagePath "$tmp\out\install.wim" -ApplyPath "$tmp\apply" -Index 1 -CheckIntegrity|Out-Null
    if((Get-FileHash "$tmp\in\test.txt").Hash -ne (Get-FileHash "$tmp\apply\test.txt").Hash){throw 'Wrong index'}
    try{& $tool export $path '123' 2 "$tmp\out";throw 'Accepted wrong hash'}catch{if($_.Exception.Message -notlike '*đã thay đổi*'){throw}}
    Copy-Item "$homeDir\src\Deployment.ps1","$homeDir\src\CheckPE.ps1" -Destination $tmp
    . "$tmp\Deployment.ps1"
    $letter=$tmp.Substring(0,1)
    $inventory=@(
        @{number=3;style='GPT';size=500;id='demo';serial='SN';parts=@(
            @{id='sys';number=1;kind='System';efi=$true;offset=1;size=30},
            @{id='os';number=2;kind='Basic';boot=$true;offset=31;size=460})},
        @{number=4;id='dest';parts=@(@{letter=$letter;id='backup'})}
    )|ConvertTo-Json -Depth 6
    $inventory|Set-Content "$tmp\sample.json"
    'Get-Content -Raw "$PSScriptRoot\sample.json"'|Set-Content "$tmp\Media.ps1"
    New-HBLayout ($inventory|ConvertFrom-Json)|ConvertTo-Json -Depth 6|Set-Content "$tmp\out\layout.json" -Encoding UTF8
    "$hash  install.wim"|Set-Content "$tmp\out\install.wim.sha256" -Encoding UTF8
    @{id='in';files=@(@{name='test.txt';hash=(Get-FileHash "$tmp\in\test.txt").Hash})}|ConvertTo-Json -Depth 4|Set-Content "$tmp\in\HB.json" -Encoding UTF8
    @{id='in';diskId='dest';hash=(Get-FileHash "$tmp\in\HB.json").Hash}|ConvertTo-Json|Set-Content "$tmp\out\case.json" -Encoding UTF8
    & "$tmp\CheckPE.ps1" "$tmp\out" "$tmp\in"
    'changed'|Set-Content "$tmp\in\test.txt"
    try{& "$tmp\CheckPE.ps1" "$tmp\out" "$tmp\in";throw 'Accepted corrupt backup'}catch{if($_.Exception.Message -notlike '*Sai tệp*'){throw}}
    'DISM two images, export, apply, compare, changed hash OK'
}finally{
    if((Resolve-Path -LiteralPath $tmp).Path -eq $tmp -and $tmp.StartsWith("$homeDir\obj\media-")){Remove-Item -LiteralPath $tmp -Recurse -Force}
}
