# Windows PowerShell. Only the unique test fixture and its own leaf key may be changed.
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
$asm=[Reflection.Assembly]::LoadFile((Resolve-Path "$base\..\Release\WinKitHB.exe").Path)
$window=$asm.GetType('HB.MainWindow',$true)
$files=$window.GetMethod('FilesFor',[Reflection.BindingFlags]'Static,NonPublic')
$settings=$window.GetMethod('SettingsFor',[Reflection.BindingFlags]'Static,NonPublic')
$vendor='HBFixture'+[guid]::NewGuid().ToString('N')
$root=Join-Path $base 'obj'
$dir=Join-Path $root $vendor
$app=Join-Path $dir 'Sample'
$leaf="Software\$vendor\Sample"
$hive=[Microsoft.Win32.Registry]::CurrentUser
function Invoke-Deletion($item){$item.GetType().GetField('Delete','Instance,NonPublic').GetValue($item).Invoke()}
try{
    [void][IO.Directory]::CreateDirectory($app)
    [IO.File]::WriteAllText("$app\demo.tmp",'fixture')
    [IO.File]::WriteAllText("$app\keep.docx",'fixture')
    $fixture=$hive.CreateSubKey($leaf)
    $fixture.SetValue('test','example')
    $fixture.Close()
    $items=@($files.Invoke($null,@($root.ToString(),$vendor,'Sample')) |ForEach-Object {$_})
    $key=$settings.Invoke($null,@($hive,$vendor,'Sample'))
    if(!$key -or $items.Count -ne 1 -or !(Test-Path "$app\demo.tmp") -or !$hive.OpenSubKey($leaf)){throw 'Preview failed'}
    if($settings.Invoke($null,@($hive,'..','Sample'))){throw 'Unsafe name'}
    Invoke-Deletion $items[0]
    Invoke-Deletion $key
    if((Test-Path "$app\demo.tmp") -or !(Test-Path "$app\keep.docx") -or $hive.OpenSubKey($leaf)){throw 'Cleanup failed'}
    'Remnants fixture OK'
}finally{
    $hive.DeleteSubKey($leaf,$false)
    $hive.DeleteSubKey("Software\$vendor",$false)
    [IO.File]::Delete("$app\demo.tmp")
    [IO.File]::Delete("$app\keep.docx")
    if([IO.Directory]::Exists($app)){[IO.Directory]::Delete($app)}
    if([IO.Directory]::Exists($dir)){[IO.Directory]::Delete($dir)}
}
