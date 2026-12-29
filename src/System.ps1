function SetValue($path,$key,$value,$kind='DWord'){
    if(!(Test-Path -LiteralPath $path)){New-Item -Path $path -Force|Out-Null}
    New-ItemProperty -LiteralPath $path -Name $key -PropertyType $kind -Value $value -Force|Out-Null
}
function Feature($id,[bool]$disable=$false){
    if($id -notmatch '^[a-zA-Z0-9.-]+$'){throw 'Tên tính năng không hợp lệ.'}
    $f=Get-WindowsOptionalFeature -Online -FeatureName $id
    if(!$f){throw "Phiên bản Windows này không có $id."}
    if($disable){
        if($f.State -eq 'Disabled'){Log 'Đã tắt.';return}
        $r=Disable-WindowsOptionalFeature -Online -FeatureName $id -NoRestart
    }else{
        if($f.State -eq 'Enabled'){Log 'Đã bật.';return}
        $r=Enable-WindowsOptionalFeature -Online -FeatureName $id -All -NoRestart
    }
    if($r.RestartNeeded){RestartNeeded}
}
function FontInstall($dir){
    if(!$dir -or !(Test-Path -LiteralPath $dir)){throw 'Chưa chọn nguồn font hợp lệ.'}
    $files=@(Get-ChildItem -LiteralPath $dir -File |Where-Object Extension -in '.ttf','.otf')
    if(!$files.Count){throw 'Không có tệp .ttf hoặc .otf trong thư mục.'}
    $count=0
    foreach($file in $files){
        if($control.Cancel){break}
        $dest=Join-Path "$env:windir\Fonts" $file.Name
        if(Test-Path -LiteralPath $dest){continue}
        if($file.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
        $fonts=New-Object Drawing.Text.PrivateFontCollection
        try{
            $fonts.AddFontFile($file.FullName)
            if(!$fonts.Families.Count){throw 'Không đọc được họ font.'}
            $label=$file.BaseName+' (TrueType)'
            [IO.File]::Copy($file.FullName,$dest,$false)
            SetValue 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts' $label $file.Name 'String'
            $count++
        }catch{Warn "$($file.Name) • $($_.Exception.Message)"}
        finally{$fonts.Dispose()}
    }
    Log "Đã thêm $count font. Đăng nhập lại để nạp font."
}
function ChangeUpdateMode($key){
    $os=Get-CimInstance Win32_OperatingSystem
    if($os.Caption -match 'Home' -or (Get-CimInstance Win32_ComputerSystem).PartOfDomain){throw 'Chính sách này chỉ áp dụng cho bản Pro trở lên chưa tham gia miền.'}
    $au='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'
    $own='HKLM:\SOFTWARE\MayTinhCuongHB\Update'
    $before=Get-ItemProperty -LiteralPath $au -ErrorAction Ignore
    $settings=Get-ItemProperty -LiteralPath $own -ErrorAction Ignore
    if(!$settings -and ($null -ne $before.NoAutoUpdate -or $null -ne $before.AUOptions)){throw 'Đã có chính sách bên ngoài WinKit, giữ nguyên.'}
    if($settings -and ($before.NoAutoUpdate -ne $settings.NoAutoUpdate -or $before.AUOptions -ne $settings.AUOptions)){throw 'Chính sách đã bị thay đổi từ bên ngoài, giữ nguyên.'}
    if($key -eq 'wuon'){
        if($settings){
            foreach($n in 'NoAutoUpdate','AUOptions'){
                Remove-ItemProperty -LiteralPath $au -Name $n
                Remove-ItemProperty -LiteralPath $own -Name $n
            }
            Remove-Item -LiteralPath $own
        }
    }else{
        foreach($path in $au,$own){SetValue $path 'NoAutoUpdate' ([int]($key -eq 'wuoff'));SetValue $path 'AUOptions' 2}
    }
    Log 'Đăng nhập lại hoặc khởi động lại để Windows nạp chính sách.'
}
function Set-SetupUac {
    if(!$tech -or $mode -ne 'install' -or $req.ConfirmedSetup -ne $true){throw 'Thiếu xác nhận Setup 1 chạm của kỹ thuật viên.'}
    if((Get-CimInstance Win32_ComputerSystem).PartOfDomain -ne $false){throw 'Không đổi UAC trên máy thuộc miền hoặc chưa xác định được trạng thái miền.'}
    $policy='HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
    $current=Get-ItemPropertyValue -LiteralPath $policy -Name EnableLUA
    if($current -eq 0){Log 'UAC đã được cấu hình tắt.';return}
    if($current -ne 1){throw 'Không xác định được cấu hình UAC.'}
    Set-ItemProperty -LiteralPath $policy -Name EnableLUA -Value 0 -Type DWord
    if((Get-ItemPropertyValue -LiteralPath $policy -Name EnableLUA) -ne 0){throw 'Không lưu được cấu hình UAC.'}
    Log 'Đã lưu cấu hình tắt UAC. Có hiệu lực sau khi khởi động lại.'
    RestartNeeded
}
function Set-HBVietnamRegion {
    $zone='SE Asia Standard Time'
    $geo=[Globalization.RegionInfo]::new('vi-VN').GeoId
    Set-TimeZone -Id $zone -ErrorAction Stop
    Set-WinCultureFromLanguageListOptOut -OptOut $true -ErrorAction Stop
    Set-Culture -CultureInfo ([Globalization.CultureInfo]::new('vi-VN',$false)) -ErrorAction Stop
    Set-WinHomeLocation -GeoId $geo -ErrorAction Stop
    $intl='HKCU:\Control Panel\International'
    $formats=@{sShortDate='dd/MM/yyyy';sShortTime='HH:mm';sTimeFormat='HH:mm:ss';iTime='1';iTLZero='1'}
    foreach($entry in $formats.GetEnumerator()){SetValue $intl $entry.Key $entry.Value 'String'}
    $state=Get-ItemProperty -LiteralPath $intl
    if((Get-TimeZone).Id -ne $zone -or (Get-WinHomeLocation).GeoId -ne $geo -or $state.LocaleName -ne 'vi-VN'){
        throw 'Chưa xác minh được múi giờ, quốc gia hoặc định dạng vùng Việt Nam.'
    }
    foreach($entry in $formats.GetEnumerator()){
        if($state.($entry.Key) -ne $entry.Value){throw "Windows chưa lưu định dạng $($entry.Key)."}
    }
    Log 'Đã xác minh Hà Nội UTC+7 • Việt Nam • vi-VN • dd/MM/yyyy • HH:mm:ss. Đăng nhập lại để các ứng dụng nhận định dạng mới.'
}
function Sync-HBClock {
    $managed=(Get-CimInstance Win32_ComputerSystem).PartOfDomain -ne $false -or (Test-Path 'HKLM:\SOFTWARE\Policies\Microsoft\W32Time')
    $svc=Get-Service -Name W32Time -ErrorAction Stop
    if($svc.StartType -eq 'Disabled'){
        if($managed){Warn 'Windows Time bị tắt trên máy được quản lý. Giữ nguyên chính sách.';return}
        Set-Service -Name W32Time -StartupType Manual -ErrorAction Stop
    }
    $reload=$false
    $base='HKLM:\SYSTEM\CurrentControlSet\Services\W32Time'
    if(!$managed){
        $client="$base\TimeProviders\NtpClient"
        if((Get-ItemProperty -LiteralPath $client).Enabled -ne 1){SetValue $client Enabled 1;$reload=$true}
    }
    if($svc.Status -ne 'Running'){Start-Service -Name W32Time -ErrorAction Stop}
    if(!$managed){
        $cfg=Get-ItemProperty -LiteralPath "$base\Parameters"
        if($cfg.Type -notin 'NTP','AllSync' -or [string]::IsNullOrWhiteSpace($cfg.NtpServer)){
            Exec 'w32tm.exe' '/config /manualpeerlist:"time.windows.com,0x9" /syncfromflags:manual /update' @(0) 1
        }elseif($reload){Exec 'w32tm.exe' '/config /update' @(0) 1}
    }
    for($attempt=1;$attempt -le 3;$attempt++){
        if($control.Cancel){Warn 'Đã dừng đồng bộ giờ.';return}
        try{
            Exec 'w32tm.exe' '/resync /rediscover' @(0) 1
            Log 'Windows Time đã hoàn tất lệnh đồng bộ thời gian.'
            return
        }catch{
            if($attempt -eq 3){throw "Chưa đồng bộ được giờ sau 3 lần. Kiểm tra mạng và nguồn thời gian. $($_.Exception.Message)"}
            Log "Chưa đồng bộ được giờ ở lần $attempt. Đang chờ mạng…"
            Start-Sleep -Seconds 4
        }
    }
}
function LocalSetup($key){
    $explorer='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer'
    $advanced="$explorer\Advanced"
    $desk="$explorer\HideDesktopIcons\NewStartPanel"
    $build=[int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber
    switch -Regex ($key){
        '^app:(.+)$'{
            $appId=$Matches[1]
            InstallApp $appId
            if($mode -eq 'install' -and !$control.Cancel -and $appId -eq 'Google.Chrome' -and $tasks -notcontains 'chromeVi'){Set-HBChromeVietnamese}
            break
        }
        '^chromeVi$'{Set-HBChromeVietnamese;break}
        '^compactTray$'{Set-HBTray $build;break}
        '^canon:(.+)$'{Canon $Matches[1];break}
        '^printpkg:([a-z0-9]+):(\d+)$'{Install-CatalogPrinter $Matches[1] ([int]$Matches[2]);break}
        '^ft:(.+)$'{Feature $Matches[1] ($opt.Disable -contains $key);break}
        '^cap:(.+)$'{
            $id=$Matches[1];$c=Get-WindowsCapability -Online -Name $id
            if(!$c){throw 'Windows không có tính năng này.'}
            if($opt.Disable -contains $key){$r=Remove-WindowsCapability -Online -Name $id}else{$r=Add-WindowsCapability -Online -Name $id}
            if($r.RestartNeeded){RestartNeeded};break
        }
        '^reg:(.+)$'{
            $toggle=$Matches[1]
            if($toggle -eq 'TaskbarAlignment' -and $build -lt 22000){Log 'Windows 10 đã căn trái.';break}
            $rows=$tweaks.($toggle)
            if(!$rows){throw 'Chưa có cấu hình WinUtil.'}
            foreach($entry in $rows){
                $v=$entry.Value
                if($toggle -in 'TaskbarAlignment','TaskView','TaskbarSearch'){$v=0}
                SetValue ($entry.Path.Replace('HKU:\','Registry::HKEY_USERS\')) $entry.Name $v $entry.Type
            }
            break
        }
        '^remove:(.+)$'{
            $packageName=$Matches[1]
            Get-AppxPackage -Name $packageName -ErrorAction Stop | Remove-AppxPackage -ErrorAction Stop
            if(Get-AppxPackage -Name $packageName -ErrorAction Stop){Warn "Vẫn còn gói Store • $packageName"}
            break
        }
        '^scan$'{Scan;break}
        '^winpatch$'{Install-HBWindowsUpdates;break}
        '^wu$'{InstallDrivers '' ($tasks -contains 'optional');break}
        '^optional$'{
            if($tasks -notcontains 'wu'){InstallDrivers '' $true}
            elseif($setupResults['wu'] -ne $true){Warn 'Lượt cài chung chưa xác minh hết driver tùy chọn.'}
            else{Log 'Đã kiểm tra driver tùy chọn trong lượt cài chung.'}
            break
        }
        '^rescan$'{
            if(!$control.Cancel -and ($tasks -contains 'wu' -or $tasks -contains 'optional' -or $tasks -contains 'winpatch')){
                Log 'Kiểm tra cuối • quét lại các nhóm Windows Update đã chọn.'
                if($tasks -contains 'wu' -or $tasks -contains 'optional'){InstallDrivers '' ($tasks -contains 'optional')}
                if(!$control.Cancel -and $tasks -contains 'winpatch'){Install-HBWindowsUpdates}
            }
            Scan $true;break
        }
        '^netfx$'{if($build -ge 28000){Warn 'Bản Windows này dùng bộ cài .NET 3.5 riêng. Xem mục Công cụ.'}else{Feature 'NetFx3'};break}
        '^dx$'{
            $exe=GetPackage $packages['dx'] ($mode -eq 'refresh')
            if($mode -eq 'install'){
                $dir=Join-Path $work 'dx'
                [void][IO.Directory]::CreateDirectory($dir)
                Exec $exe ('/Q /T:'+(QuotePath $dir))
                Exec "$dir\DXSETUP.exe" '/silent'
            }
            break
        }
        '^(esign|itax)$'{
            $setup=$opt[$key]
            if(!$setup){throw 'Mở trang Cục Thuế trong Công cụ và chọn tệp cài chính hãng.'}
            if([IO.Path]::GetExtension($setup) -eq '.msi'){Exec 'msiexec.exe' ('/i '+(QuotePath $setup)+' /qn /norestart')}
            elseif([IO.Path]::GetExtension($setup) -eq '.exe'){Exec $setup '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART'}
            else{throw 'Cần bộ cài .exe hoặc .msi do kỹ thuật viên chọn.'}
            break
        }
        '^office$'{InstallOffice;break}
        '^shortcuts$'{Add-HBDesktopApps $true;break}
        '^officecfg$'{
            if(Get-Process WINWORD -ErrorAction Ignore){throw 'Đóng Word trước khi chỉnh.'}
            $word=New-Object -ComObject Word.Application
            try{$word.Options.MeasurementUnit=2;$word.Options.SaveInterval=5}finally{$word.Quit();[void][Runtime.InteropServices.Marshal]::ReleaseComObject($word)}
            break
        }
        '^fontcheck$'{
            $fontNames=(Get-Item 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Fonts').GetValueNames()
            foreach($regex in '^VNI','^\.Vn','^(Arial|Times New Roman|Calibri|Noto Sans)'){Log "$regex • $(($fontNames -match $regex).Count) font"}
            break
        }
        '^unicode$'{
            $font=GetPackage $packages['unicode'] ($mode -eq 'refresh')
            if($mode -eq 'install'){
                $folder=Join-Path $work 'font'
                [void][IO.Directory]::CreateDirectory($folder)
                Copy-Item -LiteralPath $font -Destination "$folder\NotoSans-Variable.ttf"
                FontInstall $folder
            };break
        }
        '^(vni|abc|fontcustom)$'{FontInstall $opt[$key];break}
        '^desktop$'{
            SetValue $advanced HideIcons 0
            foreach($guid in '{20D04FE0-3AEA-1069-A2D8-08002B30309D}','{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}','{645FF040-5081-101B-9F08-00AA002F954E}'){
                SetValue $desk $guid 0
                SetValue "$explorer\HideDesktopIcons\ClassicStartMenu" $guid 0
            }
            break
        }
        '^appicons$'{Add-HBDesktopApps;break}
        '^(diagnosticMin|backgroundOff)$'{Set-HBPrivacy $key $build;break}
        '^networkicon$'{SetValue $desk '{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}' 0;break}
        '^usericon$'{SetValue $desk '{59031a47-3f72-44a7-89c5-5595fe6b30ee}' 0;break}
        '^explorer$'{SetValue $advanced 'LaunchTo' 1;break}
        '^searchIcon$'{
            SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'SearchboxTaskbarMode' 1
            SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings' 'IsDynamicSearchBoxEnabled' 0
            Log 'Đã đặt tìm kiếm dạng biểu tượng. Đăng nhập lại nếu chưa thấy thay đổi.'
            break
        }
        '^cleanPins$'{Optimize-HBPins;break}
        '^quietApps$'{Set-HBNotifications;break}
        '^fontfull$'{Install-HBFonts;break}
        '^wallpaper$'{
            if(!$tech -or $mode -ne 'install'){throw 'Chỉ áp dụng hình nền khi cài máy bằng bản kỹ thuật viên.'}
            $wall=[HB.Wallpaper]::Apply($build)
            Log "Đã đặt hình nền cho tài khoản hiện tại • $wall"
            break
        }
        '^recent$'{SetValue $explorer 'ShowRecent' 0;SetValue $explorer 'ShowFrequent' 0;break}
        '^widgets$'{
            if($build -ge 22000){SetValue $advanced TaskbarDa 0;SetValue $advanced TaskbarMn 0}
            else{SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Feeds' ShellFeedsTaskbarViewMode 2}
            break
        }
        '^classic$'{
            if($build -ge 22000){$null=New-Item -Path 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' -Value '' -Force}
            break
        }
        '^motion$'{SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' EnableTransparency 0;break}
        '^balanced$'{Exec 'powercfg.exe' '/setactive SCHEME_BALANCED';break}
        '^high$'{Exec 'powercfg.exe' '/setactive SCHEME_MIN';break}
        '^gamebar$'{SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' AppCaptureEnabled 0;SetValue 'HKCU:\System\GameConfigStore' GameDVR_Enabled 0;break}
        '^trim$'{& "$env:windir\system32\fsutil.exe" behavior query DisableDeleteNotify |ForEach-Object {Log $_};break}
        '^power$'{foreach($a in 'monitor-timeout-dc 5','monitor-timeout-ac 15','standby-timeout-dc 15','standby-timeout-ac 0'){Exec 'powercfg.exe' "/change $a"};break}
        '^startup$'{Invoke-StartupReview 'report';break}
        '^startupTrim$'{Invoke-StartupReview 'trim';break}
        '^startupUndo$'{Invoke-StartupReview 'undo';break}
        '^temp$'{
            $n=0
            foreach($f in Get-ChildItem -LiteralPath ([IO.Path]::GetTempPath()) -File -ErrorAction Ignore){
                if($f.LastWriteTime -lt (Get-Date).AddDays(-7) -and $f.Extension -in '.tmp','.temp','.etl' -and !($f.Attributes -band [IO.FileAttributes]::ReparsePoint)){
                    try{[IO.File]::Delete($f.FullName);$n++}catch{}
                }
            }
            Log "Dọn $n tệp tạm.";break
        }
        '^delivery$'{Delete-DeliveryOptimizationCache -Force;break}
        '^name$'{
            $identity=[Security.Principal.WindowsIdentity]::GetCurrent()
            $acct=Get-LocalUser -SID $identity.User
            if(!$acct -or $acct.PrincipalSource -ne 'Local'){throw 'Giữ nguyên tài khoản miền hoặc Microsoft.'}
            Set-LocalUser -SID $identity.User -FullName 'Máy Tính HB'
            if((Get-LocalUser -SID $identity.User).FullName -ne 'Máy Tính HB'){throw 'Chưa cập nhật được tên.'}
            Log 'Đã đặt tên hiển thị Máy Tính HB. Không đổi tên máy hoặc hồ sơ.';break
        }
        '^region$'{Set-HBVietnamRegion;break}
        '^timesync$'{Sync-HBClock;break}
        '^sticky$'{SetValue 'HKCU:\Control Panel\Accessibility\StickyKeys' Flags '506' String;break}
        '^privacy$'{SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' Enabled 0;SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' SystemPaneSuggestionsEnabled 0;break}
        '^restore$'{Checkpoint-Computer -Description 'WinKit HB' -RestorePointType MODIFY_SETTINGS;break}
        '^restore(On|Off)$'{Set-HBRestore $key;break}
        '^cortanaOff$'{Set-HBCortana;break}
        '^wu(on|off|manual)$'{ChangeUpdateMode $key;break}
        '^disksettings$'{Start-Process "$env:windir\System32\control.exe" -ArgumentList '/name Microsoft.BitLockerDriveEncryption';Warn 'Kiểm tra và quyết định tại bảng điều khiển BitLocker.';break}
        '^setupUac$'{Set-SetupUac;break}
        '^uacsettings$'{Start-Process "$env:windir\System32\UserAccountControlSettings.exe";Warn 'Xác nhận trong cửa sổ UAC.';break}
        '^defender$'{Start-Process 'windowsdefender://threat/';Warn 'Xác nhận trong Bảo mật Windows.';break}
        '^(info|disk|battery|connect|license|pending|checksecurity)$'{DeviceInfo $key;break}
        '^fix2900$'{Canon '2900' $true;break}
        '^spool$'{Spool $true;break}
        '^(online|queue|paper|setprinter|testprint)$'{PrintAction $key;break}
        '^printpdf$'{Feature 'Printing-PrintToPDFServices-Features';Spool;if(!(Get-Printer -Name 'Microsoft Print to PDF' -ErrorAction Ignore)){Warn 'Chưa có hàng đợi Microsoft Print to PDF.'};break}
        '^(share|lan|map)$'{ShareAction $key;break}
        '^dns$'{Clear-DnsClientCache;$null=Resolve-DnsName www.microsoft.com -DnsOnly;Log 'Đã phân giải DNS.';break}
        '^updatefix$'{Start-Service wuauserv;Start-Service bits;$null=(New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0");Log 'Đã quét lại Windows Update.';break}
        '^integrity$'{Exec 'dism.exe' '/Online /Cleanup-image /Restorehealth /NoRestart' @(0,3010) 120;Exec 'sfc.exe' '/scannow' @(0) 120;Log 'Xem chi tiết trong Windows\Logs\CBS\CBS.log';break}
        '^audio$'{Restart-Service Audiosrv;if((Get-Service Audiosrv).Status -ne 'Running'){throw 'Windows Audio chưa chạy.'};break}
        '^icons$'{Exec 'ie4uinit.exe' '-show';break}
        default{throw "Không nhận diện tác vụ $key"}
    }
}
