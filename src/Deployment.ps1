# Storage inventory is only a hint. Re-resolve disk and partition identities on every use.
function Resolve-HBLayout($plan,$inventory){
    if(!$plan.diskId -or !$plan.serial -or !$plan.windows -or !$plan.efi){throw 'Thiếu mã định danh'}
    $candidates=@($inventory|Where-Object id -eq $plan.diskId)
    if($candidates.Count -ne 1){throw 'Thiếu ổ hoặc trùng mã ổ'}
    $device=$candidates[0]
    if($device.style -ne 'GPT' -or $device.serial -ne $plan.serial -or $device.size -ne $plan.diskSize -or $device.parts.Count -ne $plan.layout.Count){throw 'Ổ đĩa đã thay đổi'}
    foreach($entry in $plan.layout){
        if(!$entry.id -or @($inventory.parts|Where-Object id -eq $entry.id).Count -ne 1){throw 'Thiếu hoặc trùng GUID'}
        $part=@($device.parts|Where-Object id -eq $entry.id)
        if($part.Count -ne 1 -or $part[0].offset -ne $entry.offset -or $part[0].size -ne $entry.size -or $part[0].kind -ne $entry.kind){throw 'Bố cục phân vùng đã thay đổi'}
    }
    $win=@($device.parts|Where-Object id -eq $plan.windows)
    $esp=@($device.parts|Where-Object kind -eq System)
    if($win.Count -ne 1 -or $win[0].kind -ne 'Basic' -or $esp.Count -ne 1 -or $esp[0].id -ne $plan.efi){throw 'Không xác định duy nhất Windows và EFI'}
    [pscustomobject]@{Disk=$device.number;Windows=$win[0].number;EFI=$esp[0].number}
}
function New-HBLayout($inventory){
    $os=@($inventory.parts|Where-Object boot)
    $esp=@($inventory.parts|Where-Object efi)
    if($os.Count -ne 1 -or $esp.Count -ne 1){throw 'Thiếu hoặc trùng Windows / EFI'}
    $disk=@($inventory|Where-Object {$_.parts.id -contains $os[0].id})[0]
    $plan=[ordered]@{diskId=$disk.id;serial=$disk.serial;diskSize=$disk.size;windows=$os[0].id;efi=$esp[0].id;layout=@($disk.parts|Select-Object id,offset,size,kind)}
    $null=Resolve-HBLayout $plan $inventory
    $plan
}
function Expand-HBLabImage($file,$sha,$vhd,$part){
    if(!(Test-Path -LiteralPath $vhd -PathType Leaf) -or $vhd -notmatch '\.vhdx$'){throw 'Chỉ dùng VHDX thử nghiệm'}
    if((Get-FileHash -LiteralPath $file).Hash -ne $sha){throw 'WIM đã thay đổi'}
    $mounted=Get-DiskImage -ImagePath $vhd
    $disk=Get-Disk -Number $mounted.Number
    if(!$mounted.Attached -or $disk.BusType -ne 'File Backed Virtual' -or $disk.IsBoot -or $disk.IsSystem -or $part.DiskNumber -ne $disk.Number -or !$part.Guid){throw 'Không phải ổ thử nghiệm'}
    $found=Get-Partition -DiskNumber $disk.Number -PartitionNumber $part.PartitionNumber
    if($found.Guid -ne $part.Guid -or $found.Type -ne 'Basic' -or !$found.DriveLetter -or $found.IsBoot -or $found.IsSystem){throw 'Sai phân vùng thử nghiệm'}
    $target="$($found.DriveLetter):\"
    if(@(Get-ChildItem -LiteralPath $target -Force|Where-Object Name -notin 'System Volume Information','$RECYCLE.BIN').Count){throw 'Ổ thử nghiệm có dữ liệu'}
    Expand-WindowsImage -ImagePath $file -ApplyPath $target -Index 1 -CheckIntegrity -ErrorAction Stop|Out-Null
}
function Resolve-HBEmpty($plan,$inventory){
    $match=@($inventory|Where-Object id -eq $plan.diskId)
    if(!$plan.diskId -or !$plan.serial -or $match.Count -ne 1){throw 'Không nhận diện được ổ mới'}
    $d=$match[0]
    if($d.style -ne 'RAW' -or $d.parts.Count -or $d.size -ne $plan.diskSize -or $d.serial -ne $plan.serial -or $d.bus -notin 'SATA','NVMe'){throw 'Ổ mới không còn đúng điều kiện'}
    $d
}
