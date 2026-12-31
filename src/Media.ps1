param($action,$media,$expected,$index,$destination,$guard)
#setupguard
#newdisk
$ErrorActionPreference='Stop'
if($action -eq 'disks'){
    $crypto=Get-CimInstance -Namespace root\cimv2\Security\MicrosoftVolumeEncryption -ClassName Win32_EncryptableVolume -ErrorAction SilentlyContinue
    $parts=Get-Partition
    $volumes=Get-Volume
    $rows=foreach($d in Get-Disk|Sort-Object Number){
        $items=foreach($p in $parts|Where-Object DiskNumber -eq $d.Number|Sort-Object Offset){
            $letter=if($p.DriveLetter -match '[A-Za-z]'){[string]$p.DriveLetter}else{''}
            $v=if($letter){$volumes|Where-Object DriveLetter -eq $letter|Select-Object -First 1}
            $bl=$crypto|Where-Object {$letter -and $_.DriveLetter -eq ($letter+":")}|Select-Object -First 1
            $state=if(!$bl){"Chưa rõ"}elseif($bl.ConversionStatus -eq 0){"Không mã hóa"}else{"Đang hoặc đã mã hóa"}
            [ordered]@{encryption=$state;number=[int]$p.PartitionNumber;id=[string]$p.Guid;offset=$p.Offset;size=$p.Size;boot=$p.IsBoot;efi=$p.IsSystem;label=[string]$v.FileSystemLabel;letter=$letter;kind=[string]$p.Type;free=$v.SizeRemaining}
        }
        [ordered]@{number=[int]$d.Number;signature=[string]$d.Signature;name=[string]$d.FriendlyName;devicePath=[string]$d.Path;serial=[string]$d.SerialNumber;id=[string]$d.UniqueId;style=[string]$d.PartitionStyle;bus=[string]$d.BusType;size=$d.Size;parts=@($items)}
    }
    ConvertTo-Json -InputObject @($rows) -Depth 5 -Compress
    return
}
if($action -eq 'health'){
    Get-PhysicalDisk | ForEach-Object {"$($_.FriendlyName)   ·   $($_.HealthStatus)   ·   $($_.OperationalStatus)"}
    Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0'|ForEach-Object {"Lỗi $($_.ConfigManagerErrorCode)   ·   $($_.Name)"}
    Get-CimInstance Win32_Battery |ForEach-Object {"Pin   ·   $($_.EstimatedChargeRemaining)%"}
    return
}
if($action -eq 'recovery'){New-HBRecovery $guard;return}
if($action -notin 'inspect','scan','stage','export','newssd'){throw 'Thao tác không hỗ trợ'}
if($media -notmatch '(?i)\.(iso|wim|esd)$'){throw 'Sai định dạng'}
$lock=[IO.File]::OpenRead($media)
$owned=$false
try{
    Write-Progress -Activity 'Đang tính SHA-256 của ISO hoặc ảnh Windows' -Status 'Đọc bộ cài'
    $hash=(Get-FileHash -InputStream $lock -Algorithm SHA256).Hash
    if($action -ne 'inspect' -and $hash -ne $expected){throw 'Nguồn cài đã thay đổi'}
    $image=$media
    if($media -match '(?i)\.iso$'){
        $mount=Get-DiskImage -ImagePath $media
        if(!$mount.Attached){
            $mount=Mount-DiskImage -ImagePath $media -StorageType ISO -Access ReadOnly -PassThru
            $owned=$true
        }
        $vol=@($mount|Get-Volume)
        if($vol.Count -ne 1 -or !$vol[0].DriveLetter){throw 'Không xác định được ổ ISO'}
        $root="$($vol[0].DriveLetter):\"
        $setup=Join-Path $root 'setup.exe'
        $sig=Get-AuthenticodeSignature -LiteralPath $setup
        if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation,'){throw 'Không xác minh được chữ ký Microsoft của setup.exe'}
        $files=@('install.wim','install.esd'|ForEach-Object {Join-Path $root "sources\$_"}|Where-Object {Test-Path -LiteralPath $_})
        if($files.Count -ne 1){throw 'Cần đúng một install.wim hoặc install.esd'}
        $image=$files[0]
    }
    Write-Progress -Activity 'Đọc các phiên bản Windows trong bộ cài' -Status 'DISM'
    $images=@(Get-WindowsImage -ImagePath $image)
    if(!$images.Count){throw 'Không tìm thấy bản Windows'}
    if($action -eq 'inspect'){
        $list=foreach($i in $images){@{number=$i.ImageIndex;name=$i.ImageName;size=$i.ImageSize}}
        @{hash=$hash;images=@($list)}|ConvertTo-Json -Depth 4 -Compress
        return
    }
    if($index -notin $images.ImageIndex){throw 'Chỉ mục không hợp lệ'}
    if($action -eq 'newssd'){
        if(!$setup -or !$guard.Approved -or $guard.Hash -ne $hash){throw 'Cần chọn ISO Microsoft và xác nhận SSD mới'}
        Install-HBNewDisk $guard $image $index
        return
    }
    if($action -eq 'export'){
        $output=Join-Path $destination 'install.wim'
        if(Test-Path -LiteralPath $output){throw 'Trùng bộ cài'}
        Export-WindowsImage -SourceImagePath $image -SourceIndex $index -DestinationImagePath $output -CheckIntegrity -CompressionType Max |Out-Null
        $result=@(Get-WindowsImage -ImagePath $output)
        if($result.Count -ne 1 -or $result[0].ImageName -ne ($images|Where-Object ImageIndex -eq $index).ImageName){throw 'Lỗi kiểm tra WIM'}
        (Get-FileHash -LiteralPath $output).Hash
        return
    }
    if(!$setup -or !$guard -or $guard.Mode -cnotin 'Clean','Upgrade' -or !$guard.License -or $guard.Hash -ne $hash){throw 'Thiếu xác nhận ISO hoặc điều khoản cài đặt'}
    $info=Get-WindowsImage -ImagePath $image -Index $index
    $os=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    if($info.Architecture -ne 9 -or $info.InstallationType -ne 'Client' -or $info.ImageName -notmatch '^Windows (10|11)\b'){throw 'Cần ISO Windows 10 hoặc 11 x64 bản máy trạm'}
    if($guard.Mode -eq 'Upgrade'){
        $lang=(Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Nls\Language').InstallLanguage
        $locale=[cultureinfo]::GetCultureInfo([Convert]::ToInt32($lang,16)).Name
        if(!$info.Languages.Count -or $info.DefaultLanguageIndex -ge $info.Languages.Count){throw 'Không xác minh được ngôn ngữ'}
        # 22H2 media may report the shared 19041 servicing baseline. Setup must approve the migration.
        $current=[int]$os.CurrentBuildNumber
        $sameBase=($info.Build -eq 19041 -and $current -ge 19041 -and $current -le 19045)
        if($info.EditionId -ne $os.EditionID -or (!$sameBase -and $info.Build -lt $current) -or $info.Languages[$info.DefaultLanguageIndex] -ne $locale -or ([int]$info.Build -ge 22000) -ne ([int]$os.CurrentBuildNumber -ge 22000)){throw "Cần ISO cùng đời Windows, edition $($os.EditionID), ngôn ngữ $locale và build tương thích"}
    }
    if((Get-Item -LiteralPath $setup).VersionInfo.OriginalFilename -notmatch '^setup\.exe$'){throw 'Không xác minh được Windows Setup'}
    $scan=$action -eq 'scan'
    $opts=Get-HBSetupOptions $guard.Mode $index $info.Build $scan
    if($guard.Driver){
        $driverFolder=Get-HBStorageDriver $guard.Driver
        $opts+=' /InstallDrivers "'+$driverFolder+'"'
    }
    if(!$scan){
        if(!$guard.Approved -or $guard.Scanned -ne 'C1900210'){throw 'Chưa duyệt cài đặt'}
        if($guard.Mode -eq 'Clean'){Assert-HBRecovery $guard}
        if(!$guard.Recheck){throw 'Thiếu đối chiếu cuối'}
        $guard.Recheck.Invoke()
    }
    $null=Get-HBSystemPair $guard
    if((Get-Volume -DriveLetter $vol[0].DriveLetter).UniqueId -ne $vol[0].UniqueId){throw 'Ổ ISO đã thay đổi'}
    $label=if($scan){'Windows Setup đang kiểm tra tương thích'}else{'Windows Setup đang chuẩn bị cài đặt. Không tắt máy'}
    Write-Progress -Activity $label -Status $guard.Mode
    $proc=Start-Process -FilePath $setup -ArgumentList $opts -WorkingDirectory $root -PassThru -Wait
    $code=$proc.ExitCode.ToString('X8')
    Assert-HBSetupExit $code $scan
    $code
}finally{
    try{if($owned){Dismount-DiskImage -ImagePath $media|Out-Null}}finally{$lock.Dispose()}
}
