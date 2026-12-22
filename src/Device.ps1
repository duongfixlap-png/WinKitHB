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
function Canon($model,[bool]$repair=$false){
    $pages=@{'2900'='0100278201';'3000'='0100274001';'3300'='0100276401';'6030'='0101058901';'6230'='0101059301';'3010'='0100367301';'241'='0100772902';'244'='0100772901';'251'='imageCLASS%20LBP251dw/model'}
    $url='https://vn.canon/en/support/'+$pages[$model]
    Log "Canon Việt Nam • $url"
    Spool
    $match="(?i)(Canon|LBP|MF).*$model"
    $device=@(Get-CimInstance Win32_PnPEntity|Where-Object {"$($_.Name) $($_.HardwareID)" -match $match})
    $queues=@(Get-Printer|Where-Object {"$($_.Name) $($_.DriverName)" -match $match})
    if(!$device.Count -and !$queues.Count -and $repair){throw 'Chưa nhận USB. Kiểm tra nguồn, đổi cáp và cắm trực tiếp vào cổng khác, rồi quét lại.'}
    if(!$queues.Count -or ($device|Where-Object ConfigManagerErrorCode -ne 0)){
        try{InstallDrivers $model}catch{Warn "Windows Update • $($_.Exception.Message)"}
        $queues=@(Get-Printer|Where-Object {"$($_.Name) $($_.DriverName)" -match $match})
    }
    if(!$queues.Count -and $opt.Inf){
        if(![IO.File]::Exists($opt.Inf) -or [IO.Path]::GetExtension($opt.Inf) -ne '.inf'){throw 'Không đọc được tệp INF Canon đã chọn.'}
        $inf=[IO.File]::ReadAllText($opt.Inf)
        if($inf -notmatch 'Canon' -or $inf -notmatch $model){throw "Tệp INF không ghi nhận model Canon $model."}
        Exec 'pnputil.exe' ('/add-driver '+(QuotePath $opt.Inf)+' /install')
        $queues=@(Get-Printer|Where-Object {"$($_.Name) $($_.DriverName)" -match $match})
    }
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
                    'FullyDecrypted' {Log "$label • Đã giải mã hoàn toàn"}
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
