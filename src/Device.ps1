function Scan([bool]$final=$false){
    $bad=@(Get-CimInstance Win32_PnPEntity -Filter 'ConfigManagerErrorCode <> 0'|Where-Object {$_.ConfigManagerErrorCode -notin 22,45})
    foreach($d in $bad){Log "$($d.Name) • lỗi $($d.ConfigManagerErrorCode) • $($d.HardwareID|Select-Object -First 1)"}
    if($bad.Count -and $final){Warn "Còn $($bad.Count) thiết bị cần kiểm tra trong Device Manager."}
    else{Log "Số thiết bị có lỗi • $($bad.Count)"}
}
function InstallDrivers([string]$printer='',[bool]$optional=$false){
    $session=New-Object -ComObject Microsoft.Update.Session
    $search=$session.CreateUpdateSearcher()
    $criteria="IsInstalled=0 and IsHidden=0 and Type='Driver'"
    if(!$optional -and !$printer){$criteria+=' and IsAssigned=1'}
    Log 'Đang tìm trình điều khiển qua Windows Update…'
    $result=$search.Search($criteria)
    if($result.ResultCode -ne 2){Warn "Kết quả quét Windows Update không đầy đủ • $($result.ResultCode)"}
    $set=New-Object -ComObject Microsoft.Update.UpdateColl
    $seen=@{}
    foreach($u in $result.Updates){
        $info="$($u.Title) $($u.DriverClass) $($u.DriverModel) $($u.DriverHardwareID)"
        if($info -match 'firmware|BIOS|UEFI|system hardware update|microcode'){continue}
        if($printer -and ($info -notmatch 'Canon' -or $info -notmatch $printer)){continue}
        if(!$optional -and !$printer -and $u.BrowseOnly){continue}
        if($u.InstallationBehavior.CanRequestUserInput){Warn "Cần thao tác riêng • $($u.Title)";continue}
        if($u.DriverHardwareID -and $seen[$u.DriverHardwareID]){continue}
        if($u.DriverHardwareID){$seen[$u.DriverHardwareID]=1}
        if(!$u.EulaAccepted){$u.AcceptEula()}
        Log $u.Title
        [void]$set.Add($u)
    }
    if(!$set.Count){Log 'Không tìm thấy driver mới phù hợp.';return}
    $dl=$session.CreateUpdateDownloader()
    $dl.Updates=$set
    Log "Tải $($set.Count) driver, không sao lưu lên USB."
    $null=$dl.Download()
    foreach($u in $set){
        if($control.Cancel){break}
        if(!$u.IsDownloaded){Warn "Chưa tải được • $($u.Title)";continue}
        $one=New-Object -ComObject Microsoft.Update.UpdateColl
        [void]$one.Add($u)
        $ins=$session.CreateUpdateInstaller()
        $ins.Updates=$one
        if($ins.RebootRequiredBeforeInstallation){RestartNeeded;Warn 'Cần khởi động lại trước khi cài tiếp.';break}
        try{
            $r=$ins.Install()
            $script:driversAttempted=$true
            if($r.ResultCode -ne 2){Warn ('{0} • 0x{1:X8}' -f $u.Title,$r.GetUpdateResult(0).HResult)}else{Log "Đã cài $($u.Title)"}
            if($r.RebootRequired){RestartNeeded}
        }catch{Warn $_.Exception.Message}
    }
}
function Spool([bool]$restart=$false){
    $svc=Get-Service -Name Spooler
    if($restart -and $svc.Status -eq 'Running'){Restart-Service Spooler}
    elseif($svc.Status -ne 'Running'){Start-Service Spooler}
    $svc.WaitForStatus('Running',[timespan]::FromSeconds(12))
    Log 'Print Spooler đang hoạt động.'
}
function Get-Capt2900 {
    if($env:PROCESSOR_ARCHITECTURE -ne 'AMD64' -or (Test-Path Env:PROCESSOR_ARCHITEW6432)){throw 'Gói CAPT 3.30 này chỉ dành cho Windows x64.'}
    $folder=Join-Path $work ('CAPT-'+[guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($folder)
    $archive=Join-Path $folder 'LBP2900.exe'
    Log 'Đang tải CAPT 3.30 x64 từ Canon vào thư mục tạm. Không lưu driver vào kho USB.'
    Fetch 'https://gdlp01.c-wss.com/gds/2/0100002782/04/LBP2900_R150_V330_W64_uk_EN_2.exe' $archive
    if((Digest $archive) -ne '953571B89810BA5644A79E42B9CF9AA38E0AC12F7D183B64D588F6C281341096' -or !(SignedBy $archive '^CANON INC\.$')){
        throw 'Không xác minh được gói CAPT của Canon. Đã dừng trước khi cài.'
    }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip=[IO.Compression.ZipFile]::OpenRead($archive)
    try{
        foreach($entry in $zip.Entries){
            if($entry.FullName -match '^x64/Driver/([a-z0-9_.-]+\.[a-z0-9_]+)$'){
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,(Join-Path $folder $Matches[1]))
            }
        }
    }finally{$zip.Dispose()}
    $inf=Join-Path $folder 'CNAB4STD.INF'
    if(![IO.File]::Exists((Join-Path $folder 'CNAB4STD.CAT')) -or [IO.File]::ReadAllText($inf) -notmatch 'USBPRINT\\CanonLBP2900287A'){throw 'Thiếu tệp hoặc sai mã thiết bị CAPT.'}
    $required=[regex]::Matches([IO.File]::ReadAllText($inf),'(?im)^([a-z0-9_]+\.[a-z0-9]+)[ \t]*=[ \t]*1\s*$')
    if(!$required.Count){throw 'Không đọc được danh sách tệp CAPT.'}
    foreach($file in $required){
        $name=$file.Groups[1].Value
        if(![IO.File]::Exists((Join-Path $folder $name)) -and ![IO.File]::Exists((Join-Path $folder ($name.Substring(0,$name.Length-1)+'_')))){throw "Thiếu tệp CAPT • $name"}
    }
    Log 'Đã xác minh chữ ký Canon, SHA-256 và mã thiết bị LBP2900.'
    return $inf
}
function Get-CanonQueue($pattern){
    Get-Printer |Where-Object {"$($_.Name) $($_.DriverName)" -match $pattern}
}
function Get-CaptPort {
    $usb=@(Get-CimInstance Win32_PnPEntity |Where-Object {$_.DeviceID -match '^USBPRINT\\CanonLBP2900287A\\' -and $_.Present -ne $false -and $_.ConfigManagerErrorCode -eq 0})
    if($usb.Count -ne 1){return}
    $path="HKLM:\SYSTEM\CurrentControlSet\Enum\$($usb[0].DeviceID)\Device Parameters"
    $port=(Get-ItemProperty -LiteralPath $path -Name PortName -ErrorAction Ignore).PortName
    if($port -match '^USB\d{3,}$' -and (Get-PrinterPort -Name $port -ErrorAction Ignore) -and !(Get-Printer|Where-Object PortName -eq $port)){return $port}
}
function Complete-CaptQueue($pattern){
    for($n=0;$n -lt 10;$n++){
        if($control.Cancel -or (Get-CanonQueue $pattern)){return}
        Start-Sleep -Milliseconds 800
    }
    $port=Get-CaptPort
    if(!$port){Log 'Chưa xác định được cổng USB riêng của LBP2900. Không tự gán USB001.';return}
    $name='Canon LBP2900'
    if(!(Get-PrinterDriver -Name $name -ErrorAction Ignore)){Add-PrinterDriver -Name $name}
    if(!$control.Cancel -and !(Get-CanonQueue $pattern) -and (Get-CaptPort) -eq $port){
        Log "Tạo hàng đợi $name trên $port."
        Add-Printer -Name $name -DriverName $name -PortName $port
    }
}
function Find-PublishedInf($length,$sha){
    foreach($infFile in Get-ChildItem -LiteralPath "$env:windir\INF" -Filter 'oem*.inf' -File){
        if($infFile.Length -eq $length -and (Digest $infFile.FullName) -eq $sha){return $infFile.Name}
    }
}
function Read-CanonInf($source,$model){
    if(![IO.File]::Exists($source) -or [IO.Path]::GetExtension($source) -ne '.inf'){throw 'Không đọc được tệp INF Canon đã chọn.'}
    $inf=[IO.File]::ReadAllText($source)
    if($inf -notmatch 'Canon' -or $inf -notmatch $model){throw "Tệp INF không ghi nhận model Canon $model."}
}
function Find-CaptStoreInf($sha){
    $store="$env:windir\System32\DriverStore\FileRepository"
    foreach($dir in Get-ChildItem -LiteralPath $store -Directory -Filter 'cnab4std.inf_amd64_*'){
        $path=Join-Path $dir.FullName 'CNAB4STD.INF'
        if([IO.File]::Exists($path) -and (Digest $path) -eq $sha){return $path}
    }
}
function Get-CaptDriver {
    Get-PrinterDriver -Name 'Canon LBP2900' -ErrorAction Ignore |
        Where-Object PrinterEnvironment -eq 'Windows x64' | Select-Object -First 1
}
function Register-CaptDriver($sha){
    Spool
    if(!(Get-CaptDriver)){
        Log 'Đang đăng ký Canon LBP2900 với Print Spooler…'
        $infPath=Find-CaptStoreInf $sha
        $params=@{Name='Canon LBP2900';PrinterEnvironment='Windows x64';ErrorAction='Stop'}
        if($infPath){$params.InfPath=$infPath}
        try{Add-PrinterDriver @params}
        catch{
            if(!(Get-CaptDriver)){throw "Đã có INF nhưng không đăng ký được Canon LBP2900 với Print Spooler • $($_.Exception.Message)"}
        }
    }
    for($i=0;$i -lt 10;$i++){
        if(Get-CaptDriver){
            Log 'Đã xác nhận Canon LBP2900 (Windows x64) trong Thuộc tính máy chủ in → Trình điều khiển (printui.exe /s /t2).'
            return
        }
        Start-Sleep -Milliseconds 500
    }
    throw 'Đã có INF nhưng Print Spooler chưa nhận Canon LBP2900. Hãy thử lại mục lỗi.'
}
function Stage-CanonDriver($model){
    $source=$opt.Inf
    if($source){
        Read-CanonInf $source $model
        $length=(Get-Item -LiteralPath $source).Length
        $sha=Digest $source
    }else{
        $length=2969
        $sha='A24845B70C4F6671EE861413C5086A04399216F8DDA59AFC7FB402507A14DC97'
    }
    if($control.Cancel){Warn 'Đã dừng trước khi cài driver.';return}
    $published=Find-PublishedInf $length $sha
    if(!$published){
        if(!$source){$source=Get-Capt2900}
        if($control.Cancel){Warn 'Đã dừng trước khi cài driver.';return}
        if((Digest $source) -ne $sha){throw 'Nội dung INF đã thay đổi. Đã dừng trước khi cài.'}
        $argsPnP='/add-driver '+(QuotePath $source)
        if($model -eq '2900'){$argsPnP+=' /install'}
        Exec 'pnputil.exe' $argsPnP
        $published=Find-PublishedInf $length $sha
        if(!$published){Warn "Chưa xác minh được driver Canon $model trong kho driver Windows.";return}
        Log "Đã thêm INF Canon $model vào kho driver Windows • $published"
    }else{Log "Kho driver Windows đã có INF Canon $model • $published."}
    if($model -eq '2900'){
        if($control.Cancel){Warn 'Đã dừng trước khi đăng ký driver.';return}
        Register-CaptDriver $sha
        $pattern='(?i)LBP[\s-]*2900(?=287A|\D|$)'
        if(!(Get-CanonQueue $pattern)){
            if(Get-CaptPort){Complete-CaptQueue $pattern}
            else{Log 'Máy in sẽ chỉ hiển thị trong Máy in & máy quét khi Windows nhận thiết bị và tạo hàng đợi in.'}
        }
    }
    Log 'Hoàn tất bước chuẩn bị driver. Không cần kết nối máy in.'
}
function Canon($model,[bool]$repair=$false){
    $pages=@{'2900'='0100278201';'3000'='0100274001';'3300'='0100276401';'6030'='0101058901';'6230'='0101059301';'3010'='0100367301';'241'='0100772902';'244'='0100772901';'251'='imageCLASS%20LBP251dw/model'}
    $url='https://vn.canon/en/support/'+$pages[$model]
    Log "Canon Việt Nam • $url"
    if(!$repair -and ($model -eq '2900' -or $opt.Inf)){Stage-CanonDriver $model;return}
    Spool
    $match=if($model -eq '2900'){'(?i)LBP[\s-]*2900(?=287A|\D|$)'}else{"(?i)(Canon|LBP|MF).*$model"}
    $device=@(Get-CimInstance Win32_PnPEntity|Where-Object {"$($_.Name) $($_.HardwareID)" -match $match})
    $queues=@(Get-CanonQueue $match)
    if(!$device.Count -and !$queues.Count){
        if($repair){Warn 'Để sửa kết nối, bật máy in và cắm USB. Để cài sẵn driver, chọn mục Máy in Canon.';return}
        Warn "Để cài sẵn driver Canon $model, chọn INF đã giải nén từ trang Canon.";return
    }
    $bad=@($device|Where-Object ConfigManagerErrorCode -ne 0)
    if((!$queues.Count -or $bad.Count) -and !$opt.Inf){
        $wu=Get-Service -Name wuauserv -ErrorAction Ignore
        if(!$wu -or $wu.StartType -eq 'Disabled'){Log 'Windows Update đang bị vô hiệu hóa hoặc không có dịch vụ wuauserv. Bỏ qua bước Windows Update.'}
        else{try{InstallDrivers $model}catch{Log "Windows Update • $($_.Exception.Message)"}}
        $queues=@(Get-CanonQueue $match)
        if($bad.Count){$bad=@(Get-CimInstance Win32_PnPEntity|Where-Object {"$($_.Name) $($_.HardwareID)" -match $match -and $_.ConfigManagerErrorCode -ne 0})}
    }
    if($control.Cancel){Warn 'Đã dừng trước khi cài driver.';return}
    if((!$queues.Count -or $bad.Count) -and ($opt.Inf -or $model -eq '2900')){
        $source=if($opt.Inf){$opt.Inf}else{Get-Capt2900}
        Read-CanonInf $source $model
        if($control.Cancel){Warn 'Đã dừng trước khi cài driver.';return}
        Exec 'pnputil.exe' ('/add-driver '+(QuotePath $source)+' /install')
        Log 'Windows đã tiếp nhận gói driver. Đang kiểm tra hàng đợi in…'
        if($model -eq '2900'){Complete-CaptQueue $match}
        $queues=@(Get-CanonQueue $match)
        if($model -eq '2900' -and !$queues.Count){Warn 'Chưa có hàng đợi LBP2900. Bật nguồn, rút và cắm lại USB trực tiếp rồi bấm Thử lại mục lỗi. Nếu vẫn lỗi, dùng Setup.exe trong bộ CAPT chính hãng.';return}
    }
    if($bad.Count -and (Get-CimInstance Win32_PnPEntity|Where-Object {"$($_.Name) $($_.HardwareID)" -match $match -and $_.ConfigManagerErrorCode -ne 0})){Warn 'Thiết bị vẫn báo lỗi trong Device Manager.'}
    if(!$queues.Count){Warn 'Chưa tạo được máy in. Trong mục Máy in Canon, bấm Canon để kiểm tra bản hỗ trợ và chọn INF đã giải nén.';return}
    foreach($p in $queues){
        Log "$($p.Name) • $($p.PortName) • $($p.PrinterStatus)"
        if($p.PrinterStatus -ne 'Normal'){Warn "Kiểm tra trạng thái hoặc cổng $($p.PortName)"}
    }
    Log 'Cần in thử để xác nhận giấy ra.'
}
function ChosenPrinter {
    if([string]::IsNullOrWhiteSpace($opt.Printer)){throw 'Chọn máy in ở đầu trang Sửa lỗi.'}
    $p=Get-CimInstance Win32_Printer|Where-Object Name -eq $opt.Printer|Select-Object -First 1
    if(!$p){throw 'Không tìm thấy máy in đã chọn.'}
    return $p
}
function PrintAction($key){
    Spool
    $p=ChosenPrinter
    $name=$p.Name
    Log "$name • $($p.PortName)"
    switch($key){
        'queue'{Get-PrintJob -PrinterName $name|Remove-PrintJob;if(Get-PrintJob -PrinterName $name){Warn 'Vẫn còn lệnh chờ.'}}
        'paper'{Set-PrintConfiguration -PrinterName $name -PaperSize A4}
        'online'{
            if($p.PrinterState -band 1){$r=Invoke-CimMethod -InputObject $p -MethodName Resume;if($r.ReturnValue){Warn "Mã lỗi $($r.ReturnValue)"}}
            if($p.WorkOffline){Set-CimInstance -InputObject $p -Property @{WorkOffline=$false}|Out-Null}
            $again=ChosenPrinter
            if($again.WorkOffline -or $again.PrinterStatus -eq 7){Warn 'Máy in chưa trực tuyến. Kiểm tra cáp, cổng hoặc mạng.'}
            else{Log 'Đã tiếp tục hàng đợi. Cần in thử.'}
        }
        default{
            $method=if($key -eq 'testprint'){'PrintTestPage'}else{'SetDefaultPrinter'}
            $r=Invoke-CimMethod -InputObject $p -MethodName $method
            if($r.ReturnValue){throw "Lỗi máy in $($r.ReturnValue)"}
        }
    }
}
function ShareAction($key){
    $path=$opt.Share.Trim()
    if($path -notmatch '^\\\\([a-zA-Z0-9.-]+)\\([^\\/:*?"<>|]+)$'){throw 'Nhập đúng \\máy-chủ\tên-chia-sẻ.'}
    $server=$Matches[1]
    if(!(Test-NetConnection -ComputerName $server -Port 445 -InformationLevel Quiet -WarningAction SilentlyContinue)){throw 'Không kết nối được tới cổng SMB 445. Kiểm tra máy chia sẻ và mạng nội bộ.'}
    if($key -eq 'share'){
        Spool
        if(!(Get-Printer|Where-Object Name -eq $path)){Add-Printer -ConnectionName $path}
        if(!(Get-Printer|Where-Object Name -eq $path)){Warn 'Kiểm tra driver hoặc quyền kết nối máy in trên máy chủ.'}
    }else{
        if(!(Test-Path -LiteralPath $path -PathType Container)){throw 'Không truy cập được thư mục. Kiểm tra quyền và tên chia sẻ.'}
        if($key -eq 'map'){
            $drive=90..68|ForEach-Object {[string][char]$_}|Where-Object {!(Get-PSDrive -Name $_ -ErrorAction Ignore)}|Select-Object -First 1
            if(!$drive){throw 'Hết ký tự ổ đĩa trống.'}
            New-PSDrive -Name $drive -PSProvider FileSystem -Root $path -Persist -Scope Global|Out-Null
            Log "Đã gắn ổ $drive trong phiên tài khoản có quyền quản trị."
        }else{Log 'Truy cập được thư mục chia sẻ.'}
    }
}
function DeviceInfo($key){
    switch($key){
        'info'{
            $cs=Get-CimInstance Win32_ComputerSystem
            $os=Get-CimInstance Win32_OperatingSystem
            $bios=Get-CimInstance Win32_BIOS
            Log "$($cs.Manufacturer) $($cs.Model) • $($os.Caption) $($os.BuildNumber) • $($os.OSArchitecture)"
            Log "S/N $($bios.SerialNumber) • BIOS $($bios.SMBIOSBIOSVersion) • RAM $([math]::Round($cs.TotalPhysicalMemory/1GB)) GB"
            foreach($class in 'Win32_Processor','Win32_VideoController','Win32_PhysicalMemory','Win32_BaseBoard'){foreach($d in Get-CimInstance $class){Log "$($d.Name) $($d.Manufacturer) $($d.Product) $($d.PartNumber) $($d.Speed)"}}
        }
        'disk'{
            foreach($d in Get-PhysicalDisk){Log "$($d.FriendlyName) • $($d.MediaType) $([math]::Round($d.Size/1GB)) GB • $($d.HealthStatus)";if($d.HealthStatus -ne 'Healthy'){Warn 'Cần kiểm tra ổ đĩa.'}}
            foreach($d in Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3'){Log "$($d.DeviceID) còn $([math]::Round($d.FreeSpace/1GB,1)) GB"}
            foreach($d in Get-CimInstance -Namespace root/wmi -ClassName MSStorageDriver_FailurePredictStatus -ErrorAction Ignore){if($d.PredictFailure){Warn "SMART cảnh báo lỗi • $($d.InstanceName)"}else{Log 'SMART chưa báo lỗi.'}}
        }
        'battery'{
            $data=Get-CimInstance -Namespace root/wmi -ClassName BatteryStaticData -ErrorAction Ignore
            if(!$data){Log 'Không có dữ liệu pin.'}
            foreach($b in $data){
                $f=Get-CimInstance -Namespace root/wmi -ClassName BatteryFullChargedCapacity|Where-Object InstanceName -eq $b.InstanceName|Select-Object -First 1
                if($f.FullChargedCapacity -and $b.DesignedCapacity){
                    $wear=[math]::Max(0.0,[math]::Round((1-$f.FullChargedCapacity/$b.DesignedCapacity)*100,1))
                    Log "Pin $($b.DesignedCapacity) mWh • sạc đầy $($f.FullChargedCapacity) mWh • chai $wear%"
                }else{Log 'Pin không cung cấp đủ chỉ số.'}
            }
        }
        'connect'{
            foreach($a in Get-NetAdapter -Physical){Log "$($a.InterfaceDescription) • $($a.Status) • $($a.LinkSpeed)"}
            foreach($d in Get-CimInstance Win32_PnPEntity -Filter "PNPClass='Bluetooth'"){Log "$($d.Name) • $($d.Status)"}
            Scan $true
        }
        'license'{
            foreach($id in '55c92734-d682-4d71-983e-d6ec3f16059f','0ff1ce15-a989-479d-af46-f275c6370663'){
                $records=Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='$id' AND PartialProductKey IS NOT NULL"
                if(!$records){Log 'Không có trạng thái cấp phép qua WMI. Với Microsoft 365, xem mục Tài khoản trong Office.'}
                foreach($r in $records){if($r.LicenseStatus -eq 1){Log "$($r.Name) • đã kích hoạt"}else{Warn "$($r.Name) • trạng thái $($r.LicenseStatus)"}}
            }
        }
        'checksecurity'{
            $mp=if(Get-Command Get-MpComputerStatus -ErrorAction Ignore){Get-MpComputerStatus -ErrorAction Ignore}
            if($mp){Log "Defender • bảo vệ thời gian thực $($mp.RealTimeProtectionEnabled)"}else{Log 'Không đọc được trạng thái Defender.'}
            switch((Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System').EnableLUA){
                0 {Log 'Cấu hình UAC • Tắt'}
                1 {Log 'Cấu hình UAC • Bật'}
                default {Warn 'Chưa đọc được cấu hình UAC.'}
            }
            try{
                $bl=Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop
                $label="BitLocker $env:SystemDrive"
                switch([string]$bl.VolumeStatus){
                    'FullyDecrypted' {Log "$label • Ổ không mã hóa. Không cần xử lý."}
                    'EncryptionInProgress' {Warn "$label • Windows đang mã hóa, đã hoàn thành $($bl.EncryptionPercentage)%."}
                    'EncryptionPaused' {Warn "$label • Windows đang tạm dừng mã hóa."}
                    'DecryptionInProgress' {Warn "$label • Đang giải mã, còn $($bl.EncryptionPercentage)% dữ liệu mã hóa"}
                    'DecryptionPaused' {Warn "$label • Đã tạm dừng giải mã"}
                    'FullyEncrypted' {
                        if([string]$bl.ProtectionStatus -eq 'Off'){Warn "$label • Ổ vẫn mã hóa, bảo vệ đang tắt"}
                        else{Log "$label • Đã mã hóa, bảo vệ $($bl.ProtectionStatus)"}
                    }
                    default {Warn "$label • $($bl.VolumeStatus) • $($bl.ProtectionStatus)"}
                }
            }catch{Warn "Chưa đọc được BitLocker $env:SystemDrive • $($_.Exception.Message)"}
        }
        'pending'{
            if((New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired -or (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')){RestartNeeded}
            else{Log 'Windows Update chưa yêu cầu khởi động lại.'}
        }
    }
}
