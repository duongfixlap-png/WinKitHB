param([Parameter(Mandatory=$true)][string]$Folder,[string]$Backup)
$ErrorActionPreference='Stop'
# Only read inventory, WIM and the case. Never execute code from the case directory.
. "$PSScriptRoot\Deployment.ps1"
$inventory=& "$PSScriptRoot\Media.ps1" disks|ConvertFrom-Json
$doc=Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $Folder 'layout.json')|ConvertFrom-Json
$wim=Join-Path $Folder 'install.wim'
$expected=(Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $Folder 'install.wim.sha256')).Split(' ')[0]
if(!$expected -or $expected -ne (Get-FileHash -LiteralPath $wim -Algorithm SHA256).Hash){throw 'WIM không khớp'}
$images=@(Get-WindowsImage -ImagePath $wim)
if($images.Count -ne 1 -or $images[0].ImageIndex -ne 1){throw 'Chỉ chấp nhận WIM một phiên bản'}
if($doc.mode -eq 'empty'){
    $device=Resolve-HBEmpty $doc $inventory
    "Đã đối chiếu ổ RAW số $($device.number). Chưa xác minh ổ có thể xóa."
    return
}
$resolved=Resolve-HBLayout $doc $inventory
if(!$Backup){throw 'Thiếu thư mục bản sao'}
$case=Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $Folder 'case.json')|ConvertFrom-Json
$manifest=Join-Path $Backup 'HB.json'
if($case.id -ne (Split-Path -Leaf $Backup) -or $case.hash -ne (Get-FileHash -LiteralPath $manifest).Hash){throw 'Sai bản sao'}
$root=[IO.Path]::GetFullPath($Backup).TrimEnd('\')+'\'
if($root -notmatch '^[A-Za-z]:\\'){throw 'Cần ổ sao lưu cục bộ'}
$dest=@($inventory|Where-Object {$_.parts.letter -contains $root.Substring(0,1)})
if($dest.Count -ne 1 -or $dest[0].id -ne $case.diskId -or $dest[0].number -eq $resolved.Disk){throw 'Sai ổ sao lưu'}
$record=Get-Content -Raw -Encoding UTF8 -LiteralPath $manifest|ConvertFrom-Json
if($record.id -ne $case.id -or !$record.files.Count){throw 'Sai danh sách'}
foreach($entry in $record.files){
    if($entry.name -match '(^\\|:|/|(^|\\)\.\.?(\\|$))'){throw 'Sai đường dẫn'}
    $path=[IO.Path]::GetFullPath([IO.Path]::Combine($root,$entry.name))
    if(!$path.StartsWith($root,[StringComparison]::OrdinalIgnoreCase)){throw 'Ngoài bản sao'}
    for($p=$path;$p;$p=[IO.Path]::GetDirectoryName($p)){
        if([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint){throw "Liên kết $p"}
    }
    if($entry.folder){
        if(![IO.Directory]::Exists($path)){throw "Thiếu thư mục $path"}
    }elseif(!$entry.hash -or $entry.hash -ne (Get-FileHash -LiteralPath $path).Hash){throw "Sai tệp $path"}
}
"Đã đối chiếu WIM, ổ $($resolved.Disk), Windows P$($resolved.Windows), EFI P$($resolved.EFI), bản sao $($case.id). Chỉ kiểm tra, chưa ghi ổ."
