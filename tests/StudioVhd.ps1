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
    ('create vdisk file="'+$vhd+'" maximum=1024 type=expandable')|Set-Content "$lab\create.txt" -Encoding ASCII
    diskpart.exe /s "$lab\create.txt"|Out-Null
    if($LASTEXITCODE -or !(Test-Path -LiteralPath $vhd)){throw 'VHDX unavailable'}
    $image=Mount-DiskImage -ImagePath $vhd -PassThru -NoDriveLetter
    $disk=Get-Disk -Number $image.Number
    if(!$image.Attached -or $disk.Size -ne 1GB -or $disk.BusType -ne 'File Backed Virtual' -or $disk.PartitionStyle -ne 'RAW' -or $disk.IsSystem -or $disk.IsBoot){throw "Not a new virtual disk $($disk.BusType)"}
    $disk=Initialize-Disk -InputObject $disk -PartitionStyle GPT -PassThru
    $efi=New-Partition -InputObject $disk -Size 260MB -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'
    $data=New-Partition -InputObject $disk -Size 128MB -AssignDriveLetter
    $os=New-Partition -InputObject $disk -UseMaximumSize -AssignDriveLetter
    foreach($p in $data,$os){
        if(!$p.Guid -or $p.DiskNumber -ne (Get-DiskImage -ImagePath $vhd).Number -or $p.IsBoot -or $p.IsSystem){throw 'Bad fixture'}
        Format-Volume -Partition $p -FileSystem NTFS -NewFileSystemLabel HB_TEST -Confirm:$false |Out-Null
    }
    $sentinel="$($data.DriveLetter):\keep.txt"
    'Customer data'|Set-Content $sentinel
    $before=(Get-FileHash $sentinel).Hash
    Expand-HBLabImage "$lab\install.wim" $hash $vhd $os
    if((Get-FileHash "$($os.DriveLetter):\HB.txt").Hash -ne (Get-FileHash "$lab\sample\HB.txt").Hash -or (Get-FileHash $sentinel).Hash -ne $before){throw 'Mismatch'}
    try{Expand-HBLabImage "$lab\install.wim" $hash $vhd $data;throw 'Accepted nonempty data volume'}catch{if($_.Exception.Message -notlike '*có dữ liệu*'){throw}}
    . "$base\src\SetupGuard.ps1"
    $testWindows="$($os.DriveLetter):\Windows"
    $null=New-Item -ItemType Directory -Path "$testWindows\System32"
    Copy-Item "$env:windir\explorer.exe" $testWindows
    Copy-Item "$env:windir\System32\ntoskrnl.exe" "$testWindows\System32"
    Dismount-DiskImage -ImagePath $vhd|Out-Null
    $image=$null
    if(!(Test-HBRecoveryFile $vhd)){throw 'Failed read-only VHDX check'}
    if((Get-DiskImage -ImagePath $vhd).Attached){throw 'VHDX left mounted'}
    'VHDX GPT: image applied, data untouched, rejected data partition'
}finally{
    if($image){Dismount-DiskImage -ImagePath $vhd|Out-Null}
    if((Resolve-Path -LiteralPath $lab).Path -eq $lab -and $lab.StartsWith("$base\obj\lab-")){Remove-Item -LiteralPath $lab -Recurse -Force}
}
