param([switch]$Online)
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
foreach($file in 'Packages','Device'){. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\$file.ps1")))}
$work=Join-Path ([IO.Path]::GetTempPath()) ('HBCanon-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$control=@{Cancel=$false}
$opt=@{Inf=''}
function Log($s){$script:report+="$s`n"}
function Warn($s){$script:warned=$true;Log $s}
function Spool {}
function Start-Sleep { [Threading.Thread]::Sleep(25) }
function Get-Service { @{StartType=$script:service} }
function InstallDrivers {$script:wu++;throw 'WU unavailable'}
function Get-CimInstance {if($connected){@{DeviceID='USBPRINT\CanonLBP2900287A\Fixture';Name='Canon LBP2900';ConfigManagerErrorCode=0;Present=$true}}}
function Get-Printer {if($script:queue){@{Name='Canon LBP2900';DriverName='Canon LBP2900';PortName='USB004';PrinterStatus='Normal'}}}
function Get-ItemProperty {@{PortName=$script:port}}
function Get-PrinterPort {@{Name='USB004'}}
function Get-PrinterDriver {}
function Add-PrinterDriver($Name){if($Name -ne 'Canon LBP2900'){throw 'Driver mismatch'}}
function Add-Printer($Name,$DriverName,$PortName){
    if($PortName -ne 'USB004' -or $Name -ne 'Canon LBP2900' -or $DriverName -ne $Name){throw 'Wrong printer'}
    $script:queue=$true
}
function Exec($file,$arguments){
    if($file -ne 'pnputil.exe' -or $arguments -notmatch '^/add-driver ".+\.inf" /install$'){throw 'Bad install'}
    $script:staged++
}
try{
    if($Online){
        [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
        $src=Get-Capt2900
        if(!(Test-Path (Join-Path (Split-Path $src) 'CNAB4M.DL_'))){throw 'Missing driver files'}
        "CAPT validated online, files: $((Get-ChildItem (Split-Path $src)).Count)"
    }
    function Fetch($url,$dst){[IO.File]::WriteAllText($dst,'invalid')}
    $failed=$false
    try{Get-Capt2900}catch{$failed=$_.Exception.Message -like '*xác minh*'}
    if(!$failed){throw 'Untrusted download accepted'}
    $sample=Join-Path $work 'test.inf'
    [IO.File]::WriteAllText($sample,'Canon LBP2900')
    function Get-Capt2900 {$script:downloads++;return $sample}
    $report='';$wu=0;$downloads=0;$staged=0;$connected=$false;$service='Disabled';$queue=$false
    Canon '2900'
    if(!$warned -or $queue -or $wu -or $staged -ne 1 -or $downloads -ne 1){throw "Disabled WU failed $report"}
    $connected=$true;$port='USB004';$warned=$false;$service='Manual'
    Canon '2900' $true
    if($warned -or !$queue -or $wu -ne 1 -or $downloads -ne 2){throw "Fallback failed $report"}
    Canon '2900'
    if($staged -ne 2){throw 'Reinstalled healthy printer'}
    $queue=$false;$port='';$opt.Inf=$sample
    Canon '2900'
    if($queue -or !$warned -or $wu -ne 1 -or $downloads -ne 2 -or $staged -ne 3){throw 'Local INF or unknown port failed'}
    $control.Cancel=$true
    Canon '2900'
    if($staged -ne 3){throw 'Cancelled install'}
    'Canon fixtures OK'
}finally{
    if((Split-Path $work -Leaf) -match '^HBCanon-[a-f0-9]{32}$' -and (Split-Path $work) -eq [IO.Path]::GetTempPath().TrimEnd('\')){[IO.Directory]::Delete($work,$true)}
}
