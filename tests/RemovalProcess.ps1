# A disposable EXE models an uninstaller that exits before its helper.
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
$work=Join-Path "$base\obj" ('Removal test '+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
foreach($module in 'Packages','Uninstall'){. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\$module.ps1")))}
$tool=Join-Path $work 'remove.exe'
$app=Join-Path $work 'Demo.exe'
$marker=Join-Path $work 'registration'
$req=@{Admin=$false;Removed=[Collections.ArrayList]::new()}
$control=@{Cancel=$false;Restart=$false}
function Log($s){Write-Verbose $s}
function Warn($s){$script:notice=$s}
function RestartNeeded {throw 'Unexpected restart'}
function Get-ItemProperty($LiteralPath){
    if($LiteralPath -ne $marker){throw 'Unexpected path'}
    @{DisplayName='WinKit disposable example';DisplayVersion='1';DisplayIcon=('"'+$app+'",0');QuietUninstallString=('"'+$tool+'" '+$action)}
}
try{
    Add-Type -OutputAssembly $tool -OutputType ConsoleApplication -TypeDefinition @'
using System;
using System.IO;
using System.Diagnostics;
using System.Threading;
public class RemovalExample {
    public static void Main(string[] args) {
        string dir=AppDomain.CurrentDomain.BaseDirectory;
        if(!new DirectoryInfo(dir).Name.StartsWith("Removal test "))return;
        if(args[0]=="child"){
            Thread.Sleep(1100);
            File.Delete(Path.Combine(dir,"Demo.exe"));
            return;
        }
        File.Delete(Path.Combine(dir,"registration"));
        if(args[0]=="delay")Process.Start(new ProcessStartInfo(Path.Combine(dir,"remove.exe"),"child"){UseShellExecute=false,CreateNoWindow=true});
    }
}
'@
    [IO.File]::Copy($tool,$app)
    [IO.File]::WriteAllText($marker,'fixture')
    $action='delay'
    $entry=Read-DesktopApp $marker 'Example' $true
    Remove-SelectedApp $entry
    if($notice -or [IO.File]::Exists($app) -or $req.Removed.Count -ne 1){throw "Delayed removal failed $notice"}
    [IO.File]::Copy($tool,$app)
    [IO.File]::WriteAllText($marker,'fixture')
    $action='partial'
    function Start-Sleep {}
    $entry=Read-DesktopApp $marker 'Example' $true
    Remove-SelectedApp $entry
    if($notice -notlike '*Demo.exe*' -or ![IO.File]::Exists($app) -or $req.Removed.Count -ne 1){throw 'Orphan executable was reported removed'}
    function Find-OtherCopy($item){return 'Demo in another profile'}
    if((Wait-Removal $entry @("$work\absent.exe")) -or $notice -notlike '*another profile*'){throw 'Duplicate copy missed'}
    'Removal process, delayed child, surviving executable and duplicate checks OK'
}finally{
    if((Split-Path $work) -eq "$base\obj" -and (Split-Path $work -Leaf) -match '^Removal test [a-f0-9]{32}$'){
        foreach($path in $marker,$app,$tool){if([IO.File]::Exists($path)){[IO.File]::Delete($path)}}
        [IO.Directory]::Delete($work)
    }
}
