# Only loaded in the technician application. No disk selection is inferred from a disk number.
function Get-HBSystemPair($guard){
    if($guard.Drive -notmatch '^[A-Z]:$' -or $guard.Drive -eq $env:SystemDrive){throw 'Ổ sao lưu không hợp lệ'}
    $p=Get-Partition -DriveLetter $env:SystemDrive[0]
    $q=Get-Partition -DriveLetter $guard.Drive[0]
    $disk=Get-Disk -Number $p.DiskNumber
    $external=Get-Disk -Number $q.DiskNumber
    $identity=[string]$q.Guid
    if($external.PartitionStyle -eq 'MBR' -and $external.Signature -and $external.SerialNumber){
        $identity='MBR',$external.Signature,$external.SerialNumber,$q.Offset,$q.Size -join '|'
    }
    if($p.DiskNumber -eq $q.DiskNumber -or !$p.IsBoot -or $q.IsBoot -or $q.IsSystem -or $external.IsSystem -or $external.IsBoot -or
        !$guard.Target -or !$guard.External -or !$guard.Part -or !$guard.Volume -or
        $disk.UniqueId -ne $guard.Target -or $external.UniqueId -ne $guard.External -or $p.Guid -ne $guard.Part -or $identity -ne $guard.Volume -or
        $external.BusType -notin 'USB','SATA','NVMe','SAS' -or $disk.BusType -notin 'SATA','NVMe','SAS' -or
        $disk.HealthStatus -ne 'Healthy' -or $external.HealthStatus -ne 'Healthy'){throw 'Ổ Windows hoặc ổ sao lưu đã thay đổi, không độc lập hoặc không đủ điều kiện.'}
    $src=$p|Get-Volume
    $dst=$q|Get-Volume
    if($dst.FileSystem -ne 'NTFS' -or $dst.HealthStatus -ne 'Healthy' -or $src.HealthStatus -ne 'Healthy'){throw 'Cần ổ sao lưu NTFS và các phân vùng ở trạng thái tốt.'}
    if($src.SizeRemaining -lt 32GB){throw 'Cần tối thiểu 32 GB trống trên phân vùng Windows.'}
    if(Get-Process|Where-Object ProcessName -in 'SetupHost','Windows10UpgraderApp','SetupPrep'){throw 'Windows Setup đang chạy.'}
    foreach($key in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'){
        if(Test-Path -LiteralPath $key){throw 'Windows đang chờ khởi động lại. Hãy hoàn tất trước khi cài.'}
    }
    $battery=Get-CimInstance -ClassName Win32_Battery
    if($battery|Where-Object {$_.BatteryStatus -in 1,4,5}){throw 'Cắm sạc trước khi tiếp tục.'}
    if($guard.Mode -eq 'Clean'){
        $enc=Get-CimInstance -Namespace root\cimv2\Security\MicrosoftVolumeEncryption -ClassName Win32_EncryptableVolume|Where-Object DriveLetter -eq $env:SystemDrive
        if(!$enc -or $null -eq $enc.ConversionStatus -or $enc.ConversionStatus -ne 0){throw 'Không xác nhận được Windows đã giải mã hoàn toàn. Dừng cài sạch.'}
    }
    [pscustomobject]@{Bytes=$src.Size-$src.SizeRemaining;Free=$dst.SizeRemaining}
}
function Test-HBRecoveryFile([string]$path){
    $attached=Get-DiskImage -ImagePath $path -ErrorAction Stop
    if($attached.Attached){throw 'Ảnh sao lưu đang được dùng'}
    $mounted=Mount-DiskImage -ImagePath $path -Access ReadOnly -PassThru -ErrorAction Stop
    try{
        $disk=Get-Disk -Number $mounted.Number
        if(!$mounted.Attached -or !$disk.IsReadOnly -or $disk.IsBoot -or $disk.IsSystem -or $disk.BusType -ne 'File Backed Virtual'){throw 'Không thể kiểm tra ảnh ở chế độ chỉ đọc.'}
        foreach($part in Get-Partition -DiskNumber $disk.Number){
            if($part.DriveLetter -notmatch '[A-Z]'){continue}
            $root="$($part.DriveLetter):\"
            $matched=$true
            foreach($file in 'Windows\explorer.exe','Windows\System32\ntoskrnl.exe'){
                $candidate=Join-Path $root $file
                if(!(Test-Path -LiteralPath $candidate -PathType Leaf) -or
                    (Get-FileHash -LiteralPath $candidate).Hash -ne (Get-FileHash -LiteralPath (Join-Path ($env:SystemDrive+'\') $file)).Hash){$matched=$false;break}
            }
            if($matched){return $true}
        }
        return $false
    }finally{Dismount-DiskImage -ImagePath $path -ErrorAction Stop|Out-Null}
}
function New-HBRecovery($guard){
    $pair=Get-HBSystemPair $guard
    $root=$guard.Drive+'\WindowsImageBackup'
    if(Test-Path -LiteralPath $root){throw 'Đã có WindowsImageBackup. Chọn ổ sao lưu riêng khác. WinKit không ghi đè bản cũ.'}
    if($pair.Free -lt ($pair.Bytes+10GB)){throw 'Ổ sao lưu thiếu dung lượng cho ảnh hệ thống.'}
    $tool=Join-Path $env:windir 'System32\wbadmin.exe'
    if(!(Test-Path -LiteralPath $tool)){throw 'Thiếu wbadmin.exe'}
    Write-Progress -Activity 'Đang tạo ảnh hệ thống. Giữ kết nối ổ sao lưu' -Status 'Windows Backup'
    $result=& $tool start backup "-backupTarget:$($guard.Drive)" "-include:$env:SystemDrive" -allCritical -vssCopy -quiet 2>&1
    if($LASTEXITCODE -ne 0){throw "Sao lưu hệ thống không thành công. $($result|Select-Object -Last 3)"}
    $null=Get-HBSystemPair $guard
    Write-Progress -Activity 'Đang kiểm tra ảnh hệ thống ở chế độ chỉ đọc' -Status 'VHDX'
    $files=@(Get-ChildItem -LiteralPath $root -Recurse -Force -File|Where-Object Extension -in '.vhd','.vhdx'|Sort-Object Length -Descending)
    if(!$files.Count -or !(Test-HBRecoveryFile $files[0].FullName)){throw 'Chưa đọc được Windows từ ảnh hệ thống mới.'}
    $receipts=foreach($f in $files){
        if($f.Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Ảnh là liên kết'}
        [ordered]@{path=$f.FullName;size=$f.Length;sha=(Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash}
    }
    ConvertTo-Json -InputObject @($receipts) -Compress
}
function Assert-HBRecovery($guard){
    if(!$guard.Receipt){throw 'Chưa có ảnh hệ thống đã kiểm tra trong phiên này'}
    $list=@(ConvertFrom-Json -InputObject $guard.Receipt)
    if(!$list.Count){throw 'Thiếu ảnh hệ thống'}
    foreach($entry in $list){
        if(!$entry.path -or !$entry.path.StartsWith($guard.Drive+'\WindowsImageBackup\',[StringComparison]::OrdinalIgnoreCase) -or
            $entry.sha -notmatch '^[0-9A-F]{64}$' -or (Get-Item -LiteralPath $entry.path -Force).Length -ne $entry.size -or
            (Get-FileHash -LiteralPath $entry.path).Hash -ne $entry.sha){throw 'Ảnh sao lưu đã thay đổi hoặc mất kết nối.'}
    }
}
function Get-HBStorageDriver([string]$inf){
    if(!$inf){return}
    if($inf -notmatch '^[A-Za-z]:\\[^"]+\.inf$' -or $inf -match '[\r\n]' -or $inf -ne [IO.Path]::GetFullPath($inf)){throw 'Cần đường dẫn INF cục bộ.'}
    $dir=Split-Path -Parent $inf
    if($dir.Length -le 3 -or (Get-ChildItem -LiteralPath $dir -Force -Directory) -or
        @(Get-ChildItem -LiteralPath $dir -Force -Filter '*.inf' -File).Count -ne 1){throw 'Thư mục driver cần chứa đúng một INF, không có thư mục con.'}
    for($p=$dir;$p;$p=[IO.Path]::GetDirectoryName($p)){
        if([IO.File]::GetAttributes($p) -band [IO.FileAttributes]::ReparsePoint){throw 'Không nhận thư mục liên kết'}
    }
    $items=Get-ChildItem -LiteralPath $dir -Force -File
    if($items|Where-Object {$_.Attributes -band [IO.FileAttributes]::ReparsePoint}){throw 'Không nhận tệp liên kết'}
    $txt=Get-Content -LiteralPath $inf -Raw
    if($txt -notmatch '(?im)^\s*Class\s*=\s*SCSIAdapter\s*(?:;.*)?$' -or $txt -notmatch '(?im)^\s*ClassGuid\s*=\s*\{4d36e97b-e325-11ce-bfc1-08002be10318\}' -or $txt -match '(?i)UEFI\\RES_|FirmwareId|FirmwareVersion'){throw 'Chỉ nhận driver lưu trữ SCSIAdapter, loại trừ firmware.'}
    $cats=@($items|Where-Object Extension -eq '.cat')
    if($cats.Count -ne 1 -or (Get-AuthenticodeSignature -LiteralPath $cats[0].FullName).Status -ne 'Valid'){throw 'Không xác minh được chữ ký CAT của driver'}
    return $dir
}
function Get-HBSetupOptions($mode,[int]$index,[int]$build,[bool]$scan){
    if($mode -cnotin 'Clean','Upgrade' -or $index -lt 1 -or $build -lt 19041){throw 'Sai chế độ, phiên bản hoặc chỉ mục Windows'}
    $opts="/Auto $mode /Quiet /DynamicUpdate Disable /ImageIndex $index"
    if($build -ge 22000){$opts+=' /EULA accept'}
    if($scan){$opts+=' /Compat ScanOnly'}else{$opts+=' /NoReboot'}
    $opts
}
function Assert-HBSetupExit($code,[bool]$scan){
    if($scan -and $code -eq 'C1900210'){return}
    if(!$scan -and $code -eq '00000000'){return}
    $reason=switch($code){
        'C1900204' {'Không thể giữ dữ liệu theo chế độ đã chọn'}
        'C1900208' {'Có ứng dụng hoặc driver cản trở'}
        'C1900200' {'Máy không đáp ứng yêu cầu'}
        'C190020E' {'Ổ đĩa thiếu dung lượng'}
        default {'Windows Setup chưa xác nhận thành công'}
    }
    throw "$reason • 0x$code. Xem nhật ký Panther."
}
