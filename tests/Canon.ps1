param([switch]$Online)
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
foreach($file in 'Packages','Device','PrinterDrivers'){. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\$file.ps1")))}
$work=Join-Path ([IO.Path]::GetTempPath()) ('HBCanon-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
$control=@{Cancel=$false}
$opt=@{Inf=''}
function Log($s){$script:report+="$s`n"}
function Warn($s){$script:warned=$true;Log $s}
function Spool {$script:spools++}
function Start-Sleep { [Threading.Thread]::Sleep(25) }
function Get-Service { @{StartType=$script:service} }
function InstallDrivers {$script:wu++;throw 'WU unavailable'}
function Get-CimInstance($ClassName){
    if($ClassName -eq 'Win32_PrinterDriver'){
        if($registered){@{Name='Canon LBP2900,3,Windows x64';DriverPath=$sample;ConfigFile=$sample;DataFile=if($missing){"$sample.missing"}else{$sample}}}
    }elseif($connected){@{DeviceID='USBPRINT\CanonLBP2900287A\Fixture';Name='Canon LBP2900';ConfigManagerErrorCode=0;Present=$true}}
}
function Get-Printer {if($script:queue){@{Name='Canon LBP2900';DriverName='Canon LBP2900';PortName='USB004';PrinterStatus='Normal'}}}
function Get-ItemProperty {@{PortName=$script:port}}
function Get-PrinterPort {@{Name='USB004'}}
function Find-PrinterStoreInf($leaf,$sha){return "C:\Fixture\$leaf"}
$expected='Canon LBP2900'
function Get-PrinterDriver {if($registered){@{Name=$expected;PrinterEnvironment='Windows x64'}}}
function Add-PrinterDriver($Name,$InfPath,$PrinterEnvironment){
    if($Name -ne $expected -or $InfPath -notlike 'C:\Fixture\*.INF' -or $PrinterEnvironment -ne 'Windows x64'){throw 'Driver mismatch'}
    $script:registrations++
    if(!$skipRegister){$script:registered=$true}
}
function Add-Printer($Name,$DriverName,$PortName){
    if($PortName -ne 'USB004' -or $Name -ne 'Canon LBP2900' -or $DriverName -ne $Name){throw 'Wrong printer'}
    $script:queue=$true
}
function Exec($file,$arguments){
    if($file -ne 'pnputil.exe' -or $arguments -notmatch '^/add-driver ".+\.inf"( /install)?$'){throw 'Bad install'}
    $script:lastArgs=$arguments
    if(!$skipPublish){$script:published='oem123.inf'}
    $script:staged++
}
try{
    if($Online){
        [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
        $src=Get-Capt2900
        if((Get-CanonDriverName $src '2900') -ne 'Canon LBP2900'){throw 'CAPT driver name'}
        if((Digest $src) -ne 'A24845B70C4F6671EE861413C5086A04399216F8DDA59AFC7FB402507A14DC97' -or (Get-Item $src).Length -ne 2969){throw 'Wrong CAPT identity'}
        if(!(Test-Path (Join-Path (Split-Path $src) 'CNAB4M.DL_'))){throw 'Missing driver files'}
        "CAPT validated online, files: $((Get-ChildItem (Split-Path $src)).Count)"
    }
    function Fetch($url,$dst){[IO.File]::WriteAllText($dst,'invalid')}
    $failed=$false
    try{Get-Capt2900}catch{$failed=$_.Exception.Message -like '*xác minh*'}
    if(!$failed){throw 'Untrusted download accepted'}
    $sample=Join-Path $work 'test.inf'
    [IO.File]::WriteAllLines($sample,@('[Version]','Class=Printer','[Canon.NTamd64]','"Canon LBP2900"=Install,USBPRINT\CanonLBP2900'))
    function Get-Capt2900 {$script:downloads++;return $sample}
    function Digest($path){'A24845B70C4F6671EE861413C5086A04399216F8DDA59AFC7FB402507A14DC97'}
    function Find-PublishedInf($length,$sha){$script:published}
    $report='';$wu=0;$downloads=0;$staged=0;$connected=$false;$service='Disabled';$queue=$false
    Canon '2900'
    if($warned -or $queue -or $wu -or !$spools -or !$registered -or $lastArgs -notmatch '/install' -or $staged -ne 1 -or $downloads -ne 1){throw "Staging failed $report"}
    Canon '2900'
    if($warned -or $staged -ne 1 -or $downloads -ne 1 -or $registrations -ne 1){throw 'Duplicate installation'}
    $failed=$false;$missing=$true
    try{Canon '2900'}catch{$failed=$_.Exception.Message -like '*CAPT x64*'}
    if(!$failed -or $queue){throw 'Missing CAPT files reported ready'}
    $missing=$false
    $registered=$false;$skipRegister=$true;$failed=$false
    try{Canon '2900'}catch{$failed=$_.Exception.Message -like '*Print Spooler*'}
    if(!$failed){throw 'Missing registration reported success'}
    $skipRegister=$false
    Canon '2900'
    if(!$registered -or $staged -ne 1 -or $downloads -ne 1 -or $queue){throw 'Existing INF repair failed'}
    $connected=$true;$port='USB004';$warned=$false;$service='Manual'
    Canon '2900' $true
    if($warned -or !$queue -or $wu -ne 1 -or $downloads -ne 2 -or $lastArgs -notmatch '/install'){throw "Fallback failed $report"}
    Canon '2900'
    if($staged -ne 2){throw 'Reinstalled healthy printer'}
    $queue=$false;$port='';$connected=$false;$opt.Inf=$sample;$published=$null
    Canon '2900'
    if($queue -or $warned -or $wu -ne 1 -or $downloads -ne 2 -or $staged -ne 3){throw 'Local INF failed'}
    $control.Cancel=$true
    Canon '2900'
    if(!$warned -or $staged -ne 3){throw 'Cancelled install'}
    $control.Cancel=$false;$warned=$false;$published=$null;$connected=$false
    $expected='Canon LBP3300';$registered=$false
    [IO.File]::WriteAllLines($sample,@('Class=Printer','[Canon.NTamd64]','"Canon LBP3300"=Install,USBPRINT\CanonLBP3300'))
    Canon '3300'
    if($warned -or $staged -ne 4 -or $lastArgs -match '/install'){throw 'Staging other model failed'}
    $published=$null;$skipPublish=$true
    Canon '3300'
    if(!$warned){throw 'Unverified staging reported success'}
    $skipPublish=$false;$warned=$false;$published='oem123.inf'
    $models=@{'3000'='LBP3000';'3300'='LBP3300';'6030'='LBP6030/6040/6018L';'6230'='LBP6230/6240';'251'='LBP251 UFR II';'3010'='MF3010';'241'='MF240 Series UFRII LT';'244'='MF240 Series UFRII LT'}
    foreach($model in $models.Keys){
        $expected='Canon '+$models[$model];$registered=$false
        [IO.File]::WriteAllLines($sample,@('Class=Printer','[Canon.NTamd64]','%Model%=Install,USBPRINT\Canon','[Strings]',('Model="'+$expected+'"')))
        Canon $model
        if(!$registered -or $warned){throw "Missing driver $expected"}
        $script:canonPackages=@([pscustomobject]@{OriginalFileName=$sample;Version='1.0'})
        $opt.Inf='';$registered=$false
        Canon $model
        if(!$registered -or $warned){throw "Stored INF not repaired $expected"}
        $opt.Inf=$sample
    }
    [IO.File]::WriteAllLines($sample,@('Class=Image','"Canon MF3010"=Install,USB\Canon'))
    $failed=$false
    try{Canon '3010'}catch{$failed=$true}
    if(!$failed){throw 'Scanner INF accepted'}
    'Canon fixtures OK'
}finally{
    if((Split-Path $work -Leaf) -match '^HBCanon-[a-f0-9]{32}$' -and (Split-Path $work) -eq [IO.Path]::GetTempPath().TrimEnd('\')){[IO.Directory]::Delete($work,$true)}
}
