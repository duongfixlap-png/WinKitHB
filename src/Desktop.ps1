function Set-HBPrivacy($task,$build){
    $edition=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
    $isHomeEdition=$edition -match '^Core'
    if((Get-CimInstance Win32_ComputerSystem).PartOfDomain -ne $false){
        Warn 'Không thay đổi chính sách trên máy thuộc miền hoặc chưa xác định được trạng thái miền.'
        return
    }
    if($task -eq 'diagnosticMin'){
        $level=if($edition -match '^(Enterprise|Education|IoTEnterprise)'){0}else{1}
        $path=if($isHomeEdition){'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection'}else{'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection'}
        $prior=(Get-ItemProperty -LiteralPath $path -Name AllowTelemetry -ErrorAction Ignore).AllowTelemetry
        if($null -eq $prior -or [int]$prior -gt $level){SetValue $path 'AllowTelemetry' $level}
        SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' 'TailoredExperiencesWithDiagnosticDataEnabled' 0
        if($level -eq 0){Log 'Đã yêu cầu tắt dữ liệu chẩn đoán trên bản Windows hỗ trợ.'}
        else{Log 'Đã yêu cầu chỉ gửi dữ liệu chẩn đoán bắt buộc và tắt trải nghiệm cá nhân hóa.'}
        if($isHomeEdition){Log 'Windows Home có thể giới hạn chính sách. Kiểm tra lại trong Chẩn đoán và phản hồi.'}
    }elseif($task -eq 'backgroundOff'){
        if(!$isHomeEdition -and $build -ge 15063){
            SetValue 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy' 'LetAppsRunInBackground' 2
            Log 'Đã đặt chính sách chặn ứng dụng Windows chạy nền. Đăng nhập lại để áp dụng.'
        }else{
            SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' 'GlobalUserDisabled' 1
            SetValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BackgroundAppGlobalToggle' 0
            if($build -ge 22000){Warn 'Windows 11 Home có thể cần chỉnh quyền chạy nền của từng ứng dụng trong Cài đặt.'}
            else{Log 'Đã hạn chế ứng dụng nền cho người dùng hiện tại.'}
        }
    }
}
function Set-HBCortana {
    $advanced='HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    SetValue $advanced 'ShowCortanaButton' 0
    $pkg=Get-AppxPackage -Name 'Microsoft.549981C3F5F10' -ErrorAction Stop
    $legacy=Get-AppxPackage -Name 'Microsoft.Windows.Cortana' -ErrorAction Stop
    if(!$pkg -and !$legacy){Log 'Không phát hiện Cortana trong tài khoản hiện tại. Giữ nguyên Windows Search.';return}
    if((Get-CimInstance Win32_ComputerSystem).PartOfDomain -ne $false){Warn 'Chỉ ẩn nút Cortana. Máy thuộc miền hoặc chưa xác định được trạng thái miền.';return}
    $edition=(Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').EditionID
    if($edition -match '^Core'){Warn 'Đã ẩn nút Cortana. Windows Home không hỗ trợ chính sách tắt Cortana.';return}
    $policy='HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Search'
    SetValue $policy 'AllowCortana' 0
    if((Get-ItemPropertyValue -LiteralPath $policy -Name AllowCortana) -ne 0){throw 'Không lưu được chính sách Cortana.'}
    Log 'Đã đặt chính sách tắt Cortana. Vẫn có thể tìm kiếm tệp và ứng dụng sau khi đăng nhập lại.'
}
function Set-HBRestore($action){
    if($mode -ne 'install' -or $action -notin 'restoreOn','restoreOff'){throw 'Chế độ System Restore không hợp lệ.'}
    if((Get-CimInstance Win32_ComputerSystem).PartOfDomain -ne $false){Warn 'Không thay đổi System Restore trên máy thuộc miền hoặc chưa rõ trạng thái miền.';return}
    if($env:SystemDrive -notmatch '^[A-Z]:$'){throw 'Không xác định được ổ Windows.'}
    $drive=$env:SystemDrive+'\'
    if($action -eq 'restoreOn'){
        Enable-ComputerRestore -Drive $drive -ErrorAction Stop
        Log "Windows đã nhận yêu cầu bật System Restore trên $drive"
        return
    }
    if($req.ConfirmRestoreOff -ne $true -or $tasks -contains 'restore' -or $tasks -contains 'restoreOn'){throw 'Thiếu xác nhận hoặc xung đột tác vụ System Restore.'}
    $points=@(Get-ComputerRestorePoint -ErrorAction Stop)
    if($points.Count){Warn "Đã có $($points.Count) điểm khôi phục. Giữ nguyên System Restore để bảo toàn các điểm này.";return}
    Disable-ComputerRestore -Drive $drive -Confirm:$false -ErrorAction Stop
    Log "Windows đã nhận yêu cầu tắt System Restore trên $drive Bật lại trước khi tạo điểm khôi phục."
}
function Find-HBApp($exe,$relative){
    foreach($hive in 'HKCU:\SOFTWARE','HKLM:\SOFTWARE','HKLM:\SOFTWARE\WOW6432Node'){
        $rk=Get-Item -LiteralPath "$hive\Microsoft\Windows\CurrentVersion\App Paths\$exe" -ErrorAction Ignore
        if(!$rk){continue}
        try{$path=([string]$rk.GetValue('')).Trim('"')}finally{$rk.Dispose()}
        if($exe -eq 'browser.exe' -and $path -notmatch '\\CocCoc\\'){continue}
        if([IO.Path]::GetFileName($path) -eq $exe -and [IO.File]::Exists($path)){return $path}
    }
    foreach($baseDir in $env:LOCALAPPDATA,$env:ProgramFiles,[Environment]::GetFolderPath('ProgramFilesX86')){
        if(!$baseDir){continue}
        foreach($sub in $relative){
            $path=Join-Path $baseDir "$sub\$exe"
            if([IO.File]::Exists($path)){return $path}
        }
    }
}
function Add-HBDesktopApps([bool]$officeOnly=$false){
    $office=@('Microsoft Office\root\Office16','Microsoft Office\Office16')
    $links=@(
        @{Name='Word';Exe='WINWORD.EXE';Dirs=$office}
        @{Name='Excel';Exe='EXCEL.EXE';Dirs=$office}
        @{Name='PowerPoint';Exe='POWERPNT.EXE';Dirs=$office}
    )
    if(!$officeOnly){
        $links+=@(
            @{Name='Google Chrome';Exe='chrome.exe';Dirs=@('Google\Chrome\Application')}
            @{Name='Cốc Cốc';Exe='browser.exe';Dirs=@('CocCoc\Browser\Application')}
            @{Name='Zalo';Exe='Zalo.exe';Dirs=@('Programs\Zalo','Zalo')}
            @{Name='EVKey';Exe='EVKey64.exe';Dirs=@('Programs\EVKey','EVKey')}
            @{Name='UltraViewer';Exe='UltraViewer_Desktop.exe';Dirs=@('UltraViewer')}
        )
    }
    $folders=@([Environment]::GetFolderPath('DesktopDirectory'),[Environment]::GetFolderPath('CommonDesktopDirectory'))
    foreach($link in $links){
        if($control.Cancel){break}
        $name=$link.Name
        if($folders|Where-Object {$_ -and [IO.File]::Exists((Join-Path $_ "$name.lnk"))}){Log "Đã có lối tắt • $name";continue}
        $path=Find-HBApp $link.Exe $link.Dirs
        if(!$path){
            if($officeOnly){Warn "Chưa tìm thấy $name"}else{Log "Bỏ qua ứng dụng chưa tìm thấy • $name"}
            continue
        }
        try{Shortcut $name $path 'DesktopDirectory';Log "Đã tạo lối tắt • $name"}catch{Warn "$name • $($_.Exception.Message)"}
    }
}
