function Convert-AppVersion($value){
    if([string]$value -match '^\s*(\d+\.\d+(?:\.\d+){0,2})(?:\s|$|[-+])'){
        try{
            $v=[version]$Matches[1]
            return [version]::new($v.Major,$v.Minor,[Math]::Max(0,$v.Build),[Math]::Max(0,$v.Revision))
        }catch{}
    }
}
function Read-AppFeed([string]$text){
    if(!$opt.CatalogKey -or $text.Length -gt 262144){throw 'Thiếu khóa hoặc danh mục quá lớn.'}
    $parts=$text.Trim().Split('.')
    if($parts.Count -ne 2){throw 'Định dạng danh mục không hợp lệ.'}
    $payload=[Convert]::FromBase64String($parts[1])
    $rsa=New-Object Security.Cryptography.RSACryptoServiceProvider
    try{
        $rsa.PersistKeyInCsp=$false
        $rsa.FromXmlString($opt.CatalogKey)
        if(!$rsa.VerifyData($payload,[Security.Cryptography.CryptoConfig]::MapNameToOID('SHA256'),[Convert]::FromBase64String($parts[0]))){throw 'Sai chữ ký danh mục.'}
    }finally{$rsa.Dispose()}
    $body=[Text.Encoding]::UTF8.GetString($payload)
    $prefix='WinKitHB-Catalog-1|'
    if(!$body.StartsWith($prefix)){throw 'Sai loại danh mục.'}
    $items=@{}
    foreach($item in (ConvertFrom-Json -InputObject $body.Substring($prefix.Length))){
        if($item.sha -notmatch '^[a-f0-9]{64}$' -or $item.url -notmatch '^https://' -or $items.ContainsKey($item.key)){throw 'Dữ liệu danh mục không hợp lệ.'}
        $items[$item.key]=$item
    }
    return $items
}
function Get-AppFeed {
    $r=[Net.HttpWebRequest]::Create('https://raw.githubusercontent.com/duongfixlap-png/WinKitHB/main/assets/catalog.hbs')
    $r.Timeout=5500;$r.ReadWriteTimeout=5500;$r.AllowAutoRedirect=$false
    $response=$r.GetResponse()
    try{
        $reader=[IO.StreamReader]::new($response.GetResponseStream())
        $buf=New-Object 'char[]' 262145
        $count=$reader.ReadBlock($buf,0,$buf.Length)
        return [string]::new($buf,0,$count)
    }finally{$response.Dispose()}
}
function Initialize-AppFeed {
    if($script:feedChecked){return}
    $script:feedChecked=$true
    $script:feedItems=@{}
    if(!$opt.CatalogKey){return}
    try{
        $data=Get-AppFeed
        $script:feedItems=Read-AppFeed $data
        $script:feedText=$data
        Log 'Đã xác minh danh mục phần mềm từ GitHub.'
    }catch{Log "Dùng danh mục tích hợp • $($_.Exception.Message)"}
}
function Get-WinGetInfo($p){
    if($p.key -in 'lamquangminh.EVKey','CocCoc.CocCoc' -or $script:wgUnavailable){return}
    if(!$script:wgPath){
        $app=Get-AppxPackage -Name Microsoft.DesktopAppInstaller -ErrorAction Ignore | Where-Object PublisherId -eq '8wekyb3d8bbwe' | Select-Object -First 1
        $script:wgPath="$($app.InstallLocation)\winget.exe"
        if(!$app -or ![IO.File]::Exists($script:wgPath)){$script:wgUnavailable=$true;return}
    }
    $psi=[Diagnostics.ProcessStartInfo]::new($script:wgPath,"show --id $($p.key) -e --source winget --disable-interactivity --accept-source-agreements")
    $psi.UseShellExecute=$false;$psi.CreateNoWindow=$true
    $psi.RedirectStandardOutput=$true;$psi.StandardOutputEncoding=[Text.Encoding]::UTF8
    $proc=[Diagnostics.Process]::Start($psi)
    try{
        $read=$proc.StandardOutput.ReadToEndAsync()
        if(!$proc.WaitForExit(8000)){$script:wgUnavailable=$true;$proc.Kill();return}
        if($proc.ExitCode -ne 0 -or !$read.Wait(1000)){return}
        $s=$read.Result
        $fields=@{}
        foreach($label in 'Version','Installer Type','Installer Url','Installer SHA256'){
            if($s -notmatch "(?im)^[ \t]*$label[ \t]*:[ \t]*([^\r\n]+)"){return}
            $fields[$label]=$Matches[1].Trim()
        }
        if($fields['Installer Type'] -ne $p.type -or $fields['Installer Url'] -notmatch '^https://' -or $fields['Installer SHA256'] -notmatch '^[0-9a-f]{64}$'){return}
        return @{key=$p.key;type=$p.type;version=$fields.Version;sha=$fields['Installer SHA256'];url=$fields['Installer Url']}
    }finally{$proc.Dispose()}
}
function Get-AppTarget($p){
    Initialize-AppFeed
    $target=$p
    $signed=$script:feedItems[$p.key]
    if($signed -and $signed.type -eq $p.type -and (Convert-AppVersion $signed.version) -ge (Convert-AppVersion $p.version)){$target=$signed}
    try{
        $wg=Get-WinGetInfo $p
        if($wg -and (Convert-AppVersion $wg.version) -and ((Convert-AppVersion $wg.version) -gt (Convert-AppVersion $target.version) -or ($wg.sha -eq $target.sha -and $wg.url -ne $target.url))){
            $target=$wg;Log "WinGet • $($wg.version)"
        }
    }catch{Log 'Không kiểm tra được WinGet, tiếp tục với danh mục đã xác minh.'}
    return $target
}
function Get-InstalledApp($id){
    if($id -eq 'RARLab.WinRAR'){return Find-WinRAR}
    if($id -eq 'Microsoft.Teams'){
        $app=Get-AppxPackage -Name MSTeams -ErrorAction Stop |Select-Object -First 1
        if($app){return @{Version=$app.Version;Path=$app.InstallLocation}}
        return
    }
    if($id -eq 'lamquangminh.EVKey'){
        $path="$env:LOCALAPPDATA\Programs\EVKey\EVKey64.exe"
        if([IO.File]::Exists($path)){return @{Version=[Diagnostics.FileVersionInfo]::GetVersionInfo($path).FileVersion;Path=$path}}
        return
    }
    $names=@{
        'Google.Chrome'='^Google Chrome$';'VNGCorp.Zalo'='^Zalo( |$)';'CocCoc.CocCoc'='^Cốc Cốc';'DucFabulous.UltraViewer'='^UltraViewer'
        '7zip.7zip'='^7-Zip';'Foxit.FoxitReader'='^Foxit (PDF )?Reader';'VideoLAN.VLC'='^VLC media player'
        'Zoom.Zoom'='^Zoom( Workplace)?( \(|$)';'Google.GoogleDrive'='^Google Drive';'Microsoft.EdgeWebView2Runtime'='WebView2 Runtime'
        'Microsoft.DotNet.DesktopRuntime.8'='Windows Desktop Runtime - 8\..*x64';'Microsoft.DotNet.DesktopRuntime.10'='Windows Desktop Runtime - 10\..*x64'
        'Microsoft.VCRedist.2015+.x86'='Visual C\+\+ .*Redistributable \(x86\) - 14\.';'Microsoft.VCRedist.2015+.x64'='Visual C\+\+ .*Redistributable \(x64\) - 14\.'
        'Mozilla.Firefox'='^Mozilla Firefox';'Notepad++.Notepad++'='^Notepad\+\+';'Telegram.TelegramDesktop'='^Telegram Desktop'
        'geeksoftwareGmbH.PDF24Creator'='^PDF24 (Creator|Tools)';'voidtools.Everything'='^Everything( |$)';'AnyDesk.AnyDesk'='^AnyDesk'
        'OBSProject.OBSStudio'='^OBS Studio';'Brave.Brave'='^Brave( Browser)?$';'CodecGuide.K-LiteCodecPack.Standard'='^K-Lite Codec Pack .*Standard'
        'ShareX.ShareX'='^ShareX';'RevoUninstaller.RevoUninstaller'='^Revo Uninstaller( |$)'
    }
    if(!$names[$id]){throw "Chưa có cách xác nhận $id"}
    $best=$null
    foreach($prefix in 'Software','Software\WOW6432Node','User'){
        $hive=[Microsoft.Win32.Registry]::LocalMachine
        if($prefix -eq 'User'){$prefix='Software';$hive=[Microsoft.Win32.Registry]::CurrentUser}
        $uninstall=$hive.OpenSubKey("$prefix\Microsoft\Windows\CurrentVersion\Uninstall")
        if(!$uninstall){continue}
        try{
            foreach($sub in $uninstall.GetSubKeyNames()){
                $a=$null
                try{
                    $a=$uninstall.OpenSubKey($sub)
                    if(!$a){continue}
                    $display=$a.GetValue('DisplayName')
                    if(!$display -or $display -notmatch $names[$id]){continue}
                    $v=$a.GetValue('DisplayVersion')
                    if($id -like 'Microsoft.DotNet.*' -and $display -match 'Runtime - ([\d.]+)'){$v=$Matches[1]}
                    if(!$best -or (Convert-AppVersion $v) -gt (Convert-AppVersion $best.Version)){$best=@{Version=$v;Path=$a.GetValue('InstallLocation')}}
                }catch [Security.SecurityException]{continue}
                finally{if($a){$a.Dispose()}}
            }
        }finally{$uninstall.Dispose()}
    }
    return $best
}

