function Get-StartupKind([string]$command){
    $text=[Environment]::ExpandEnvironmentVariables($command.Trim())
    if($text -notmatch '^(?:"([^"]+\.exe)"|(.+?\.exe))(?:\s|$)'){return 'other'}
    $file=if($Matches[1]){$Matches[1]}else{$Matches[2]}
    $exe=($file -split '[\\/]')[-1]
    if($exe -match '^EVKey(32|64)?\.exe$'){return 'key'}
    if($exe -match '^(Zalo|ZaloPC|ZaloCall|OneDrive|GoogleDriveFS|GoogleDriveSync|Dropbox|Zoom|ZoomIt|Teams|ms-teams|MSTeams|Skype|SkypeApp|Telegram|Viber|WhatsApp|Discord|Slack|Spotify|Steam|EpicGamesLauncher|Battle\.net|RiotClientServices|Chrome|msedge|Brave|CocCoc|firefox|uTorrent|qBittorrent|IDMan|UltraViewer_Desktop|UltraViewer|AnyDesk|TeamViewer|ShareX|Everything|PDF24|pdf24-assistant|UniKeyNT|UniKey|FoxitReader|FoxitPDFReader|AcroTray|AdobeCollabSync|Creative Cloud|WPSCloudSvr)\.exe$'){return 'app'}
    if($exe -eq 'browser.exe' -and $file -match '\\CocCoc\\'){return 'app'}
    if($exe -eq 'Update.exe' -and $file -match '\\(Teams|Discord|Slack|Zalo|WhatsApp)\\' -and $text -match '--processStart\s+"?(Teams|Discord|Slack|Zalo|WhatsApp)\.exe'){return 'app'}
    return 'other'
}
function Get-StartupItems {
    foreach($machine in $false,$true){
        $hive=if($machine){[Microsoft.Win32.Registry]::LocalMachine}else{[Microsoft.Win32.Registry]::CurrentUser}
        foreach($bucket in 'Run','Run32','StartupFolder'){
            $target="Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\$bucket"
            $items=@{}
            if($bucket -eq 'StartupFolder'){
                $folder=if($machine){[Environment]::GetFolderPath('CommonStartup')}else{[Environment]::GetFolderPath('Startup')}
                if(!$folder -or ![IO.Directory]::Exists($folder)){continue}
                foreach($link in Get-ChildItem -LiteralPath $folder -File){
                    try{
                        if($link.Extension -eq '.lnk'){
                            if(!$shell){$shell=New-Object -ComObject WScript.Shell}
                            $items[$link.Name]='"'+$shell.CreateShortcut($link.FullName).TargetPath+'"'
                        }elseif($link.Extension -eq '.exe'){$items[$link.Name]='"'+$link.FullName+'"'}
                    }catch{Log "Bỏ qua lối tắt không đọc được • $($link.Name)"}
                }
            }else{
                if(!$machine -and $bucket -eq 'Run32'){continue}
                $path=if($bucket -eq 'Run32'){'Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'}else{'Software\Microsoft\Windows\CurrentVersion\Run'}
                $run=$hive.OpenSubKey($path)
                if(!$run){continue}
                try{foreach($name in $run.GetValueNames()){if($name){$items[$name]=[string]$run.GetValue($name)}}}finally{$run.Dispose()}
            }
            foreach($name in $items.Keys){
                @{Hive=$hive;Path=$target;Name=$name;Label=$name;Bucket=$bucket;Kind=(Get-StartupKind $items[$name]);Machine=$machine;Store=$false}
            }
        }
    }
    $user=[Microsoft.Win32.Registry]::CurrentUser
    $root='Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
    foreach($family in 'MSTeams_8wekyb3d8bbwe','MicrosoftTeams_8wekyb3d8bbwe','SpotifyAB.SpotifyMusic_zpdnekdrzrea0','5319275A.WhatsAppDesktop_cv1g1gvanyjgm'){
        $group=$user.OpenSubKey("$root\$family")
        if(!$group){continue}
        try{
            foreach($id in $group.GetSubKeyNames()){
                if($id -notmatch 'Startup'){continue}
                @{Hive=$user;Path="$root\$family\$id";Name='State';Label="$family • $id";Bucket="Store\$family\$id";Kind='app';Machine=$false;Store=$true}
            }
        }finally{$group.Dispose()}
    }
}
function Set-StartupItem($item,$action){
    $hive=$item.Hive
    $name=$item.Name
    $key=$hive.OpenSubKey($item.Path)
    try{$before=if($key){$key.GetValue($name)}}finally{if($key){$key.Dispose()}}
    $store=$item.Store
    if($store){
        if($before -notin 0,1,2 -or $null -eq $before){return 'Giữ nguyên chính sách'}
        $state=[int]$before
        $enabled=$state -eq 2
    }else{
        if($null -ne $before -and ($before.Length -ne 12 -or $before[0] -notin 2,3,6,7)){return 'Giữ nguyên trạng thái lạ'}
        $enabled=$null -eq $before -or $before[0] -in 2,6
    }
    if($action -eq 'report'){if($enabled){return 'Bật'}else{return 'Tắt'}}
    if($item.Kind -eq 'other'){return 'Giữ nguyên'}
    if($item.Kind -eq 'key'){
        if($action -ne 'trim' -or !$opt.AutoKey -or $enabled -or $item.Machine){return 'Giữ nguyên'}
        $key=$hive.CreateSubKey($item.Path)
        try{$key.SetValue($name,[byte[]](2,0,0,0,0,0,0,0,0,0,0,0),[Microsoft.Win32.RegistryValueKind]::Binary)}finally{$key.Dispose()}
        return 'Đã bật EVKey'
    }
    $backupPath='Software\MayTinhCuongHB\StartupBackup\'+$item.Bucket
    if($action -eq 'trim'){
        if(!$enabled){return 'Đã tắt từ trước'}
        if($store){$old='2';$next=1;$kind='DWord'}
        else{
            $old=if($null -eq $before){'absent'}else{[Convert]::ToBase64String([byte[]]$before)}
            $next=[byte[]](@(3,0,0,0)+[BitConverter]::GetBytes([datetime]::UtcNow.ToFileTimeUtc()))
            $kind='Binary'
        }
        $marker=if($store){'1'}else{[Convert]::ToBase64String($next)}
        $backup=$hive.CreateSubKey($backupPath)
        try{$backup.SetValue($name,"$old|$marker")}finally{$backup.Dispose()}
        $key=$hive.CreateSubKey($item.Path)
        try{
            $key.SetValue($name,$next,[Microsoft.Win32.RegistryValueKind]$kind)
            $after=$key.GetValue($name)
            if(($store -and $after -ne 1) -or (!$store -and [Convert]::ToBase64String($after) -ne $marker)){throw 'Windows không lưu trạng thái'}
        }finally{$key.Dispose()}
        return 'Đã tắt'
    }
    if($action -ne 'undo'){throw 'Thao tác không hợp lệ'}
    $backup=$hive.OpenSubKey($backupPath,$true)
    if(!$backup){return 'Giữ nguyên'}
    try{
        $saved=$backup.GetValue($name)
        if(!$saved){return 'Giữ nguyên'}
        $old,$marker=$saved -split '\|',2
        if($enabled -or ($store -and $state -ne 1) -or (!$store -and [Convert]::ToBase64String([byte[]]$before) -ne $marker)){return 'Giữ thay đổi mới hơn'}
        $key=$hive.OpenSubKey($item.Path,$true)
        try{
            if($store){$key.SetValue($name,2,[Microsoft.Win32.RegistryValueKind]::DWord)}
            elseif($old -eq 'absent'){$key.DeleteValue($name)}
            else{
                $bytes=[Convert]::FromBase64String($old)
                if($bytes.Length -ne 12 -or $bytes[0] -notin 2,6){throw 'Bản sao trạng thái không hợp lệ'}
                $key.SetValue($name,$bytes,[Microsoft.Win32.RegistryValueKind]::Binary)
            }
            $backup.DeleteValue($name)
        }finally{$key.Dispose()}
        return 'Đã khôi phục'
    }finally{$backup.Dispose()}
}
function Invoke-StartupReview($action){
    $items=@(Get-StartupItems)
    $count=0
    if($action -eq 'trim' -and $opt.AutoKey){
        $exe=Join-Path $env:LOCALAPPDATA 'Programs\EVKey\EVKey64.exe'
        if(!($items|Where-Object {$_.Kind -eq 'key'})){
            if([IO.File]::Exists($exe)){
                Shortcut 'EVKey' $exe 'Startup'
                $items=@(Get-StartupItems)
            }else{Warn 'Chưa tìm thấy EVKey. Chọn cài EVKey trong mục Phần mềm nếu cần.'}
        }
    }
    foreach($item in $items){
        if($control.Cancel){break}
        try{
            $result=Set-StartupItem $item $action
            if($result -in 'Đã tắt','Đã khôi phục'){$count++}
            if($result -ne 'Giữ nguyên' -or $action -eq 'trim'){
                $scope=if($item.Machine){'Toàn máy'}else{'Cá nhân'}
                Log "$result • $($item.Label) • $scope"
            }
        }catch{Warn "$($item.Label) • $($_.Exception.Message)"}
    }
    if($action -ne 'report'){Log "Đã thay đổi $count ứng dụng ngoài EVKey. Áp dụng từ lần đăng nhập tiếp theo."}
}
