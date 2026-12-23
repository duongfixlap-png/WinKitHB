function Get-HBFontSource($manifest){
    $target=Join-Path $work 'HBFonts'
    if($tech -and $mode -eq 'install'){
        $paths=@((Join-Path $root 'Bo_Font_Full'),(Join-Path ([IO.Path]::GetPathRoot($root)) 'Bo_Font_Full'))
        $parent=Split-Path $root -Parent
        if($parent){$paths+=Join-Path $parent 'Bo_Font_Full'}
        foreach($dir in $paths|Select-Object -Unique){
            if(![IO.Directory]::Exists($dir)){continue}
            Log "Kiểm tra bộ font • $dir"
            try{
                $target=Join-Path $work ([guid]::NewGuid().ToString('N'))
                [void][IO.Directory]::CreateDirectory($target)
                foreach($entry in $manifest){
                    if($control.Cancel){throw 'Đã dừng kiểm tra font.'}
                    $src=Join-Path $dir $entry.file
                    $dst=Join-Path $target $entry.file
                    [IO.File]::Copy($src,$dst,$false)
                    if((Digest $dst) -ne $entry.sha){throw "Sai nội dung $($entry.file)"}
                }
                return $target
            }catch{if($control.Cancel){throw};Log "Bộ font cục bộ chưa đủ • $($_.Exception.Message)"}
        }
    }
    $package=@{key='fontfull';type='zip';version='849';sha='7ae8418ffac08476e8a409efe103fb4873092e2007d23c713a053b1e788f4a94';url='https://github.com/duongfixlap-png/WinKitHB/releases/download/v1.0.0.10/Bo_Font_Full.zip'}
    $zip=GetPackage $package ($mode -eq 'refresh')
    if($mode -ne 'install'){return}
    if((Digest $zip) -ne $package.sha){throw 'Không xác minh được ZIP font.'}
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $target=Join-Path $work 'HBFonts'
    [IO.Compression.ZipFile]::ExtractToDirectory($zip,$target)
    foreach($entry in $manifest){
        if($control.Cancel){throw 'Đã dừng kiểm tra font.'}
        if((Digest (Join-Path $target $entry.file)) -ne $entry.sha){throw "Sai nội dung $($entry.file)"}
    }
    return $target
}
function Install-HBFonts {
    $manifest=ConvertFrom-Json -InputObject $opt.FontManifest
    if($manifest.Count -ne 849){throw 'Thiếu danh mục 849 tệp font HB.'}
    $dir=Get-HBFontSource $manifest
    if($mode -ne 'install'){return}
    Log 'Đã xác minh 849/849 tệp font HB.'
    $unique=@{}
    foreach($entry in $manifest){if(!$unique.ContainsKey($entry.sha)){$unique[$entry.sha]=$entry.file}}
    $fontDir=Join-Path $env:windir 'Fonts'
    $registry='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts'
    $registered=Get-Item -LiteralPath $registry
    $new=0;$existing=0;$failed=0
    try{
        foreach($name in $unique.Values){
            if($control.Cancel){Warn 'Đã dừng cài font.';break}
            $src=Join-Path $dir $name
            $dst=Join-Path $fontDir $name
            $label='HB '+[IO.Path]::GetFileNameWithoutExtension($name)+' (TrueType)'
            $copied=$false
            try{
                if([IO.File]::Exists($dst)){$existing++;continue}
                if($registered.GetValue($label) -and $registered.GetValue($label) -ne $name){throw 'Tên đăng ký đang được sử dụng.'}
                [IO.File]::Copy($src,$dst,$false)
                $copied=$true
                SetValue $registry $label $name 'String'
                if($registered.GetValue($label) -ne $name){throw 'Windows chưa ghi nhận font.'}
                $new++
            }catch{
                if($copied){[IO.File]::Delete($dst)}
                $failed++;Warn "$name • $($_.Exception.Message)"
            }
        }
    }finally{$registered.Dispose()}
    Log "Font HB • Thêm $new • Có sẵn $existing • Trùng nội dung $($manifest.Count-$unique.Count) • Lỗi $failed. Đăng nhập lại để nạp font."
}
function Set-HBNotifications {
    SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\PushNotifications' 'ToastEnabled' 0
    $suggestions='HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    foreach($flag in 'SubscribedContent-338389Enabled','SubscribedContent-310093Enabled','SoftLandingEnabled','SystemPaneSuggestionsEnabled'){
        SetValue $suggestions $flag 0
    }
    SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' 'ScoobeSystemSettingEnabled' 0
    Log 'Đã tắt thông báo bật lên và gợi ý Windows cho tài khoản hiện tại. Không thay đổi cấu hình Defender.'
}
function Get-UnpinVerb($item){
    $item.Verbs()|Where-Object {($_.Name -replace '&','').Trim() -match '^(Unpin from taskbar|Bỏ ghim (khỏi|khỏi thanh|từ) (thanh )?tác vụ)$'}|Select-Object -First 1
}
function Optimize-HBPins {
    Set-HBCheckedValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'ShowCopilotButton' 0
    $ids='^(Microsoft\.WindowsStore_8wekyb3d8bbwe|Microsoft\.XboxApp_8wekyb3d8bbwe|Microsoft\.GamingApp_8wekyb3d8bbwe|MicrosoftTeams_8wekyb3d8bbwe|MSTeams_8wekyb3d8bbwe|Microsoft\.Copilot_8wekyb3d8bbwe|Clipchamp\.Clipchamp_yxz26nhyzhsrt|Microsoft\.OutlookForWindows_8wekyb3d8bbwe)!'
    $shell=New-Object -ComObject Shell.Application
    $apps=$shell.Namespace('shell:AppsFolder')
    if(!$apps){throw 'Không đọc được danh sách ứng dụng Windows.'}
    $n=0
    foreach($item in $apps.Items()){
        if($control.Cancel){break}
        if($item.Path -notmatch $ids -and $item.Path -notmatch '^(MSEdge|Microsoft\.MicrosoftEdge_8wekyb3d8bbwe!.+)$' -and $item.Name -notmatch '^(Microsoft Edge|Microsoft Copilot|Copilot)$'){continue}
        $verb=Get-UnpinVerb $item
        if(!$verb){continue}
        $verb.DoIt()
        Start-Sleep -Milliseconds 600
        $again=$apps.ParseName($item.Path)
        if(!$again -or (Get-UnpinVerb $again)){Warn "Chưa xác minh được việc bỏ ghim $($item.Name)"}
        else{$n++;Log "Đã bỏ ghim • $($item.Name)"}
    }
    $pins=Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar'
    if([IO.Directory]::Exists($pins)){
        $folder=$shell.Namespace($pins)
        foreach($pin in $folder.Items()){
            if($control.Cancel){break}
            if($pin.Name -notmatch '^(Microsoft Edge|Microsoft Store|Xbox|Microsoft Teams|Microsoft Copilot|Copilot|Microsoft Clipchamp|Clipchamp|Outlook \(new\)|Outlook \(mới\))(\.lnk)?$'){continue}
            $link=$pin.Path
            $verb=Get-UnpinVerb $pin
            if(!$verb){Warn "Windows chưa cho phép bỏ ghim • $($pin.Name)";continue}
            $verb.DoIt()
            Start-Sleep -Milliseconds 600
            if([IO.File]::Exists($link)){Warn "Chưa xác minh được bỏ ghim • $link"}
            else{$n++;Log "Đã bỏ ghim • $link"}
        }
    }
    if(!$n){Log 'Không tìm thấy mục có thể bỏ ghim. Một số bản Windows không cung cấp thao tác này qua Explorer.'}
}