function Get-AppFile($p,$target,$file){
    if(![IO.File]::Exists($file)){return}
    $hash=Digest $file
    $version=$null;$proof=$null
    if($hash -eq $target.sha){$version=$target.version}
    elseif($hash -eq $p.sha){$version=$p.version}
    elseif($script:feedItems -and $script:feedItems[$p.key].type -eq $p.type -and $script:feedItems[$p.key].sha -eq $hash){$version=$script:feedItems[$p.key].version}
    elseif([IO.File]::Exists("$file.hbs")){
        try{
            if((Get-Item -LiteralPath "$file.hbs").Length -gt 262144){throw 'Invalid size'}
            $proof=[IO.File]::ReadAllText("$file.hbs")
            $record=(Read-AppFeed $proof)[$p.key]
            if($record.type -eq $p.type -and $record.sha -eq $hash){$version=$record.version}else{$proof=$null}
        }catch{$proof=$null}
    }
    if(!$version -and !(TrustedPkg $p $file)){return}
    if($p.key -eq 'RARLab.WinRAR'){
        $version=Get-WinRARVersion $file
        if(!$version){return}
    }
    if($script:feedItems -and $script:feedItems[$p.key].sha -eq $hash){$proof=$script:feedText}
    return @{File=$file;Hash=$hash;Version=$version;Proof=$proof}
}
function Save-AppFile($entry,$dest){
    if(!$tech -or $control.Cancel){return}
    $tmp=$dest+'.'+[guid]::NewGuid().ToString('N')+'.partial'
    try{
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($dest))
        [IO.File]::Copy($entry.File,$tmp)
        if((Digest $tmp) -ne $entry.Hash){throw 'Sai mã kiểm tra bản sao.'}
        if([IO.File]::Exists($dest)){
            $backup="$dest.previous"
            if([IO.File]::Exists($backup)){[IO.File]::Delete($backup)}
            [IO.File]::Move($dest,$backup)
            try{[IO.File]::Move($tmp,$dest)}catch{[IO.File]::Move($backup,$dest);throw}
            [IO.File]::Delete($backup)
        }else{[IO.File]::Move($tmp,$dest)}
        if($entry.Proof){[IO.File]::WriteAllText("$dest.hbs",$entry.Proof)}
        Log "Đã lưu trên USB • $dest"
        return $true
    }catch{Warn "Không cập nhật được USB • $($_.Exception.Message)";return $false}
    finally{if([IO.File]::Exists($tmp)){[IO.File]::Delete($tmp)}}
}
function Get-AppDownload($p,$target){
    $file=Join-Path $work "$($p.key).$(PkgExt $p)"
    Log "Tải $($p.name) $($target.version) • $(([uri]$target.url).Host)"
    Fetch $target.url $file
    $entry=Get-AppFile $p $target $file
    if(!$entry){throw 'Bộ cài không khớp SHA-256 hoặc nhà phát hành.'}
    if($entry.Hash -ne $target.sha){
        if($target.url -ne $p.url -or $entry.Hash -eq $p.sha){throw 'Gói tải không khớp phiên bản yêu cầu.'}
        Log 'Nhà phát hành đã đổi gói tải. Chỉ dùng chữ ký hợp lệ, không suy đoán phiên bản.'
    }
    return $entry
}
function Test-AppResult($id,$entry,$previous){
    $target=Convert-AppVersion $entry.Version
    $attempts=if($id -eq 'RARLab.WinRAR'){40}else{20}
    for($i=0;$i -le $attempts;$i++){
        if($control.Cancel){throw 'Đã dừng kiểm tra.'}
        $app=Get-InstalledApp $id
        $actual=Convert-AppVersion $app.Version
        if($app -and $actual -and (!$target -or $actual -ge $target)){
            if($previous -and !$target){throw 'Không thể xác nhận nâng cấp khi bộ cài thiếu phiên bản.'}
            Log "Đã xác nhận $id $($app.Version) • $($app.Path)"
            return
        }
        if($i -lt $attempts){Start-Sleep -Milliseconds 500}
    }
    if($app){throw "Đã thấy $id $($app.Version) nhưng chưa xác nhận được bản $($entry.Version)."}
    throw "Chưa phát hiện $id sau khi cài $($entry.Version)."
}
function Invoke-CheckedApp($p,$entry){
    if($control.Cancel){throw 'Đã dừng trước khi cài.'}
    $before=Get-InstalledApp $p.key
    $target=Convert-AppVersion $entry.Version
    if($before){
        $installed=Convert-AppVersion $before.Version
        if(!$target -or !$installed){throw "Không so sánh được phiên bản $($p.name). Giữ ứng dụng hiện có."}
        if($installed -gt $target -or ($installed -eq $target -and !$opt.Force)){
            Log "Giữ $($p.name) $($before.Version) đang có trên máy."
            return $false
        }
    }
    $dir=Join-Path $work ([guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($dir)
    $copy=Join-Path $dir "$($p.key).$(PkgExt $p)"
    [IO.File]::Copy($entry.File,$copy)
    if((Digest $copy) -ne $entry.Hash){throw 'Nội dung bộ cài đã thay đổi.'}
    $entry.File=$copy
    Log "Cài $($p.name) $($entry.Version)"
    Invoke-AppInstaller $p $copy
    Test-AppResult $p.key $entry $before
    return $true
}
function InstallApp($id){
    if($control.Cancel){Warn 'Đã dừng trước khi kiểm tra phiên bản.';return}
    $p=$packages[$id]
    if(!$p){throw "Chưa có gói $id"}
    if($id -eq 'Microsoft.OfficeDeploymentTool'){[void](GetPackage $p ($mode -eq 'refresh'));return}
    $target=Get-AppTarget $p
    $ext=PkgExt $p
    $old=$null;$next=$null
    if($tech){
        $baseDir=Join-Path $root "Packages\$id"
        $saved=Join-Path $baseDir "install.$ext"
        $pending=Join-Path $baseDir "candidate.$ext"
        if(![IO.File]::Exists($saved) -and [IO.File]::Exists("$saved.previous")){[IO.File]::Move("$saved.previous",$saved)}
        $old=Get-AppFile $p $target $saved
        $next=Get-AppFile $p $target $pending
    }
    $targetVersion=Convert-AppVersion $target.version
    $stable=Convert-AppVersion $old.Version
    $queued=Convert-AppVersion $next.Version
    if($mode -eq 'install'){
        $original=Get-InstalledApp $id
        if($original){
            $current=Convert-AppVersion $original.Version
            $latest=@($targetVersion,$stable,$queued | Where-Object {$_} | Sort-Object -Descending)[0]
            if(!$current -or !$latest){
                Log "Giữ $($p.name) trên máy vì chưa đủ thông tin so sánh phiên bản."
                return
            }
            if($current -gt $latest -or ($current -eq $latest -and !$opt.Force)){
                Log "Đã có $($p.name) $($original.Version) • $($original.Path). Không cài đè."
                return
            }
        }
    }
    $rolling=$id -eq 'CocCoc.CocCoc' -and !$targetVersion
    if(!$rolling -and $next -and $next.Hash -ne $target.sha -and (!$queued -or $queued -le $targetVersion)){$next=$null}
    if($rolling -and $mode -eq 'refresh'){$next=$null}
    elseif($old -and ($old.Hash -eq $target.sha -or ($stable -and $stable -ge $targetVersion)) -and (!$next -or (!$rolling -and $stable -ge $queued))){
        $next=$old
        Log "Kho USB • $id $($old.Version)"
    }
    if(!$next){
        try{$next=Get-AppDownload $p $target}
        catch{
            if($control.Cancel){throw}
            if(!$old -and ($target.sha -ne $p.sha -or $target.url -ne $p.url)){
                Log "Không tải được bản mới • $($_.Exception.Message). Thử nguồn tích hợp."
                $next=Get-AppDownload $p $p
            }elseif($old){
                if($mode -ne 'install'){throw}
                Log "Không tải được bản mới • $($_.Exception.Message). Dùng gói USB đã xác minh."
                $next=$old
            }else{throw}
        }
    }
    if($old -and $old.Hash -eq $next.Hash){$next=$old}
    $changed=(!$old -or $old.Hash -ne $next.Hash)
    if($mode -ne 'install'){
        if($tech -and $changed -and $next.File -ne $pending){
            $dest=if([IO.File]::Exists($saved)){$pending}else{$saved}
            [void](Save-AppFile $next $dest)
        }
        return
    }
    if($control.Cancel){Warn 'Đã dừng trước khi cài.';return}
    try{
        $verified=Invoke-CheckedApp $p $next
    }catch{
        $reason=$_.Exception.Message
        if(!$old -or !$changed -or $original -or $control.Cancel -or $control.Restart -or $reason -match 'Quá thời gian|1618|1641|3010' -or (Get-InstalledApp $id)){throw}
        Log "Bản mới chưa cài được • $reason Thử lại bằng bộ cài USB đã xác minh."
        [void](Invoke-CheckedApp $p $old)
        Log 'Đã giữ phiên bản USB trước đó.'
        return
    }
    if($verified -and $changed -and $tech){
        if($old -and (!$stable -or !(Convert-AppVersion $next.Version))){
            if($next.File -ne $pending -and $next.Hash -ne $old.Hash){
                [void](Save-AppFile $next $pending)
            }
            Log 'Chưa so sánh được hai bộ cài. Giữ riêng bản USB trước đó.'
        }elseif((Save-AppFile $next $saved) -and [IO.File]::Exists($pending)){
            try{[IO.File]::Delete($pending);[IO.File]::Delete("$pending.hbs")}catch{Log 'Chưa dọn được bản chờ trên USB.'}
        }
    }
}
