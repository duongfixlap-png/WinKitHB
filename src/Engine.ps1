param($req,$control,$events)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$tech=[bool]$req.Tech
$root=$req.Root
$opt=$req.Options
$tasks=$req.Tasks
$mode=$req.Mode
$packages=@{}
foreach($p in (ConvertFrom-Json -InputObject $req.Packages)){$packages[$p.key]=$p}
$tweaks=ConvertFrom-Json -InputObject $req.Tweaks
$work=Join-Path ([IO.Path]::GetTempPath()) ("WinKitHB-"+[guid]::NewGuid().ToString('N'))
function Log([string]$line){if($line.Trim()){$events.Enqueue("log|$line")}}
function Warn([string]$line){$script:warning=$true;Log "Lưu ý • $line"}
function RestartNeeded {$control.Restart=$true;Log 'Windows yêu cầu khởi động lại.'}
#modules
if($mode -eq 'inventory'){Read-Inventory;return}
if(!$tech -and $mode -notin 'install','preview'){throw 'Bản máy khách không có kho.'}
if($mode -notin 'install','preview','cache','refresh'){throw 'Chế độ không hợp lệ.'}
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Drawing
[void][IO.Directory]::CreateDirectory($work)
$setupResults=@{}
try{
    foreach($key in $tasks){
        if($control.Cancel){break}
        if($mode -eq 'install' -and $control.Restart -and ($key -eq 'setupManual' -or $setupResults.ContainsKey('setupManual'))){
            Log 'Chờ khởi động lại trước khi kiểm tra cuối, đổi chế độ Windows Update và bàn giao.'
            break
        }
        $script:warning=$false
        $events.Enqueue("start|$key")
        try{
            if($mode -eq 'preview'){
                if($key -match '^app:(.+)$' -and !$packages[$Matches[1]]){throw 'Thiếu thông tin bộ cài.'}
                if($key -match '^reg:(.+)$' -and !$tweaks.($Matches[1])){throw 'Thiếu dữ liệu tinh chỉnh.'}
                Log "Kiểm tra kế hoạch • $key"
            }elseif($mode -eq 'install' -and $key -eq 'setupManual'){
                Complete-HBSetupUpdate $setupResults
            }elseif($mode -eq 'install' -and $key -eq 'removePoint'){
                New-RemovalCheckpoint
            }elseif($mode -eq 'install' -and $key -eq 'officePurge'){
                Remove-OfficeSuite
            }elseif($mode -eq 'install' -and $key -match '^uninstall:'){
                Remove-SelectedApp $req.Targets[$key]
            }elseif($key -eq 'client'){
                if(!$tech -or $mode -ne 'install' -or !$req.Client.Length){throw 'Thiếu gói bàn giao hoặc sai chế độ.'}
                $dest=Join-Path $env:LOCALAPPDATA 'Programs\MayTinhCuongHB'
                [void][IO.Directory]::CreateDirectory($dest)
                $app=Join-Path $dest 'HoTroHB.exe'
                $newClient=Join-Path $dest ("HB-"+[guid]::NewGuid().ToString('N')+".new")
                try{
                    [IO.File]::WriteAllBytes($newClient,$req.Client)
                    $identity=[Reflection.AssemblyName]::GetAssemblyName($newClient)
                    if($identity.Name -ne 'HoTroHB'){throw 'Sai loại gói máy khách.'}
                    $expected=Digest $newClient
                    if([IO.File]::Exists($app)){
                        $existing=[Reflection.AssemblyName]::GetAssemblyName($app)
                        if($existing.Name -ne 'HoTroHB'){throw "Tệp trùng tên, cần kiểm tra • $app"}
                        if($existing.Version -gt $identity.Version){
                            $expected=Digest $app
                            Log "Giữ bản máy khách mới hơn • $($existing.Version)"
                        }elseif((Digest $app) -eq $expected){
                            Log 'Bản máy khách đã có sẵn. Kiểm tra lại lối tắt.'
                        }else{[IO.File]::Replace($newClient,$app,"$newClient.backup");[IO.File]::Delete("$newClient.backup")}
                    }else{[IO.File]::Move($newClient,$app)}
                }finally{if([IO.File]::Exists($newClient)){[IO.File]::Delete($newClient)}}
                if((Digest $app) -ne $expected){throw 'Không xác minh được file máy khách sau khi chép.'}
                Log "Đã xác minh bản máy khách • $app"
                $desktop=[Environment]::GetFolderPath('DesktopDirectory')
                if(!$desktop){throw 'Không tìm thấy thư mục Desktop của tài khoản hiện tại.'}
                $label='Hỗ trợ - Máy Tính Cường HB'
                Shortcut $label $app 'DesktopDirectory'
                $linkPath=Join-Path $desktop "$label.lnk"
                if(![IO.File]::Exists($linkPath)){throw "Kiểm tra lại lối tắt • $linkPath"}
                Log "Đã xác minh lối tắt • $linkPath"
            }else{
                if($mode -in 'cache','refresh' -and $key -notmatch '^(app:|office$|unicode$|fontfull$|dx$)'){throw 'Không phải bộ cài.'}
                LocalSetup $key |ForEach-Object {if($_){Log "$_"}}
            }
            $setupResults[$key]=!$script:warning
            if($script:warning){$events.Enqueue("warn|$key")}else{$events.Enqueue("done|$key")}
        }catch{$setupResults[$key]=$false;Log "$($_.Exception.Message) • dòng $($_.InvocationInfo.ScriptLineNumber)";$events.Enqueue("fail|$key");if($key -eq 'removePoint'){break}}
    }
}finally{
    try{[IO.Directory]::Delete($work,$true)}catch{Log "Chưa dọn xong tệp tạm • $work"}
}
