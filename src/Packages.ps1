function QuotePath([string]$path) {
    if($path.Contains('"')){throw 'Đường dẫn chứa dấu nháy.'}
    return '"'+$path.TrimEnd('\')+'"'
}
function Exec([string]$file,[string]$arguments,[int[]]$ok=@(0,3010),[int]$minutes=60) {
    if(!$file.Contains('\')){$file=Join-Path $env:SystemRoot "System32\$file"}
    if(!(Test-Path -LiteralPath $file -PathType Leaf)){throw "Không tìm thấy $file"}
    $psi=New-Object Diagnostics.ProcessStartInfo
    $psi.FileName=$file
    $psi.Arguments=$arguments
    $psi.WorkingDirectory=$work
    $psi.UseShellExecute=$false
    $psi.CreateNoWindow=$true
    $proc=[Diagnostics.Process]::Start($psi)
    try{
        if(!$proc.WaitForExit($minutes*60000)){throw "Quá thời gian. Hãy kiểm tra tiến trình $($proc.Id) còn chạy."}
        if($proc.ExitCode -notin $ok){throw "Mã thoát $($proc.ExitCode) • $([IO.Path]::GetFileName($file))"}
        if($proc.ExitCode -eq 3010){RestartNeeded}
    } finally {$proc.Dispose()}
}
function Digest($path){(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash}
function SignedBy($file,$pattern){
    $sig=Get-AuthenticodeSignature -LiteralPath $file
    ($sig.Status -eq 'Valid' -and $sig.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName,$false) -match $pattern)
}
function Fetch($url,$dst){
    if(([uri]$url).Scheme -ne 'https'){throw 'Chỉ tải qua HTTPS.'}
    $wc=New-Object Net.WebClient
    try{
        $wc.Headers['User-Agent']='WinKitHB/1.0 Windows'
        $task=$wc.DownloadFileTaskAsync([uri]$url,$dst)
        $clock=[Diagnostics.Stopwatch]::StartNew()
        while(!$task.IsCompleted){
            if($control.Cancel -or $clock.Elapsed.TotalMinutes -gt 45){$wc.CancelAsync();throw 'Đã dừng tải.'}
            Start-Sleep -Milliseconds 300
        }
        $task.GetAwaiter().GetResult()|Out-Null
    } finally {$wc.Dispose()}
}
function PkgExt($p){
    switch -regex ($p.type){
        '^(wix|msi)$' {'msi';break}
        '^msix$' {'msix';break}
        'zip' {'zip';break}
        'font' {'ttf';break}
        default {'exe'}
    }
}
function TrustedPkg($p,$file){
    if(!(Test-Path -LiteralPath $file -PathType Leaf)){return $false}
    if((Digest $file) -eq $p.sha){return $true}
    # Updated installers may be reused only with the expected publisher. Never trust editable sidecar hashes.
    $publisher=@{
      'Google.Chrome'='^Google LLC$'; 'Google.GoogleDrive'='^Google LLC$';'VNGCorp.Zalo'='^VNG (Corporation|Joint Stock Company)$'
      'Microsoft.EdgeWebView2Runtime'='^Microsoft Corporation$';'Microsoft.OfficeDeploymentTool'='^Microsoft Corporation$'
      'Mozilla.Firefox'='^Mozilla Corporation$';'Zoom.Zoom'='^Zoom (Video )?Communications,? Inc\.?$'
      'Foxit.FoxitReader'='^Foxit Software Inc\.?$';'Brave.Brave'='^Brave Software, Inc\.?$'
      'DucFabulous.UltraViewer'='^(DucFabulous|DUC FABULOUS).*';'CocCoc.CocCoc'='^COC COC COMPANY LIMITED$'
      'RARLab.WinRAR'='^win\.rar GmbH$';'VideoLAN.VLC'='^VideoLAN$'
    }[$p.key]
    if(!$publisher -and $p.key -like 'Microsoft.*'){$publisher='^Microsoft Corporation$'}
    if($publisher){return (SignedBy $file $publisher)}
    return $false
}
function GetPackage($p,[bool]$refresh=$false){
    if(!$p){throw 'Gói chưa có trong danh mục.'}
    $id=$p.key
    $ext=PkgExt $p
    $copy=Join-Path $work "$id.$ext"
    $cache=Join-Path $root "Packages\$id"
    $saved=Join-Path $cache "install.$ext"
    if($tech -and !$refresh -and (Test-Path -LiteralPath $saved -PathType Leaf)){
        [IO.File]::Copy($saved,$copy,$true)
        if(TrustedPkg $p $copy){Log "Kho USB • $id";return $copy}
        Log 'Bộ cài lưu trước đó không hợp lệ, tải lại.'
    }
    $obtained=$false
    $wg=Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
        if($p.type -notin 'font','legacy' -and (Test-Path -LiteralPath $wg) -and $id -notin 'CocCoc.CocCoc','lamquangminh.EVKey','fontfull'){
        try{
            $stage=Join-Path $work ([guid]::NewGuid().ToString('N'))
            [void][IO.Directory]::CreateDirectory($stage)
            Log "WinGet • tải $id"
            Exec $wg ("download --id $id -e --source winget --skip-dependencies --accept-source-agreements --accept-package-agreements --disable-interactivity --download-directory "+(QuotePath $stage)) @(0) 30
            $downloaded=Get-ChildItem -LiteralPath $stage -File | Where-Object Extension -eq ".$ext" | Select-Object -First 1
            if($downloaded){
                [IO.File]::Copy($downloaded.FullName,$copy,$true)
                if(TrustedPkg $p $copy){$obtained=$true}else{Log 'Phiên bản mới chưa khớp danh mục hoặc chữ ký.'}
            }
        } catch {Log "WinGet • $($_.Exception.Message)"}
    }
    if(!$obtained){
        if($refresh -and $id -ne 'CocCoc.CocCoc' -and (Test-Path -LiteralPath $saved) -and (TrustedPkg $p $saved) -and (Digest $saved) -ne $p.sha){throw 'Không xác nhận được bản mới. Giữ nguyên bản cũ.'}
        Log "Tải từ $(([uri]$p.url).Host) • $($p.version)"
        Fetch $p.url $copy
        if(!(TrustedPkg $p $copy)){throw "Sai SHA-256 hoặc chữ ký của $id. Không chạy bộ cài."}
    }
    if($tech){
        try{
            [void][IO.Directory]::CreateDirectory($cache)
            $disk=[IO.DriveInfo]::new([IO.Path]::GetPathRoot($cache))
            if($disk.AvailableFreeSpace -lt (Get-Item -LiteralPath $copy).Length){throw 'Không đủ chỗ trống trên ổ chứa kho.'}
            $tmp=Join-Path $cache ([guid]::NewGuid().ToString('N')+'.partial')
            [IO.File]::Copy($copy,$tmp)
            if((Digest $copy) -ne (Digest $tmp)){throw 'Lỗi sao chép.'}
            if([IO.File]::Exists($saved)){
                $backup=$saved+'.bak-'+[guid]::NewGuid().ToString('N')
                [IO.File]::Move($saved,$backup)
                try{[IO.File]::Move($tmp,$saved)}catch{[IO.File]::Move($backup,$saved);throw}
                [IO.File]::Delete($backup)
            }else{[IO.File]::Move($tmp,$saved)}
            Log "Đã lưu $saved"
        }catch{Warn "Không lưu được trên USB • $($_.Exception.Message)"}
        finally{if($tmp -and (Test-Path -LiteralPath $tmp)){[IO.File]::Delete($tmp)}}
    }
    return $copy
}
function Get-WinRARPaths {
    "$env:ProgramFiles\WinRAR\WinRAR.exe"
    "$([Environment]::GetFolderPath('ProgramFilesX86'))\WinRAR\WinRAR.exe"
    "$env:LOCALAPPDATA\Programs\WinRAR\WinRAR.exe"
    foreach($hive in 'HKLM:\SOFTWARE','HKLM:\SOFTWARE\WOW6432Node','HKCU:\SOFTWARE'){
        $cv="$hive\Microsoft\Windows\CurrentVersion"
        $key=Get-Item -LiteralPath "$cv\App Paths\WinRAR.exe" -ErrorAction Ignore
        if($key){try{([string]$key.GetValue('')).Trim('"')}finally{$key.Dispose()}}
        foreach($name in 'WinRAR archiver','WinRAR'){
            $entry=Get-ItemProperty -LiteralPath "$cv\Uninstall\$name" -ErrorAction Ignore
            if($entry.InstallLocation){([string]$entry.InstallLocation).Trim('"').TrimEnd('\')+'\WinRAR.exe'}
            if($entry.DisplayIcon){([string]$entry.DisplayIcon -replace ',\s*-?\d+$','').Trim('"')}
        }
    }
}
function Get-WinRARVersion($file){
    $info=[Diagnostics.FileVersionInfo]::GetVersionInfo($file)
    if($info.ProductName -eq 'WinRAR' -and $info.FileMajorPart -gt 0){
        return [version]::new($info.FileMajorPart,$info.FileMinorPart,$info.FileBuildPart)
    }
}
function Find-WinRAR {
    $best=$null
    foreach($path in (Get-WinRARPaths | Select-Object -Unique)){
        if($path -notmatch '^[a-z]:\\.*\\WinRAR\.exe$' -or ![IO.File]::Exists($path)){continue}
        try{
            $dir=[IO.Path]::GetDirectoryName($path)
            if(![IO.File]::Exists("$dir\Rar.exe") -and ![IO.File]::Exists("$dir\Uninstall.exe")){continue}
            $v=Get-WinRARVersion $path
            if($v -and (!$best -or $v -gt $best.Version)){$best=[pscustomobject]@{Path=$path;Version=$v}}
        }catch{continue} # Setup may still be replacing the file.
    }
    return $best
}
function Install-WinRAR($pkg){
    if(!$pkg){throw 'Chưa có gói WinRAR.'}
    if(!$opt.Force){
        $existing=Find-WinRAR
        if($existing){Log "Đã có WinRAR $($existing.Version) • $($existing.Path), bỏ qua.";return}
    }
    $file=GetPackage $pkg $false
    $target=Get-WinRARVersion $file
    if(!$target){throw 'Không đọc được phiên bản bộ cài WinRAR. Hãy cập nhật kho phần mềm.'}
    Log "Cài WinRAR $target"
    Exec $file '-s1'
    for($i=0;$i -le 40;$i++){
        if($control.Cancel){Warn 'Đã dừng kiểm tra WinRAR.';return}
        $app=Find-WinRAR
        if($app -and $app.Version -ge $target){Log "Đã xác nhận WinRAR $($app.Version) • $($app.Path)";return}
        if(!$i){Log 'Đang chờ WinRAR.exe và kiểm tra phiên bản…'}
        if($i -lt 40){Start-Sleep -Milliseconds 500}
    }
    if($app){Warn "Chỉ thấy WinRAR $($app.Version) tại $($app.Path). Đóng WinRAR và thử cài lại bản $target."}
    else{Warn "Sau 20 giây chưa tìm thấy WinRAR.exe hợp lệ của bản $target. Kiểm tra thư mục Program Files\WinRAR và thử lại mục lỗi."}
}
function AppPresent($id){
    if($id -eq 'RARLab.WinRAR'){return [bool](Find-WinRAR)}
    $names=@{'Google.Chrome'='^Google Chrome$'; 'VNGCorp.Zalo'='^Zalo( |$)'; 'CocCoc.CocCoc'='^Cốc Cốc'; 'DucFabulous.UltraViewer'='^UltraViewer'; '7zip.7zip'='^7-Zip';'Foxit.FoxitReader'='^Foxit PDF Reader';'VideoLAN.VLC'='^VLC media player';'Zoom.Zoom'='^Zoom( Workplace)?( \(|$)';'Google.GoogleDrive'='^Google Drive';'Microsoft.EdgeWebView2Runtime'='WebView2 Runtime';'Microsoft.DotNet.DesktopRuntime.8'='Windows Desktop Runtime - 8\..*x64';'Microsoft.DotNet.DesktopRuntime.10'='Windows Desktop Runtime - 10\..*x64';'Mozilla.Firefox'='^Mozilla Firefox';'Notepad++.Notepad++'='^Notepad\+\+'}
    if($id -eq 'Microsoft.Teams'){return [bool](Get-AppxPackage -Name MSTeams -ErrorAction Ignore)}
    if($id -eq 'lamquangminh.EVKey'){return (Test-Path -LiteralPath "$env:LOCALAPPDATA\Programs\EVKey\EVKey64.exe")}
    if(!$names[$id]){return $null}
    if(!$script:installed){
        $script:installed=@(Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*','HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue|ForEach-Object {$_.DisplayName})
    }
    return [bool]($script:installed -match $names[$id])
}
function InstallApp($id){
    if($id -eq 'RARLab.WinRAR' -and $mode -eq 'install'){Install-WinRAR $packages[$id];return}
    InstallPackageFile $id
    if($mode -ne 'install'){return}
    $script:installed=$null
    $found=AppPresent $id
    if($null -eq $found){Log 'Đã kiểm tra mã thoát của bộ cài. Chưa có tiêu chí kiểm tra đăng ký ứng dụng này.'}
    elseif(!$found){Warn 'Trình cài đã kết thúc nhưng chưa phát hiện ứng dụng. Kiểm tra lại trên máy.'}
    else{Log 'Đã xác nhận ứng dụng trên máy.'}
}
function InstallPackageFile($id){
    $p=$packages[$id]
    if(!$p){throw "Chưa có gói $id"}
    if($mode -eq 'install' -and !$opt.Force -and (AppPresent $id)){Log 'Đã có trên máy, bỏ qua.';return}
    $f=GetPackage $p ($mode -eq 'refresh')
    if($mode -ne 'install'){return}
    Log "Cài $($p.name)"
    if($p.type -in 'msi','wix'){Exec 'msiexec.exe' ('/i '+(QuotePath $f)+' /qn /norestart');return}
    if($p.type -eq 'msix'){Add-AppxPackage -Path $f;return}
    if($id -eq 'lamquangminh.EVKey'){
        $dir=Join-Path $env:LOCALAPPDATA 'Programs\EVKey'
        $unpack=Join-Path $work 'EVKey'
        Expand-Archive -LiteralPath $f -DestinationPath $unpack -Force
        $exe=Get-ChildItem -LiteralPath $unpack -File -Recurse -Filter EVKey64.exe|Select-Object -First 1
        if(!$exe){throw 'Không tìm thấy EVKey64.exe trong ZIP.'}
        [void][IO.Directory]::CreateDirectory($dir)
        Copy-Item -Path (Join-Path $exe.DirectoryName '*') -Destination $dir -Recurse -Force
        Shortcut 'EVKey' "$dir\EVKey64.exe"
        if($opt.AutoKey -and $tasks -notcontains 'startupTrim'){Shortcut 'EVKey' "$dir\EVKey64.exe" 'Startup'}
        return
    }
    $flags=@{
        'CocCoc.CocCoc'='/silent /install';'Foxit.FoxitReader'='/quiet'
        'Google.GoogleDrive'='--silent --skip_launch_new --gsuite_shortcuts=false'
        'Microsoft.EdgeWebView2Runtime'='/silent /install';'Brave.Brave'=''
        'AnyDesk.AnyDesk'="--install $(QuotePath ("$env:ProgramFiles\AnyDesk")) --silent --create-shortcuts"
    }
    if($flags.ContainsKey($id)){$arg=$flags[$id]}else{
        $arg=switch($p.type){'nullsoft'{'/S'} 'inno'{'/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-'} 'burn'{'/install /quiet /norestart'} default {throw "Không hỗ trợ cách cài $id"}}
    }
    if($p.type -eq 'burn'){Exec $f $arg @(0,3010,1638)}else{Exec $f $arg}
}
function Shortcut($label,$file,$where='Desktop'){
    $folder=[Environment]::GetFolderPath($where)
    [HB.Shortcuts]::Save((Join-Path $folder "$label.lnk"),$file)
}
function TrustedSetup($file,$vendor){
    if(!(SignedBy $file $vendor)){throw "Không xác nhận được chữ ký số của $file"}
}
function Install-OfficeMedia($media){
    $arch=$opt.Arch
    $lang=$opt.Language
    $platform=if($arch -eq '64'){'x64'}else{'x86'}
    $locations=@((Join-Path $media $platform),$media)
    foreach($dir in $locations){
        $data=Join-Path $dir 'Office\Data'
        if([IO.Directory]::Exists($data)){
            $versions=@(Get-ChildItem -LiteralPath $data -Directory |Where-Object {$_.Name -match '^16\.0\.\d{1,6}\.\d{1,6}$'} |Sort-Object {[version]$_.Name} -Descending)
            $compatible=@($versions|Where-Object {[IO.File]::Exists((Join-Path $_.FullName "stream.$platform.x-none.dat"))})
            if(!$compatible.Count){throw "ISO thiếu dữ liệu Office $arch-bit. Kiểm tra lựa chọn 32/64-bit."}
            $selected=$compatible|Where-Object {[IO.File]::Exists((Join-Path $_.FullName "stream.$platform.$lang.dat"))}|Select-Object -First 1
            if(!$selected){throw "ISO thiếu ngôn ngữ $lang cho Office $arch-bit. Chọn đúng ngôn ngữ hoặc dùng ODT trực tuyến."}
            Log "ISO Click-to-Run • $($selected.Name) • $arch-bit • $lang. Chuẩn bị Office Deployment Tool."
            Invoke-OfficeOdt $dir $selected.Name
            return
        }
        $setup=Join-Path $dir 'setup.exe'
        if(![IO.File]::Exists($setup)){continue}
        foreach($sku in 'ProPlus','Standard'){
            if(![IO.File]::Exists((Join-Path $dir "$sku.WW\$($sku)WW.msi"))){continue}
            TrustedSetup $setup '^Microsoft Corporation$'
            $cfg=Join-Path $work 'OfficeMSI.xml'
            $xml='<Configuration Product="'+$sku+'"><Display Level="none" CompletionNotice="no" SuppressModal="yes" AcceptEula="yes"/><Setting Id="SETUP_REBOOT" Value="Never"/></Configuration>'
            [IO.File]::WriteAllText($cfg,$xml)
            Log "ISO MSI • $sku • Cài tự động theo bộ cài trên đĩa."
            Exec $setup ('/config '+(QuotePath $cfg)) @(0,3010) 150
            return
        }
    }
    throw "Không nhận diện được bộ cài tự động Office $arch-bit. Kiểm tra ISO Microsoft hoặc chọn Dùng ODT. Không mở trình cài thủ công."
}
function InstallOffice {
    $year=$opt.Year
    $arch=$opt.Arch
    $lang=$opt.Language
    $edition=$opt.Edition
    if($year -notin '2016','2019','2021','2024' -or $arch -notin '32','64' -or $lang -notin 'en-us','vi-vn' -or $edition -notin 'Volume','Retail'){throw 'Cấu hình Office không hợp lệ.'}
    $src=$opt.Iso
    if($tech -and $src){
        if(![IO.File]::Exists($src) -or [IO.Path]::GetExtension($src) -notin '.iso','.img'){throw 'Không tìm thấy ISO/IMG đã chọn.'}
        $mounted=$false
        try{
            $img=Get-DiskImage -ImagePath $src -StorageType ISO
            if(!$img.Attached){$img=Mount-DiskImage -ImagePath $src -StorageType ISO -PassThru;$mounted=$true}
            for($attempt=0;$attempt -lt 20;$attempt++){
                $vol=$img|Get-Volume -ErrorAction SilentlyContinue|Where-Object DriveLetter|Select-Object -First 1
                if($vol){break}
                Start-Sleep -Milliseconds 500
            }
            if(!$vol){throw 'Không đọc được ổ đĩa ảo.'}
            $base="$($vol.DriveLetter):\"
            if($mode -ne 'install'){throw 'Chỉ dùng ISO khi cài Office.'}
            Install-OfficeMedia $base
        }finally{if($mounted){Dismount-DiskImage -ImagePath $src -StorageType ISO|Out-Null}}
        return
    }
    Invoke-OfficeOdt
}
function Invoke-OfficeOdt([string]$mediaRoot='',[string]$mediaVersion=''){
    $year=$opt.Year
    $arch=$opt.Arch
    $lang=$opt.Language
    $edition=$opt.Edition
    if($year -eq '2016' -and $edition -eq 'Volume'){throw 'Office 2016 Volume cần bộ cài ISO MSI. Chọn Retail nếu đúng giấy phép.'}
    $odt=GetPackage $packages['Microsoft.OfficeDeploymentTool'] ($mode -eq 'refresh')
    $bin=Join-Path $work 'ODT'
    [void][IO.Directory]::CreateDirectory($bin)
    Exec $odt ('/quiet /extract:'+(QuotePath $bin))
    $setup=Join-Path $bin 'setup.exe'
    TrustedSetup $setup '^Microsoft Corporation$'
    $product=if($year -eq '2016'){'ProPlusRetail'}else{"ProPlus$year$edition"}
    $channel=if($edition -eq 'Volume'){"PerpetualVL$year"}else{'Current'}
    $storage=if($tech){$root}else{$work}
    $base=Join-Path $storage "Packages\Office\$product-$arch-$lang"
    $source=$base
    $fresh=$tech -and ($mode -eq 'refresh' -or !(Test-Path -LiteralPath "$base\Office\Data"))
    if($fresh){$source="$base.new-$([guid]::NewGuid().ToString('N'))"}
    $omitted=@('Lync','Groove','Publisher','OneDrive','Teams')
    foreach($app in 'Outlook','Access','OneNote'){if($opt.Extras -notcontains $app){$omitted+=$app}}
    $exclude=($omitted|ForEach-Object {'<ExcludeApp ID="'+$_+'"/>'}) -join ''
    $file=Join-Path $work 'Office.xml'
    function ConfigXml($folder){
        $escaped=[Security.SecurityElement]::Escape($folder)
        $versionAttr=if($mediaVersion){' Version="'+$mediaVersion+'" AllowCdnFallback="False"'}else{''}
        $cfg='<Configuration><Add OfficeClientEdition="'+$arch+'" Channel="'+$channel+'" SourcePath="'+$escaped+'"'+$versionAttr+'><Product ID="'+$product+'"><Language ID="'+$lang+'"/>'+$exclude+'</Product></Add><Display Level="None" AcceptEULA="TRUE"/></Configuration>'
        [IO.File]::WriteAllText($file,$cfg)
    }
    if($mediaRoot){
        ConfigXml $mediaRoot
        Log "Đang cài tự động $product từ ISO. Giữ ổ đĩa ảo đến khi kết thúc."
        Exec $setup ('/configure '+(QuotePath $file)) @(0,3010) 150
        return
    }
    try{
        [void][IO.Directory]::CreateDirectory($source)
        ConfigXml $source
        if($fresh -or !$tech){
            Log "Đang tải Office $product $arch-bit $lang"
            Exec $setup ('/download '+(QuotePath $file)) @(0) 150
            if(!(Test-Path -LiteralPath "$source\Office\Data")){throw 'Thiếu dữ liệu Office sau khi tải.'}
            if($tech){
                $old="$base.previous-$([guid]::NewGuid().ToString('N'))"
                if([IO.Directory]::Exists($base)){[IO.Directory]::Move($base,$old)}
                try{[IO.Directory]::Move($source,$base)}catch{if([IO.Directory]::Exists($old)){[IO.Directory]::Move($old,$base)};throw}
                ConfigXml $base
                if([IO.Directory]::Exists($old)){[IO.Directory]::Delete($old,$true)}
            }
        }
        if($mode -eq 'install'){Log "Cấu hình $product";Exec $setup ('/configure '+(QuotePath $file)) @(0,3010) 150}
    }finally{if($fresh -and [IO.Directory]::Exists($source)){[IO.Directory]::Delete($source,$true)}}
}
