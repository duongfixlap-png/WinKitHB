function Read-DesktopApp($path,$id,$user){
    if(!(Test-Path -LiteralPath $path)){return}
    $v=Get-ItemProperty -LiteralPath $path
    if(!$v.DisplayName -or $v.SystemComponent -eq 1 -or $v.ParentKeyName -or $v.ReleaseType -match 'Update|Hotfix'){return}
    $msi=$id -match '^\{[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\}$' -and ($v.WindowsInstaller -eq 1 -or $v.UninstallString -match '^msiexec(\.exe)?\s')
    $cmd=if($msi){$id}elseif($v.QuietUninstallString){$v.QuietUninstallString}else{$v.UninstallString}
    $kind=if($msi){'MSI'}else{'EXE'}
    $date=[datetime]::MinValue
    $stamp=if([datetime]::TryParseExact([string]$v.InstallDate,'yyyyMMdd',[cultureinfo]::InvariantCulture,[Globalization.DateTimeStyles]::None,[ref]$date)){$date.ToString('yyyy-MM-dd')}else{''}
    $kb=0L
    [void][long]::TryParse([string]$v.EstimatedSize,[ref]$kb)
    @{Name=[string]$v.DisplayName;Vendor=[string]$v.Publisher;Version=[string]$v.DisplayVersion;Date=$stamp;KB=$kb;Kind=$kind;Id=$id;Path=$path;User=$user;Cmd=[string]$cmd;Auto=[bool]($msi -or $v.QuietUninstallString);Locked=[bool]($v.NoRemove -eq 1 -or !$cmd)}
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
function Get-RemovalCommand($item){
    if($item.Locked){throw 'Windows không cung cấp tùy chọn gỡ.'}
    if($item.Kind -eq 'MSI'){return @('msiexec.exe',"/x $($item.Id) /qn /norestart")}
    if($item.User -and $req.Admin){throw 'Hãy mở lại WinKit bằng quyền người dùng thường để gỡ EXE cá nhân.'}
    if($item.Cmd -match '^"([a-z]:\\[^"]+\.exe)"(?:\s+(.*))?$' -or $item.Cmd -match '^([a-z]:\\[^"]+?\.exe)(?:\s+(.*))?$'){
        $exe=$Matches[1];$argsText=[string]$Matches[2]
        if([IO.Path]::GetFileNameWithoutExtension($exe) -notmatch '^(cmd|powershell|pwsh|rundll32|mshta|regsvr32|wscript|cscript|msiexec|explorer)$'){
            return @($exe,$argsText)
        }
    }
    throw 'Dạng lệnh không hỗ trợ. Mở Ứng dụng đã cài đặt của Windows để gỡ.'
}
function Remove-SelectedApp($item){
    if(!$item -or $item.Locked){throw 'Không thể gỡ ứng dụng này.'}
    if($item.Kind -eq 'Store'){
        $pkg=Get-AppxPackage -Name $item.Name |Where-Object PackageFullName -eq $item.Id
        if(!$pkg -or $pkg.NonRemovable -or $pkg.IsFramework){throw 'Gói đã thay đổi hoặc không thể gỡ.'}
        Remove-AppxPackage -Package $item.Id -ErrorAction Stop
        if(Get-AppxPackage -Name $item.Name){throw 'Vẫn còn gói trong tài khoản này.'}
        return
    }
    $current=Read-DesktopApp $item.Path $item.Id $item.User
    if(!$current -or $item.Name -cne $current.Name -or $item.Version -cne $current.Version -or $item.Cmd -cne $current.Cmd -or $item.Kind -ne $current.Kind){throw 'Danh sách đã thay đổi. Vui lòng quét lại.'}
    $command=Get-RemovalCommand $current
    Exec $command[0] $command[1]
    if(Test-Path -LiteralPath $item.Path){Warn 'Ứng dụng vẫn còn trong danh sách. Kiểm tra trình gỡ hoặc khởi động lại.';return}
    [void]$req.Removed.Add($current)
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
    if($ids){Warn "Vẫn phát hiện Office • $ids"}
}
function New-RemovalCheckpoint {
    $tag='WinKit HB '+[guid]::NewGuid().ToString('N')
    Checkpoint-Computer -Description $tag -RestorePointType APPLICATION_UNINSTALL -ErrorAction Stop
    if(!(Get-ComputerRestorePoint |Where-Object Description -eq $tag)){throw 'Windows chưa tạo được điểm khôi phục mới. Đã dừng gỡ.'}
    Log "Đã tạo điểm khôi phục • $tag"
}
