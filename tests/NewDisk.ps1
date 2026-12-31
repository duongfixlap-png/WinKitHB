#requires -RunAsAdministrator
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. "$base\src\Deployment.ps1"
$lab=Join-Path $base ('obj\lab-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path "$lab\sample"
$vhd="$lab\fixture.vhdx"
try{
    'Windows sample'|Set-Content "$lab\sample\HB.txt"
    New-WindowsImage -ImagePath "$lab\install.wim" -CapturePath "$lab\sample" -Name 'HB Test'|Out-Null
    $hash=(Get-FileHash "$lab\install.wim").Hash
    if($vhd -notmatch '^[A-Za-z]:\\[\w \.\\-]+$' -or (Test-Path -LiteralPath $vhd)){throw 'Bad fixture path'}
    ('create vdisk file="'+$vhd+'" maximum=8192 type=expandable')|Set-Content "$lab\create.txt" -Encoding ASCII
    diskpart.exe /s "$lab\create.txt"|Out-Null
    if($LASTEXITCODE -or !(Test-Path -LiteralPath $vhd)){throw 'VHDX unavailable'}
    $image=Mount-DiskImage -ImagePath $vhd -PassThru -NoDriveLetter
    $disk=Get-Disk -Number $image.Number
    if(!$image.Attached -or $disk.Size -ne 8GB -or $disk.BusType -ne 'File Backed Virtual' -or $disk.PartitionStyle -ne 'RAW' -or $disk.IsSystem -or $disk.IsBoot){throw "Not a new virtual disk $($disk.BusType)"}
    . "$base\src\NewDisk.ps1"
    # Keep the admission check specific to this newly created VHDX only.
    function Get-HBNewDisk($key,[string]$style){
        $mounted=Get-DiskImage -ImagePath $vhd
        if(!$mounted.Attached){throw 'Unexpected dismount'}
        $now=Get-Disk -Number $mounted.Number
        if($now.Path -ne $key.Path -or $now.PartitionStyle -ne $style -or $now.BusType -ne 'File Backed Virtual' -or $now.Size -ne 8GB -or $now.IsSystem -or $now.IsBoot){throw 'Wrong disk'}
        if($style -eq 'GPT' -and $now.Guid -ne $key.Guid){throw 'Wrong GUID'}
        $now
    }
    $key=@{Path=$disk.Path}
    $parts=New-HBPartitions $key
    $os=Confirm-HBNewPartition $key $parts.Windows
    Expand-HBLabImage "$lab\install.wim" $hash $vhd $os
    if((Get-FileHash "$($os.DriveLetter):\HB.txt").Hash -ne (Get-FileHash "$lab\sample\HB.txt").Hash){throw 'Wrong image'}
    $key.RecoveryScript=Get-Content -Raw "$base\src\FinishPE.cmd"
    New-HBRepairKit $key $parts
    $cmd=Get-Content -Raw "$($os.DriveLetter):\HB-BOOT.cmd"
    if($cmd -match '@CASE@' -or $cmd -notmatch 'HB-([0-9a-f]{32})-OS.id'){throw 'Bad PE repair script'}
    $tag=$Matches[1]
    foreach($name in 'OS','EFI','RE'){
        $p=switch($name){'OS' {$os} 'EFI' {$parts.Esp} 'RE' {$parts.Recovery}}
        if(!(Test-Path -LiteralPath "$($p.DriveLetter):\HB-$tag-$name.id")){throw 'Missing case marker'}
    }
    Set-HBPartitionRoles $key $parts
    if(@(Get-Partition -DiskNumber $disk.Number).Count -ne 4){throw 'Wrong partition count'}
    'VHDX partition layout, filesystems, apply, EFI and recovery roles OK'
}finally{
    if($image){Dismount-DiskImage -ImagePath $vhd|Out-Null}
    if((Resolve-Path -LiteralPath $lab).Path -eq $lab -and $lab.StartsWith("$base\obj\lab-")){Remove-Item -LiteralPath $lab -Recurse -Force}
}
