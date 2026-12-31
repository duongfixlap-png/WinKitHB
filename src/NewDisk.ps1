# Operate only on a disk that passed the read-only blank-media scan.
function Get-HBNewDisk($key,[string]$style){
    $items=@(Get-Disk|Where-Object {$_.UniqueId -eq $key.Id})
    if(!$key.Id -or !$key.Serial -or !$key.Path -or $items.Count -ne 1){throw 'Thiếu hoặc trùng định danh ổ'}
    $d=$items[0]
    if($d.Path -ne $key.Path -or $d.Size -ne $key.Bytes -or $d.SerialNumber -ne $key.Serial -or $d.IsBoot -or $d.IsSystem -or
       $d.IsOffline -or $d.IsReadOnly -or $d.HealthStatus -ne 'Healthy' -or $d.PartitionStyle -ne $style -or
       $d.BusType -notin 'SATA','NVMe' -or $d.Size -lt 64GB){throw 'Ổ mới không còn đủ điều kiện'}
    if($style -eq 'RAW' -and $d.NumberOfPartitions -ne 0){throw 'Ổ đã có phân vùng'}
    if($style -eq 'GPT' -and (!$key.Guid -or $d.Guid -ne $key.Guid)){throw 'Định danh GPT đã thay đổi'}
    $d
}
function Confirm-HBNewPartition($key,$part){
    $disk=Get-HBNewDisk $key GPT
    $p=Get-Partition -DiskNumber $disk.Number -PartitionNumber $part.PartitionNumber
    if(!$part.Guid -or $part.Guid -ne $p.Guid -or $part.Offset -ne $p.Offset -or $part.Size -ne $p.Size -or
        $part.DriveLetter -ne $p.DriveLetter -or $p.DriveLetter -notmatch '[A-Z]' -or $p.IsSystem -or $p.IsBoot -or $p.Type -ne 'Basic'){throw 'Phân vùng mới đã thay đổi'}
    $vol=Get-Partition -DriveLetter $p.DriveLetter
    if($vol.Guid -ne $p.Guid -or $vol.DiskNumber -ne $disk.Number){throw 'Ký tự ổ đã thay đổi'}
    $p
}
function New-HBPartitions($key){
    $disk=Get-HBNewDisk $key RAW
    $g=Initialize-Disk -InputObject $disk -PartitionStyle GPT -PassThru
    $g=Get-Disk -Path $disk.Path
    if($g.PartitionStyle -ne 'GPT' -or !$g.Guid){throw 'Không đọc được GUID mới'}
    $key.Guid=$g.Guid
    $g=Get-HBNewDisk $key GPT
    if($g.NumberOfPartitions -gt 1){throw 'Phát hiện phân vùng ngoài dự kiến'}
    if($g.NumberOfPartitions -eq 1 -and (Get-Partition -DiskNumber $g.Number).Type -ne 'Reserved'){throw 'Phân vùng không phải MSR'}
    $esp=New-Partition -InputObject $g -Size 320MB -AssignDriveLetter
    if(!(Get-Partition -DiskNumber $g.Number|Where-Object Type -eq Reserved)){
        New-Partition -InputObject (Get-HBNewDisk $key GPT) -Size 16MB -GptType '{e3c9e316-0b5c-4db8-817d-f92df00215ae}'|Out-Null
    }
    $space=(Get-HBNewDisk $key GPT).LargestFreeExtent
    $windows=New-Partition -InputObject (Get-HBNewDisk $key GPT) -Size ([math]::Floor(($space-2GB)/1MB)*1MB) -AssignDriveLetter
    $re=New-Partition -InputObject (Get-HBNewDisk $key GPT) -UseMaximumSize -AssignDriveLetter
    foreach($part in $esp,$windows,$re){
        $p=Confirm-HBNewPartition $key $part
        $fs=if($p.Guid -eq $esp.Guid){'FAT32'}else{'NTFS'}
        $label=if($p.Guid -eq $esp.Guid){'SYSTEM'}elseif($p.Guid -eq $re.Guid){'Recovery'}else{'Windows'}
        Format-Volume -Partition $p -FileSystem $fs -NewFileSystemLabel $label -Confirm:$false|Out-Null
    }
    @{Esp=$esp;Windows=$windows;Recovery=$re}
}
function Set-HBPartitionRoles($key,$parts){
    $esp=Confirm-HBNewPartition $key $parts.Esp
    $re=Confirm-HBNewPartition $key $parts.Recovery
    Set-Partition -InputObject $re -GptType '{de94bba4-06d1-4d40-a16a-bfd50179d6ac}'
    Set-Partition -InputObject $esp -GptType '{c12a7328-f81f-11d2-ba4b-00a0c93ec93b}'
    $disk=Get-HBNewDisk $key GPT
    $layout=Get-Partition -DiskNumber $disk.Number
    if(!($layout|Where-Object {$_.Guid -eq $esp.Guid -and $_.Type -eq 'System'}) -or !($layout|Where-Object {$_.Guid -eq $re.Guid -and $_.Type -eq 'Recovery'})){throw 'Chưa xác minh được EFI / Recovery'}
}
function Install-HBNewDisk($key,$image,$index){
    $d=Get-HBNewDisk $key RAW
    if($key.Driver){$null=Get-HBStorageDriver $key.Driver}
    $info=Get-WindowsImage -ImagePath $image -Index $index
    if($info.Architecture -ne 9 -or $info.InstallationType -ne 'Client' -or $info.ImageName -notmatch '^Windows (10|11)\b' -or $info.ImageSize+20GB -gt $d.Size){throw 'Sai ảnh Windows x64 hoặc thiếu dung lượng'}
    if(!$key.BlankCheck -or !$key.BlankCheck.Invoke($d.Path,[long]$d.Size)){throw 'Ổ còn dữ liệu hoặc chưa đọc được toàn bộ. Không ghi ổ.'}
    Write-Progress -Activity 'Tạo EFI, MSR, Windows và Recovery trên SSD mới' -Status 'GPT'
    $parts=New-HBPartitions $key
    $os=Confirm-HBNewPartition $key $parts.Windows
    $root="$($os.DriveLetter):\"
    Write-Progress -Activity 'Đang bung ảnh Windows lên SSD mới' -Status 'DISM'
    Expand-WindowsImage -ImagePath $image -Index $index -ApplyPath $root -CheckIntegrity|Out-Null
    $null=Confirm-HBNewPartition $key $parts.Windows
    if($key.Driver){
        $null=Get-HBStorageDriver $key.Driver
        Add-WindowsDriver -Path $root -Driver $key.Driver -ErrorAction Stop|Out-Null
    }
    $esp=Confirm-HBNewPartition $key $parts.Esp
    $efi="$($esp.DriveLetter):"
    $system=Join-Path $root 'Windows'
    if(!(Test-Path -LiteralPath "$system\System32\winload.efi")){throw 'Thiếu winload.efi'}
    $re=Confirm-HBNewPartition $key $parts.Recovery
    $rescue="$($re.DriveLetter):\Recovery\WindowsRE"
    $null=New-Item -ItemType Directory -Path $rescue
    Copy-Item -LiteralPath "$system\System32\Recovery\Winre.wim" -Destination $rescue -Force
    $null=Confirm-HBNewPartition $key $parts.Esp
    $null=Confirm-HBNewPartition $key $parts.Windows
    Write-Progress -Activity 'Đang ghi tệp boot lên EFI của SSD mới' -Status 'BCDBoot'
    $bootLog=& "$env:windir\System32\bcdboot.exe" $system /s $efi /f UEFI
    $bootExit=$LASTEXITCODE
    if($bootExit -ne 0){
        if($bootExit -eq 183 -and $key.RecoveryScript){
            New-HBRepairKit $key $parts
            throw 'BCDBoot 183. Đã bung Windows. Không phân vùng lại. Chỉ gắn SSD mới và bộ cài, vào WinPE chạy HB-BOOT.cmd ở gốc phân vùng Windows mới.'
        }
        $why=if($bootExit -eq 183){'Không mở được kho BCD. Cần kiểm tra boot trong WinPE.'}else{($bootLog|Select-Object -Last 2) -join ' '}
        throw "Đã bung Windows, chưa tạo boot. BCDBoot $bootExit. $why Không tạo lại phân vùng. Ổ $($key.Serial) • EFI P$($esp.PartitionNumber) • Windows P$($os.PartitionNumber)."
    }
    if(!(Test-Path -LiteralPath "$efi\EFI\Microsoft\Boot\BCD") -or !(Test-Path -LiteralPath "$efi\EFI\Boot\bootx64.efi")){throw 'Chưa xác minh được tệp boot trên SSD mới.'}
    $entries=& "$env:windir\System32\bcdedit.exe" /store "$efi\EFI\Microsoft\Boot\BCD" /enum OSLOADER
    if($LASTEXITCODE -ne 0 -or !($entries -match 'winload\.efi')){throw 'Kho BCD chưa có Windows Boot Loader. Kiểm tra trong WinPE, không tạo lại phân vùng.'}
    $null=Confirm-HBNewPartition $key $parts.Recovery
    & "$env:windir\System32\reagentc.exe" /setreimage /path $rescue /target $system|Out-Null
    if($LASTEXITCODE -ne 0){throw 'Chưa cấu hình được WinRE trên SSD mới'}
    Set-HBPartitionRoles $key $parts
    'SSD_READY'
}


