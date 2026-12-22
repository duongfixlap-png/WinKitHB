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
function Test-HBStandardPatch($patch){
    if($patch.BrowseOnly -or $patch.IsHidden -or $patch.IsInstalled){return $false}
    if($patch.Title -match 'preview|insider|firmware|\bBIOS\b|\bUEFI\b|feature update|upgrade to windows|bản xem trước|nâng cấp lên windows|cập nhật tính năng|^Windows 1[01], version '){return $false}
    foreach($cat in $patch.Categories){
        if($cat.CategoryID -eq '3689BDC8-B205-4AF4-8D4A-A63924C5E9D5'){return $false}
    }
    return $true
}
function Find-HBPatches($session){
    $search=$session.CreateUpdateSearcher()
    $search.Online=$true
    $scan=$search.Search("IsInstalled=0 and IsHidden=0 and Type='Software' and BrowseOnly=0")
    if($scan.ResultCode -ne 2){throw "Windows Update quét không đầy đủ • $($scan.ResultCode)"}
    foreach($patch in $scan.Updates){
        if(Test-HBStandardPatch $patch){$patch}else{Log "Đã bỏ qua bản ngoài phạm vi • $($patch.Title)"}
    }
}
function Install-HBPatch($session,$patch){
    if(!$patch.EulaAccepted){$patch.AcceptEula()}
    $one=New-Object -ComObject Microsoft.Update.UpdateColl
    [void]$one.Add($patch)
    $installer=$session.CreateUpdateInstaller()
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
    $result=$installer.Install()
    $detail=$result.GetUpdateResult(0)
    if($result.RebootRequired){RestartNeeded}
    if($detail.ResultCode -ne 2){throw ('Cài không thành công • 0x{0:X8}' -f $detail.HResult)}
    Log "Đã cài • $($patch.Title)"
    if($result.RebootRequired){return 'restart'}
    return 'done'
}
function Invoke-HBPatchRounds($session){
    $seen=@{}
    for($round=1;$round -le 6;$round++){
        if($control.Cancel){Warn 'Đã dừng Windows Update.';return}
        Log "Đang quét bản vá Windows và .NET • lượt $round"
        $updates=@(Find-HBPatches $session)
        if(!$updates.Count){Log 'Không còn bản cập nhật tiêu chuẩn do Windows Update đề xuất trong lần quét này.';return}
        Log "Còn $($updates.Count) bản cập nhật tiêu chuẩn."
        $progressMade=$false
        foreach($patch in $updates){
            if($control.Cancel){Warn 'Đã dừng cập nhật.';return}
            $id="$($patch.Identity.UpdateID)/$($patch.Identity.RevisionNumber)"
            if($seen[$id]){continue}
            $seen[$id]=$true
            if($patch.InstallationBehavior.CanRequestUserInput){Warn "Cần xác nhận riêng • $($patch.Title)";continue}
            Log "Đang xử lý • $($patch.Title)"
            try{
                $outcome=Install-HBPatch $session $patch
                if($outcome -eq 'restart'){
                    RestartNeeded
                    Warn 'Cần khởi động lại để quét và cài tiếp các bản vá.'
                    return
                }
                if($outcome -eq 'stop'){Warn 'Đã dừng cập nhật.';return}
                $progressMade=$true
            }catch{Warn "$($patch.Title) • $($_.Exception.Message)"}
        }
        if(!$progressMade){Warn "Còn $($updates.Count) bản chưa hoàn tất. Xem nhật ký và Windows Update.";return}
    }
    $left=@(Find-HBPatches $session)
    if($left.Count){Warn "Đã đủ 6 lượt. Còn $($left.Count) bản cần kiểm tra."}else{Log 'Đã hoàn tất các bản vá tiêu chuẩn.'}
}
function Install-HBWindowsUpdates {
    Start-HBWindowsUpdate
    $session=New-Object -ComObject Microsoft.Update.Session
    $session.ClientApplicationID='WinKit HB'
    Invoke-HBPatchRounds $session
}
