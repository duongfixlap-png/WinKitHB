function Start-HBWindowsUpdate {
    foreach($service in 'wuauserv','BITS'){
        $svc=Get-Service -Name $service
        if($svc.StartType -eq 'Disabled'){
            if((Get-CimInstance Win32_ComputerSystem).PartOfDomain -ne $false -or (Test-Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\WUServer') -or (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -ErrorAction Ignore).WUServer){
                throw "Máy được quản lý. Cần quản trị viên bật dịch vụ $service."
            }
            Set-Service -Name $service -StartupType Manual
            Log "Đã chuyển $service từ Tắt sang Thủ công để Windows cập nhật."
        }
        if($svc.Status -ne 'Running'){Start-Service -Name $service}
    }
}
function Test-HBExcludedUpdate($update,$depth=0){
    if($depth -gt 5){return $true}
    $info="$($update.Title) $($update.DriverClass) $($update.DriverModel) $($update.DriverHardwareID)"
    foreach($category in $update.Categories){$info+=' '+$category.Name}
    if($info -match 'firmware|BIOS|UEFI|system hardware update|microcode|system flash|flash update|phần sụn|f2e7dd72-6468-4e36-b6f1-6488f42c1b52'){return $true}
    if($update.Title -match '^(Dell|Lenovo|HP|Hewlett.Packard|ASUS|Acer).*Driver Update\s*\(' -and $update.DriverClass -notmatch '^(Net|Display|Media|Bluetooth|Printer|Camera|Image|AudioEndpoint)$'){return $true}
    foreach($child in $update.BundledUpdates){
        if(Test-HBExcludedUpdate $child ($depth+1)){return $true}
    }
    return $false
}
function Test-HBStandardPatch($patch){
    if(Test-HBExcludedUpdate $patch){return $false}
    if($patch.BrowseOnly -or $patch.IsHidden -or $patch.IsInstalled){return $false}
    if($patch.Title -match 'preview|insider|firmware|\bBIOS\b|\bUEFI\b|feature update|upgrade to windows|bản xem trước|nâng cấp lên windows|cập nhật tính năng|^Windows 1[01], version '){return $false}
    foreach($cat in $patch.Categories){
        if($cat.CategoryID -eq '3689BDC8-B205-4AF4-8D4A-A63924C5E9D5'){return $false}
    }
    return $true
}
function Test-HBDriver($u,$optional,$printer,$assigned=$false){
    if(Test-HBExcludedUpdate $u){return $false}
    $info="$($u.Title) $($u.DriverClass) $($u.DriverModel) $($u.DriverHardwareID)"
    if($u.IsHidden -or $u.IsInstalled -or $info -match 'preview|insider'){return $false}
    if($u.DriverClass -notmatch '^(Net|NetService|Display|System|Extension|Media|AudioEndpoint|AudioProcessingObject|Bluetooth|Printer|PrintQueue|Camera|Image|HIDClass|Keyboard|Mouse|Monitor|USB|USBDevice|SoftwareComponent|SCSIAdapter|HDC|DiskDrive|Ports|Sensor|Biometric|SmartCardReader|SDHost|WPD|Modem|SecurityDevices)$' -or !$u.DriverHardwareID){return $false}
    if($printer){return ($info -match 'Canon' -and $info -match $printer)}
    return ($optional -or (!$u.BrowseOnly -and ($assigned -or $u.IsDownloaded -or $u.AutoSelectOnWebSites -or $u.IsMandatory)))
}
function Find-HBPatches($session,$kind='Software',$optional=$false,$printer=''){
    $search=$session.CreateUpdateSearcher()
    $search.Online=$true
    $criteria="IsInstalled=0 and IsHidden=0 and Type='$kind'"
    $scan=$search.Search($criteria)
    if($scan.ResultCode -ne 2){throw "Windows Update quét không đầy đủ • $($scan.ResultCode)"}
    $assigned=@{}
    if($kind -eq 'Driver' -and !$optional -and !$printer -and $scan.Updates.Count){
        $auto=$search.Search("$criteria and IsAssigned=1")
        if($auto.ResultCode -ne 2){Warn 'Không kiểm tra được đầy đủ driver được phân phối tự động.'}
        foreach($item in $auto.Updates){if($item.Identity.UpdateID){$assigned[$item.Identity.UpdateID]=$true}}
    }
    foreach($patch in $scan.Updates){
        $eligible=if($kind -eq 'Driver'){Test-HBDriver $patch $optional $printer ($assigned.ContainsKey([string]$patch.Identity.UpdateID))}else{Test-HBStandardPatch $patch}
        if($eligible){$patch}
        elseif(!$printer){
            $why=if(Test-HBExcludedUpdate $patch){'BIOS, firmware hoặc gói chưa loại trừ được firmware'}elseif($kind -eq 'Driver'){"driver tùy chọn hoặc chưa xác định an toàn • $($patch.DriverClass) $($patch.DriverHardwareID)"}else{'ngoài phạm vi'}
            Log "Bỏ qua • $($patch.Title) • $why"
        }
    }
}
function Wait-HBInstaller($installer){
    for($i=0;$i -lt 60;$i++){
        if($control.Cancel){return $false}
        if(!$installer.IsBusy){return $true}
        if(!$i){Log 'Windows Update đang cài gói khác. Chờ tối đa 3 phút…'}
        Start-Sleep -Seconds 3
    }
    throw 'Windows Update vẫn đang bận cài gói khác sau 3 phút.'
}
function Install-HBPatch($session,$patch){
    if(Test-HBExcludedUpdate $patch){throw 'Không cài BIOS hoặc firmware.'}
    if(!$patch.EulaAccepted){$patch.AcceptEula()}
    $one=New-Object -ComObject Microsoft.Update.UpdateColl
    [void]$one.Add($patch)
    $installer=$session.CreateUpdateInstaller()
    if(!(Wait-HBInstaller $installer)){return 'stop'}
    if($installer.RebootRequiredBeforeInstallation){return 'restart'}
    if(!$patch.IsDownloaded){
        $download=$session.CreateUpdateDownloader()
        $download.Updates=$one
        $dl=$download.Download()
        if(!$patch.IsDownloaded){throw ('Không tải được • 0x{0:X8}' -f $dl.GetUpdateResult(0).HResult)}
    }
    if($control.Cancel){return 'stop'}
    $installer.Updates=$one
    $installer.AllowSourcePrompts=$false
    if(!(Wait-HBInstaller $installer)){return 'stop'}
    if($installer.RebootRequiredBeforeInstallation){return 'restart'}
    $result=$installer.Install()
    $detail=$result.GetUpdateResult(0)
    if($result.RebootRequired){RestartNeeded}
    if($detail.ResultCode -ne 2){throw ('Cài không thành công • 0x{0:X8}' -f $detail.HResult)}
    Log "Đã cài • $($patch.Title)"
    if($result.RebootRequired){Log 'Sẽ tiếp tục các gói Windows còn cho phép cài trước khi khởi động lại.'}
    return 'done'
}
function Invoke-HBPatchRounds($session,$kind='Software',$optional=$false,$printer=''){
    $label=if($kind -eq 'Driver'){'driver'}else{'bản vá Windows và .NET'}
    $attempts=@{}
    for($round=1;$round -le 6;$round++){
        if($control.Cancel){Warn 'Đã dừng Windows Update.';return}
        Log "Đang quét $label • lượt $round"
        $updates=@(Find-HBPatches $session $kind $optional $printer | Sort-Object -Property IsDownloaded -Descending)
        if(!$updates.Count){Log "Quét lại Windows Update • không còn $label trong phạm vi đã chọn.";return}
        Log "Còn $($updates.Count) gói • $label"
        $attempted=$false
        $hardware=@{}
        foreach($patch in $updates){
            if($control.Cancel){Warn 'Đã dừng cập nhật.';return}
            $id="$($patch.Identity.UpdateID)/$($patch.Identity.RevisionNumber)"
            if($attempts[$id] -ge 2){continue}
            if($patch.InstallationBehavior.CanRequestUserInput){Log "Cần xác nhận riêng • $($patch.Title)";continue}
            if($kind -eq 'Driver' -and $patch.DriverHardwareID){
                if($hardware[$patch.DriverHardwareID]){continue}
                $hardware[$patch.DriverHardwareID]=$true
            }
            $attempted=$true
            $attempts[$id]=1+[int]$attempts[$id]
            $step=if($patch.IsDownloaded){'Đã tải, đang cài'}else{'Đang tải và cài'}
            Log "$step • $($patch.Title)"
            try{
                $outcome=Install-HBPatch $session $patch
                if($outcome -eq 'restart'){
                    RestartNeeded
                    Warn "Windows yêu cầu khởi động lại. Cần quét tiếp $label sau đăng nhập."
                    return
                }
                if($outcome -eq 'stop'){Warn 'Đã dừng cập nhật.';return}
            }catch{
                Log "$($patch.Title) • $($_.Exception.Message)"
                if($_.Exception.Message -like '*sau 3 phút*'){Warn 'Còn gói chờ do Windows Update đang bận.';return}
            }
        }
        if(!$attempted){break}
        if($round -lt 6){Start-Sleep -Seconds 2}
    }
    $left=@(Find-HBPatches $session $kind $optional $printer)
    if(!$left.Count){Log "Đã hoàn tất $label.";return}
    foreach($item in $left){Log "Còn chờ • $($item.Title)"}
    Warn "Windows Update còn $($left.Count) gói $label chưa hoàn tất."
}
function Install-HBWindowsUpdates {
    Start-HBWindowsUpdate
    $session=New-Object -ComObject Microsoft.Update.Session
    $session.ClientApplicationID='WinKit HB'
    Invoke-HBPatchRounds $session
}
function Test-HBRebootPending {
    return ((New-Object -ComObject Microsoft.Update.SystemInfo).RebootRequired -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
        (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'))
}
function New-HBFinalSession {
    $session=New-Object -ComObject Microsoft.Update.Session
    $session.ClientApplicationID='WinKit HB'
    return $session
}
function Complete-HBSetupUpdate($results){
    if(!$tech -or $mode -ne 'install' -or $tasks -notcontains 'setupManual'){throw 'Chỉ áp dụng trong Setup 1 chạm.'}
    $required=@('wu','winpatch','rescan','pending')+@($tasks | Where-Object {$_ -match '^(optional$|scan$|canon:|printpkg:)'})
    $unfinished=@($required | Where-Object {$results[$_] -ne $true})
    if($unfinished.Count){
        Warn "Giữ nguyên Windows Update. Tác vụ chưa đạt • $($unfinished -join ', ')"
        return
    }
    if($control.Cancel -or $control.Restart){Warn 'Chưa chuyển chế độ Windows Update.';return}
    Log 'Quét xác nhận trước khi chuyển Windows Update sang thông báo trước khi tải.'
    $session=New-HBFinalSession
    $installer=$session.CreateUpdateInstaller()
    if($installer.IsBusy){Warn 'Windows Update vẫn đang cài. Giữ nguyên chế độ cập nhật.';return}
    $optional=$tasks -contains 'optional'
    for($pass=0;$pass -lt 2;$pass++){
        $software=@(Find-HBPatches $session 'Software')
        if($control.Cancel){Warn 'Đã dừng kiểm tra.';return}
        $drivers=@(Find-HBPatches $session 'Driver' $optional)
        $remaining=$software+$drivers
        if($control.Cancel){Warn 'Đã dừng kiểm tra.';return}
        if($control.Restart -or $installer.RebootRequiredBeforeInstallation -or (Test-HBRebootPending)){
            RestartNeeded
            Warn 'Windows vừa yêu cầu khởi động lại. Chưa chuyển sang thủ công.'
            return
        }
        if(!$remaining.Count -or $pass -or $script:warning -or $installer.IsBusy){break}
        Log "Phát hiện thêm $($remaining.Count) gói. Cài bổ sung trước khi xác nhận lại."
        if($drivers.Count){Invoke-HBPatchRounds $session 'Driver' $optional}
        if($software.Count -and !$control.Cancel -and !$control.Restart){Invoke-HBPatchRounds $session 'Software'}
        if($control.Cancel -or $control.Restart -or $script:warning){Warn 'Chưa hoàn tất lượt cài bổ sung. Giữ nguyên Windows Update.';return}
        Scan $true
    }
    if($remaining.Count -or $script:warning -or $installer.IsBusy){
        foreach($u in $remaining){Log "Còn chờ • $($u.Title)"}
        Warn 'Còn cập nhật hoặc chưa xác minh được kết quả. Giữ nguyên chế độ Windows Update.'
        return
    }
    Log 'Đã xác nhận hết bản vá và driver phù hợp.'
    $edition=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
    if($edition -notmatch '^(Professional|Enterprise|Education|IoTEnterprise)' -or
        (Get-CimInstance Win32_ComputerSystem).PartOfDomain -ne $false -or
        (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate' -ErrorAction Ignore).WUServer -or
        (Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update' -ErrorAction Ignore).AllowAutoUpdate_ProviderSet){
        Log 'Giữ nguyên Windows Update vì phiên bản Windows không hỗ trợ hoặc máy có chính sách quản lý.'
        return
    }
    if($control.Cancel -or $control.Restart){Warn 'Chưa chuyển chế độ Windows Update.';return}
    ChangeUpdateMode 'wumanual'
    $au=Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -ErrorAction Stop
    if($au.AUOptions -ne 2 -or $au.NoAutoUpdate -ne 0){throw 'Chưa xác minh được chính sách Windows Update.'}
    Log 'Đã lưu chế độ thông báo trước khi tải. Vẫn có thể kiểm tra và cài bản vá thủ công.'
}