function New-HBRepairKit($key,$parts){
    $os=$parts.Windows
    $esp=$parts.Esp
    $re=$parts.Recovery
    $root="$($os.DriveLetter):\"
    $null=Confirm-HBNewPartition $key $parts.Esp
    $null=Confirm-HBNewPartition $key $parts.Windows
    $null=Confirm-HBNewPartition $key $parts.Recovery
    $case=[guid]::NewGuid().ToString('N')
    $markers=@{"$($os.DriveLetter)"='OS';"$($esp.DriveLetter)"='EFI';"$($re.DriveLetter)"='RE'}
    foreach($letter in $markers.Keys){
        $marker=Join-Path ($letter+':\') ("HB-$case-"+$markers[$letter]+'.id')
        [IO.File]::Open($marker,[IO.FileMode]::CreateNew).Dispose()
    }
    $file=Join-Path $root 'HB-BOOT.cmd'
    $body=$key.RecoveryScript.Replace('@CASE@',$case) -replace '\r?\n',([Environment]::NewLine)
    $stream=[IO.File]::Open($file,[IO.FileMode]::CreateNew)
    try{$bytes=[Text.Encoding]::ASCII.GetBytes($body);$stream.Write($bytes,0,$bytes.Length)}finally{$stream.Dispose()}
}
