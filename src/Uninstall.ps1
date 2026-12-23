function Read-DesktopApp($path,$id,$user){
    if(!(Test-Path -LiteralPath $path)){return}
    $v=Get-ItemProperty -LiteralPath $path
    if(!$v.DisplayName -or $v.SystemComponent -eq 1 -or $v.ParentKeyName -or $v.ReleaseType -match 'Update|Hotfix'){return}
    $msi=$id -match '^\{[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\}$' -and ($v.WindowsInstaller -eq 1 -or $v.UninstallString -match '^msiexec(\.exe)?\s')
    $guided=$v.DisplayName -match '^\s*360\s*Total\s*Security\b'
    $cmd=if($msi){$id}elseif($guided){$v.UninstallString}elseif($v.QuietUninstallString){$v.QuietUninstallString}else{$v.UninstallString}
    $kind=if($msi){'MSI'}else{'EXE'}
    $date=[datetime]::MinValue
    $stamp=if([datetime]::TryParseExact([string]$v.InstallDate,'yyyyMMdd',[cultureinfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$date)){$date.ToString('yyyy-MM-dd')}else{''}
    $kb=0L
    [void][long]::TryParse([string]$v.EstimatedSize,[ref]$kb)
    @{Name=[string]$v.DisplayName;Vendor=[string]$v.Publisher;Version=[string]$v.DisplayVersion;Date=$stamp;KB=$kb;Kind=$kind;Id=$id;Path=$path;User=$user;Cmd=[string]$cmd;Auto=[bool]($msi -or $v.QuietUninstallString);Locked=[bool]($v.NoRemove -eq 1 -or !$cmd)
      Guided=[bool]$guided;Normal=[string]$v.UninstallString;Icon=[string]$v.DisplayIcon;Location=[string]$v.InstallLocation}
}
function Read-Inventory {
    foreach($base in 'HKLM:\Software','HKLM:\Software\WOW6432Node','HKCU:\Software','HKCU:\Software\WOW6432Node'){
        $folder="$base\Microsoft\Windows\CurrentVersion\Uninstall"
        if(!(Test-Path -LiteralPath $folder)){continue}
        foreach($key in Get-ChildItem -LiteralPath $folder){
            try{
                $item=Read-DesktopApp "$folder\$($key.PSChildName)" $key.PSChildName ($base.StartsWith('HKCU'))
                if($item){[void]$req.Inventory.Add($item)}
            }catch{Log "Không đọc được $($key.PSChildName)"}
        }
    }
    try{
        foreach($pkg in Get-AppxPackage -PackageTypeFilter Main -ErrorAction Stop){
            if($pkg.IsFramework -or $pkg.IsResourcePackage){continue}
            $item=@{Name=[string]$pkg.Name;Vendor=[string]$pkg.PublisherId;Version=[string]$pkg.Version;Kind='Store';Id=[string]$pkg.PackageFullName;Date='';KB=0L;User=$true;Auto=$true;Locked=[bool]$pkg.NonRemovable}
            [void]$req.Inventory.Add($item)
        }
    }catch{Log "Không đọc được ứng dụng Store • $($_.Exception.Message)"}
}
function Get-RemovalCommand($item,[bool]$interactive=$false){
    if($item.Locked){throw 'Windows không cung cấp tùy chọn gỡ.'}
    if($item.Kind -eq 'MSI' -and $interactive){return @('msiexec.exe',"/x $($item.Id) /norestart")}
    if($item.Kind -eq 'MSI'){return @('msiexec.exe',"/x $($item.Id) /qn /norestart")}
    if($item.User -and $req.Admin){throw 'Hãy mở lại WinKit bằng quyền người dùng thường để gỡ EXE cá nhân.'}
    $cmd=if($interactive -and $item.Normal){$item.Normal}else{$item.Cmd}
    if($cmd -match '^"([a-z]:\\[^"]+\.exe)"(?:\s+(.*))?$' -or $cmd -match '^([a-z]:\\[^"]+?\.exe)(?:\s+(.*))?$'){
        $exe=$Matches[1];$argsText=[string]$Matches[2]
        if([IO.Path]::GetFileNameWithoutExtension($exe) -notmatch '^(cmd|powershell|pwsh|rundll32|mshta|regsvr32|wscript|cscript|msiexec|explorer)$'){
            return @($exe,$argsText)
        }
    }
    throw 'Dạng lệnh không hỗ trợ. Mở Ứng dụng đã cài đặt của Windows để gỡ.'
}
function Get-RemovalFiles($item,$program){
    $icon=[Environment]::ExpandEnvironmentVariables(([string]$item.Icon -replace ',\s*-?\d+\s*$','').Trim().Trim('"'))
    $folder=[Environment]::ExpandEnvironmentVariables(([string]$item.Location).Trim().Trim('"')).TrimEnd('\')
    if($icon -match '^[a-z]:\\.+\.exe$' -and $icon -ne $program -and [IO.File]::Exists($icon) -and
        [IO.Path]::GetFileName($icon) -notmatch '^(unins|setup\.|update\.|msiexec\.)' -and !$icon.StartsWith("$env:windir\",[StringComparison]::OrdinalIgnoreCase)){
        $icon
    }
    if(!$folder -and $program -match '^[a-z]:\\.+\\unins[^\\]*\.exe$'){$folder=[IO.Path]::GetDirectoryName($program)}
    if($folder -notmatch '^[a-z]:\\.+\\.+$' -or ![IO.Directory]::Exists($folder)){return}
    $title=$item.Name -replace '[^\p{L}\d]',''
    foreach($exe in Get-ChildItem -LiteralPath $folder -File -Filter '*.exe' -ErrorAction Stop){
        if($exe.FullName -eq $program -or $exe.BaseName -match '^(unins|setup$|update$|crash|helper)'){continue}
        $stem=$exe.BaseName -replace '[^\p{L}\d]',''
        $product=([string]$exe.VersionInfo.ProductName) -replace '[^\p{L}\d]',''
        foreach($term in $stem,$product){
            if($term.Length -ge 3 -and ($title.IndexOf($term,[StringComparison]::OrdinalIgnoreCase) -ge 0 -or $term -eq $title)){
                $exe.FullName
                break
            }
        }
    }
}
function Get-RemovalIdentity($name){
    return ([string]$name -replace '\s+(?:v(?:ersion)?\s*)?\d+(?:\.\d+)+(?:\s+\((?:x64|x86|64-bit|32-bit)\))?$','').Trim()
}
function Find-OtherCopy($item){
    $title=Get-RemovalIdentity $item.Name
    foreach($base in 'HKLM:\Software','HKLM:\Software\WOW6432Node','HKCU:\Software','HKCU:\Software\WOW6432Node'){
        $folder="$base\Microsoft\Windows\CurrentVersion\Uninstall"
        if(!(Test-Path -LiteralPath $folder)){continue}
        foreach($key in Get-ChildItem -LiteralPath $folder -ErrorAction Stop){
            $name=$key.GetValue('DisplayName')
            if(!$name -or $key.GetValue('SystemComponent') -eq 1 -or $key.GetValue('ParentKeyName')){continue}
            if((Get-RemovalIdentity $name) -eq $title){
                return "$name • $folder\$($key.PSChildName)"
            }
        }
    }
}
function Wait-Removal($item,$files){
    $clear=$false;$confirmed=$false
    for($i=0;$i -le 40;$i++){
        if($control.Cancel){Warn 'Đã dừng kiểm tra kết quả gỡ.';return $false}
        $stillRegistered=Test-Path -LiteralPath $item.Path -ErrorAction Stop
        $left=@($files | Where-Object {[IO.File]::Exists($_)})
        if(!$stillRegistered -and !$left.Count){
            if($clear){$confirmed=$true;break}
            $clear=$true
        }else{$clear=$false}
        if(!$i){Log "Đang kiểm tra danh sách ứng dụng và tệp chương trình • $($item.Name)"}
        if($i -lt 40){Start-Sleep -Milliseconds 500}
    }
    if(!$confirmed -and !$stillRegistered -and !$left.Count){
        Warn 'Trình gỡ vừa thay đổi trạng thái. Quét lại ứng dụng để xác nhận.'
        return $false
    }
    if($stillRegistered -or $left.Count){
        if($stillRegistered){Warn "Vẫn còn $($item.Name) trong danh sách ứng dụng. Đóng ứng dụng và thử Gỡ có hộp thoại."}
        if($left.Count){Warn "Vẫn còn tệp chương trình • $($left -join ' • ')"}
        if($control.Restart){Log 'Khởi động lại rồi quét lại để xác nhận.'}
        return $false
    }
    foreach($path in $files){
        foreach($process in [Diagnostics.Process]::GetProcessesByName([IO.Path]::GetFileNameWithoutExtension($path))){
            try{
                if($process.MainModule.FileName -eq $path){Warn "Ứng dụng vẫn chạy • $path";return $false}
            }catch [ComponentModel.Win32Exception]{}finally{$process.Dispose()}
        }
    }
    $copy=Find-OtherCopy $item
    if($copy){Warn "Còn bản cài khác • $copy. Quét lại và chọn đúng bản cần gỡ.";return $false}
    if(!$files.Count -and $item.Kind -eq 'EXE'){
        Warn 'Đã mất mục gỡ nhưng không xác định được tệp chính để kiểm chứng. Cần kiểm tra lại ứng dụng.'
        return $false
    }
    return $true
}
function Remove-SelectedApp($item){
    if(!$item -or $item.Locked){throw 'Không thể gỡ ứng dụng này.'}
    if($item.Kind -eq 'Store'){
        $pkg=Get-AppxPackage -Name $item.Name -ErrorAction Stop |Where-Object PackageFullName -eq $item.Id
        if(!$pkg -or $pkg.NonRemovable -or $pkg.IsFramework){throw 'Gói đã thay đổi hoặc không thể gỡ.'}
        Remove-AppxPackage -Package $item.Id -ErrorAction Stop
        if(Get-AppxPackage -Name $item.Name -ErrorAction Stop){throw 'Vẫn còn gói trong tài khoản này.'}
        Log "Đã xác nhận gỡ gói Store của tài khoản hiện tại • $($item.Name)"
        return
    }
    $current=Read-DesktopApp $item.Path $item.Id $item.User
    if(!$current -or $item.Name -cne $current.Name -or $item.Version -cne $current.Version -or $item.Cmd -cne $current.Cmd -or $item.Kind -ne $current.Kind){throw 'Danh sách đã thay đổi. Vui lòng quét lại.'}
    if($req.InteractiveRemoval -and $item.Normal -cne $current.Normal){throw 'Lệnh gỡ đã thay đổi. Quét lại danh sách.'}
    if($current.Guided){
        if($current.Kind -eq 'EXE' -and (!$current.Normal -or $current.Normal -match '(?i)\s[/-](S|silent|verysilent|quiet|qn)\b')){
            throw 'Không có lệnh gỡ có giao diện. Mở Programs and Features và chọn 360 Total Security.'
        }
        Log '360 Total Security • Hoàn tất hộp thoại của hãng bằng Continue → Yes. Sau đó khởi động lại và quét lại ứng dụng.'
    }
    $command=Get-RemovalCommand $current ($current.Guided -or [bool]$req.InteractiveRemoval)
    $files=@(Get-RemovalFiles $current $command[0] | Select-Object -Unique)
    Log "Chạy trình gỡ • $($command[0])"
    Exec $command[0] $command[1]
    if(!(Wait-Removal $current $files)){return}
    if($current.Guided){
        RestartNeeded
        Warn 'Trình gỡ 360 đã kết thúc. Khởi động lại rồi chọn Quét lại ứng dụng để xác nhận kết quả.'
        return
    }
    Log "Đã xác nhận gỡ • $($current.Name)"
    [void]$req.Removed.Add($current)
}
function Get-OfficeProgramFiles {
    foreach($folder in $env:ProgramFiles,[Environment]::GetFolderPath('ProgramFilesX86')){
        if(!$folder){continue}
        foreach($app in 'WINWORD','EXCEL','POWERPNT','OUTLOOK','MSACCESS','VISIO','WINPROJ'){
            $path="$folder\Microsoft Office\root\Office16\$app.EXE"
            if([IO.File]::Exists($path)){$path}
        }
    }
}
function Remove-OfficeSuite {
    $odt=GetPackage $packages['Microsoft.OfficeDeploymentTool'] $false
    $bin=Join-Path $work 'ODT-Remove'
    [void][IO.Directory]::CreateDirectory($bin)
    Exec $odt ('/quiet /extract:'+(QuotePath $bin))
    $setup=Join-Path $bin 'setup.exe'
    TrustedSetup $setup '^Microsoft Corporation$'
    $file=Join-Path $work 'RemoveOffice.xml'
    [IO.File]::WriteAllText($file,'<Configuration><Remove All="TRUE"/><Display Level="Full" AcceptEULA="TRUE"/></Configuration>')
    Exec $setup ('/configure '+(QuotePath $file))
    $ids=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Office\ClickToRun\Configuration' -ErrorAction Ignore).ProductReleaseIds
    $left=@(Get-OfficeProgramFiles)
    if($ids -or $left.Count){Warn "Vẫn phát hiện Office • $ids $($left -join ' • ')"}
    else{Log 'Đã kiểm tra cấu hình và tệp ứng dụng Office Click-to-Run.'}
}
function New-RemovalCheckpoint {
    $tag='WinKit HB '+[guid]::NewGuid().ToString('N')
    Checkpoint-Computer -Description $tag -RestorePointType APPLICATION_UNINSTALL -ErrorAction Stop
    if(!(Get-ComputerRestorePoint |Where-Object Description -eq $tag)){throw 'Windows chưa tạo được điểm khôi phục mới. Đã dừng gỡ.'}
    Log "Đã tạo điểm khôi phục • $tag"
}
