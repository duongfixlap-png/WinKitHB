$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. "$base\src\SetupGuard.ps1"
function Reject-HBTest([scriptblock]$run){
    $failed=$false
    try{& $run|Out-Null}catch{$failed=$true}
    if(!$failed){throw "Expected rejection of $run"}
}
foreach($mode in 'Clean','Upgrade'){
    foreach($build in 19045,22631){
        foreach($scan in $true,$false){
            $options=Get-HBSetupOptions $mode 6 $build $scan
            if(!$options.StartsWith("/Auto $mode /Quiet /DynamicUpdate Disable /ImageIndex 6") -or
                $options.Contains('/EULA accept') -ne ($build -ge 22000) -or $options.Contains('/Compat ScanOnly') -ne $scan -or
                $options.Contains('/NoReboot') -eq $scan -or $options -match 'IgnoreWarning|Unattend|DataOnly'){throw "Bad options $options"}
        }
    }
}
Reject-HBTest {Get-HBSetupOptions 'DataOnly' 1 22631 $true}
Reject-HBTest {Get-HBSetupOptions 'Upgrade' 0 22631 $true}
foreach($code in 'C1900204','C1900208','C1900200','C190020E','DEADBEEF'){
    Reject-HBTest {Assert-HBSetupExit $code $true}
    Reject-HBTest {Assert-HBSetupExit $code $false}
}
Reject-HBTest {Assert-HBSetupExit '00000000' $true}
Reject-HBTest {Assert-HBSetupExit 'C1900210' $false}
Assert-HBSetupExit 'C1900210' $true
Assert-HBSetupExit '00000000' $false
Reject-HBTest {Assert-HBRecovery @{Drive='T:'}}
Reject-HBTest {Assert-HBRecovery @{Drive='T:';Receipt='[]'}}
# Stub the OS boundary. The only real file opened is the synthetic ISO placeholder.
$mediaScript=[scriptblock]::Create((Get-Content -Raw "$base\src\Media.ps1").Replace('#setupguard',(Get-Content -Raw "$base\src\SetupGuard.ps1")))
$script:events=[Collections.Generic.List[string]]::new()
$script:mockExit=0
function Get-DiskImage { [pscustomobject]@{Attached=$true} }
function Get-Volume {[pscustomobject]@{DriveLetter=$env:SystemDrive[0];UniqueId='fixture';HealthStatus='Healthy';FileSystem='NTFS';SizeRemaining=100GB;Size=200GB}}
function Get-AuthenticodeSignature {[pscustomobject]@{Status='Valid';SignerCertificate=@{Subject='O=Microsoft Corporation,'}}}
function Test-Path {param($LiteralPath) $LiteralPath -like '*install.wim'}
function Get-WindowsImage {[pscustomobject]@{ImageIndex=6;Architecture=9;ImageName=$script:edition;InstallationType='Client';Build=$script:mediaBuild;EditionId='Professional';Languages=@('en-US');DefaultLanguageIndex=0}}
function Get-ItemProperty { [pscustomobject]@{InstallLanguage='0409';EditionID='Professional';CurrentBuildNumber=$script:currentBuild} }
function Get-Item { [pscustomobject]@{VersionInfo=@{OriginalFilename='setup.exe'};Length=9} }
function Get-FileHash {param($InputStream,$LiteralPath) [pscustomobject]@{Hash=if($LiteralPath){$script:backupHash}else{'A'*64}}}
function Get-Partition {param($DriveLetter) $boot=$DriveLetter -eq $env:SystemDrive[0];[pscustomobject]@{DiskNumber=if($boot){1}else{2};IsBoot=$boot;Size=200000000;Offset=1048576;Guid=if($boot){'os'}else{'backup'}}}
function Get-Disk {param($Number) [pscustomobject]@{BusType='SATA';PartitionStyle=$script:style;SerialNumber='demo';Signature=1234;UniqueId=if($Number -eq 1){'target'}else{'ext'};HealthStatus='Healthy'}}
function Get-Process {}
function Get-CimInstance {[pscustomobject]@{DriveLetter=$env:SystemDrive;ConversionStatus=0;BatteryStatus=2}}
function Start-Process {param($FilePath,$ArgumentList,$WorkingDirectory,[switch]$PassThru,[switch]$Wait) $script:events.Add($ArgumentList);[pscustomobject]@{ExitCode=$script:mockExit}}
# No references to original execution cmdlets allowed.
if((Get-Command Start-Process).CommandType -ne 'Function'){throw 'Missing mock'}
$script:backupHash='B'*64
$guard=@{Mode='Clean';License=$true;Hash='A'*64;Drive='T:';External='ext';Target='target';Volume='backup';Part='os';Receipt=(@(@{path='T:\WindowsImageBackup\test.vhdx';sha='B'*64;size=9})|ConvertTo-Json -Compress);Approved=$true;Scanned='C1900210';Recheck=[Action]{$script:events.Add('compare')}}
$iso=Join-Path $base ('obj\mock-'+[guid]::NewGuid().ToString('N')+'.iso')
[IO.File]::WriteAllText($iso,'not executable')
try{
    $script:currentBuild=22631
    $script:mediaBuild=22631
    $script:edition='Windows 11 Pro'
    $script:style='MBR'
    $guard.Volume='MBR|1234|demo|1048576|200000000'
    $null=Get-HBSystemPair $guard
    $guard.Volume='MBR|1234|demo|1048576|200000099'
    Reject-HBTest {Get-HBSystemPair $guard}
    $guard.Volume='backup'
    $script:style='GPT'
    $script:mockExit=[int]0xC1900210
    $code=& $mediaScript scan $iso $guard.Hash 6 '' $guard
    if($code -ne 'C1900210' -or $events.Count -ne 1 -or $events[0] -notmatch 'ScanOnly'){throw 'Scan failed'}
    $events.Clear()
    $script:mockExit=0
    Reject-HBTest {& $mediaScript stage $iso 'wrong hash' 6 '' $guard}
    $guard.Approved=$false
    Reject-HBTest {& $mediaScript stage $iso $guard.Hash 6 '' $guard}
    $guard.Approved=$true
    $script:backupHash='C'*64
    Reject-HBTest {& $mediaScript stage $iso $guard.Hash 6 '' $guard}
    $script:backupHash='B'*64
    $guard.Recheck=[Action]{throw 'customer files changed'}
    Reject-HBTest {& $mediaScript stage $iso $guard.Hash 6 '' $guard}
    if($events.Count){throw 'Unexpected launch'}
    $guard.Recheck=[Action]{$script:events.Add('compare')}
    $code=& $mediaScript stage $iso $guard.Hash 6 '' $guard
    if($code -ne '00000000' -or $events.Count -ne 2 -or $events[0] -ne 'compare' -or $events[1] -notmatch '^/Auto Clean .* /NoReboot'){throw 'Stage failed'}
    $events.Clear()
    $guard.Mode='Upgrade'
    $script:mockExit=[int]0xC1900204
    Reject-HBTest {& $mediaScript stage $iso $guard.Hash 6 '' $guard}
    if($events.Count -ne 2 -or $events[1] -notmatch '^/Auto Upgrade '){throw 'Unexpected fallback'}
    $script:currentBuild=19045
    $script:mediaBuild=19041
    $script:edition='Windows 10 Pro'
    $script:mockExit=[int]0xC1900210
    $events.Clear()
    $code=& $mediaScript scan $iso $guard.Hash 6 '' $guard
    if($code -ne 'C1900210' -or $events.Count -ne 1 -or $events[0] -notmatch 'Upgrade .*ScanOnly'){throw 'Windows 10 baseline'}
    $script:currentBuild=22631
    Reject-HBTest {& $mediaScript scan $iso $guard.Hash 6 '' $guard}
    if($events.Count -ne 1){throw 'Allowed Windows 11 downgrade'}
    'Setup mocks OK, ISO and backup changes rejected, no upgrade fallback'
}finally{[IO.File]::Delete($iso)}
