# Fixtures only. Inject all Windows mutations into the test runspace as stubs.
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
$code=[IO.File]::ReadAllText("$base\obj\engine.ps1")
$stubs=@'
function Get-ItemProperty($LiteralPath){
    if($LiteralPath -like '*ClickToRun*'){return}
    $req.Fixtures[$LiteralPath]
}
function Test-Path($LiteralPath){$req.Fixtures.ContainsKey($LiteralPath)}
function Start-Sleep {}
function Get-RemovalFiles($item,$program){
    if($item.Kind -eq 'EXE' -and !$req.NoEvidence){return $req.File}
}
function Get-AppxPackage {if($req.Store){@{PackageFullName='Fixture_1';NonRemovable=$false}}}
function Remove-AppxPackage($Package){if($Package -ne 'Fixture_1'){throw 'Wrong package'};$req.Store=$false}
function Exec($file,$arguments){
    [void]$req.Calls.Add("$file $arguments")
    if($file -eq 'msiexec.exe'){$req.Fixtures.Remove('msi')}
    if($file -eq 'C:\Demo Suite\remove.exe' -and !$req.Stuck){$req.Fixtures.Remove('exe')}
    if($arguments -like '/configure*'){$req.Xml=[IO.File]::ReadAllText("$work\RemoveOffice.xml")}
}
function GetPackage {'fixture.exe'}
function Get-OfficeProgramFiles {if($req.OfficeLeft){'C:\Fixture\WINWORD.EXE'}}
function TrustedSetup {}
function Checkpoint-Computer($Description){if(!$req.Block){$req.Point=$Description}}
function Get-ComputerRestorePoint {@{Description=$req.Point}}
'@
$marker="if("+[char]36+"mode -eq 'inventory')"
if(!$code.Contains($marker)){throw 'Missing stub location'}
$engine=[scriptblock]::Create($code.Replace($marker,$stubs+[Environment]::NewLine+$marker))
$guid='{11111111-2222-3333-4444-555555555555}'
$exe='C:\Demo Suite\remove.exe /silent'
$req=@{Tech=$false;Admin=$false;Root=$base;Options=@{};Mode='install';Packages='[]';Tweaks='{}';Removed=[Collections.ArrayList]::new();Calls=[Collections.ArrayList]::new();Block=$true;Store=$true;
    Tasks=@('removePoint','uninstall:0','uninstall:1','uninstall:2','officePurge')
    Fixtures=@{msi=@{DisplayName='Sample';DisplayVersion='1';WindowsInstaller=1};exe=@{DisplayName='Demo';DisplayVersion='1';QuietUninstallString=$exe}}
    Targets=@{
        'uninstall:0'=@{Name='Sample';Version='1';Path='msi';Kind='MSI';Cmd=$guid;Id=$guid;User=$false}
        'uninstall:1'=@{Name='Demo';Version='1';Path='exe';Kind='EXE';Cmd=$exe;Id='Demo';User=$true}
        'uninstall:2'=@{Name='Fixture';Kind='Store';Id='Fixture_1'}
    }}
function Invoke-Fixture($expected){
    $q=[Collections.Concurrent.ConcurrentQueue[string]]::new()
    & $engine $req @{Restart=$false;Cancel=$false} $q
    $result=($q.ToArray() -match '^(done|warn|fail)\|') -join ','
    if($result -ne $expected){throw ($q.ToArray() -join ' ')}
}
Invoke-Fixture 'fail|removePoint'
if($req.Calls.Count){throw 'Restore block failed'}
$req.Block=$false
$batch=$req.Tasks
$req.Tasks=@('uninstall:1')
$req.Admin=$true
Invoke-Fixture 'fail|uninstall:1'
$req.Admin=$false
$req.Fixtures.exe.DisplayVersion='2'
Invoke-Fixture 'fail|uninstall:1'
$req.Fixtures.exe.DisplayVersion='1'
$req.Mode='preview'
Invoke-Fixture 'done|uninstall:1'
if($req.Calls.Count){throw 'Unexpected mutation'}
$req.Mode='install'
$req.File="$base\obj\not-present-fixture.exe"
$req.Tasks=$batch
Invoke-Fixture 'done|removePoint,done|uninstall:0,done|uninstall:1,done|uninstall:2,done|officePurge'
if($req.Store -or $req.Removed.Count -ne 2 -or $req.Calls[0] -ne "msiexec.exe /x $guid /qn /norestart" -or $req.Calls[1] -ne $exe -or ([xml]$req.Xml).Configuration.Remove.All -ne 'TRUE'){throw 'Unexpected action'}
$req.Tasks=@('uninstall:1')
$req.Stuck=$true
$req.Fixtures.exe=@{DisplayName='Demo';DisplayVersion='1';QuietUninstallString=$exe}
Invoke-Fixture 'warn|uninstall:1'
$req.Stuck=$false
$req.File=$PSCommandPath
Invoke-Fixture 'warn|uninstall:1'
$req.NoEvidence=$true
$req.Fixtures.exe=@{DisplayName='Demo';DisplayVersion='1';QuietUninstallString=$exe}
Invoke-Fixture 'warn|uninstall:1'
if($req.Removed.Count -ne 2){throw 'Unverified entry was offered for cleanup'}
$req.InteractiveRemoval=$true
$req.NoEvidence=$false
$req.File="$base\obj\not-present-fixture.exe"
$normal='"C:\Demo Suite\remove.exe" /normal'
$req.Fixtures.exe=@{DisplayName='Demo';DisplayVersion='1';QuietUninstallString=$exe;UninstallString=$normal}
Invoke-Fixture 'fail|uninstall:1'
$req.Targets['uninstall:1'].Normal=$normal
Invoke-Fixture 'done|uninstall:1'
if($req.Calls[-1] -ne 'C:\Demo Suite\remove.exe /normal'){throw 'Interactive command mismatch'}
$req.InteractiveRemoval=$false
$req.Fixtures.exe=@{DisplayName='360 Total Security';DisplayVersion='1';QuietUninstallString=$exe;UninstallString=$normal}
$target=$req.Targets['uninstall:1']
$target.Name='360 Total Security'
$target.Cmd=$normal
$req.Stuck=$true
Invoke-Fixture 'warn|uninstall:1'
if($req.Calls[-1] -ne 'C:\Demo Suite\remove.exe /normal'){throw 'Expected vendor dialog'}
$req.Stuck=$false
$prior=$req.Removed.Count
Invoke-Fixture 'warn|uninstall:1'
if($req.Removed.Count -ne $prior){throw 'Premature confirmation before restart'}
$count=$req.Calls.Count
$req.Fixtures.exe=@{DisplayName='360 Total Security';DisplayVersion='1';QuietUninstallString=$exe}
$target.Cmd=$exe
Invoke-Fixture 'fail|uninstall:1'
if($count -ne $req.Calls.Count){throw 'Silent-only command dispatched'}
$req.Tasks=@('officePurge')
$req.OfficeLeft=$true
Invoke-Fixture 'warn|officePurge'
'Uninstall engine fixtures OK'
