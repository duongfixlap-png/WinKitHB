$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\Startup.ps1")))
$opt=@{AutoKey=$true}
$control=@{Cancel=$false}
function Log($s){}
function Warn($s){throw $s}
function Shortcut {throw 'Unexpected shortcut'}
foreach($command in '"C:\Program Files\Zalo\Zalo.exe" --quiet','OneDrive.exe /background','C:\Program Files\Google\Drive File Stream\1\GoogleDriveFS.exe','"C:\App\Teams\Update.exe" --processStart "Teams.exe"','"C:\CocCoc\Browser\Application\browser.exe" --silent','"C:\Zoom.exe"'){
    if((Get-StartupKind $command) -ne 'app'){throw $command}
}
foreach($command in 'SecurityHealthSystray.exe','C:\Drivers\Realtek.exe','C:\Custom\Unknown.exe','"C:\System\cmd.exe" /c Zalo.exe','C:\Other\Update.exe','C:\Zoom.exe.bak'){
    if((Get-StartupKind $command) -ne 'other'){throw $command}
}
if((Get-StartupKind '"C:\Test\EVKey64.exe"') -ne 'key'){throw 'EVKey'}
$root='Software\HBStartupFixture'+[guid]::NewGuid().ToString('N')
$testHive=[Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($root)
try{
    function Get-StartupItems {
        foreach($name in 'EVKey','Zalo','Other','Zoom','OneDrive','Teams'){
            $kind=if($name -eq 'EVKey'){'key'}elseif($name -eq 'Other'){'other'}else{'app'}
            @{Hive=$testHive;Path='Test';Name=$name;Bucket='Run';Label=$name;Kind=$kind;Machine=$false;Store=($name -eq 'Teams')}
        }
    }
    $testKey=$testHive.CreateSubKey('Test')
    $off=[byte[]](3,0,0,0,1,2,3,4,5,6,7,8)
    $on=[byte[]](2,0,0,0,0,0,0,0,0,0,0,0)
    $testKey.SetValue('EVKey',$off)
    $testKey.SetValue('Zoom',$off)
    $testKey.SetValue('OneDrive',$on)
    $testKey.SetValue('Teams',2)
    Invoke-StartupReview 'report'
    if($testKey.GetValue('Zalo') -or $testKey.GetValue('EVKey')[0] -ne 3){throw 'Report modified state'}
    Invoke-StartupReview 'trim'
    Invoke-StartupReview 'trim'
    if($testKey.GetValue('EVKey')[0] -ne 2 -or $testKey.GetValue('Zalo')[0] -ne 3 -or $testKey.GetValue('OneDrive')[0] -ne 3 -or $testKey.GetValue('Other') -or $testKey.GetValue('Teams') -ne 1){throw 'Bad result'}
    Invoke-StartupReview 'undo'
    if($testKey.GetValue('Zalo') -or $testKey.GetValue('OneDrive')[0] -ne 2 -or $testKey.GetValue('Zoom')[0] -ne 3 -or $testKey.GetValue('Teams') -ne 2){throw 'Restore mismatch'}
    Invoke-StartupReview 'trim'
    $testKey.SetValue('Zalo',$off)
    Invoke-StartupReview 'undo'
    if($testKey.GetValue('Zalo')[0] -ne 3){throw 'Overrode a later change'}
    'Startup fixtures OK'
}finally{
    if($testKey){$testKey.Dispose()}
    $testHive.Dispose()
    if($root -match '^Software\\HBStartupFixture[a-f0-9]{32}$'){[Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($root)}
}
