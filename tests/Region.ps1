$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\System.ps1")))
$state=@{}
$control=@{Cancel=$false}
function Log($s){}
function Warn($s){$script:warned=$true}
function Set-TimeZone($Id){$script:tz=$Id}
function Get-TimeZone {return @{Id=$script:tz}}
function Set-WinCultureFromLanguageListOptOut($OptOut){$script:separate=$OptOut}
function Set-WinHomeLocation($GeoId){$script:geoCode=$GeoId}
function Get-WinHomeLocation {return @{GeoId=$script:geoCode}}
function Set-Culture($CultureInfo){$script:state.LocaleName=$CultureInfo.Name}
function SetValue($path,$key,$value,$kind){$script:state[$key]=$value}
function Get-ItemProperty($LiteralPath){
    if($LiteralPath -like '*\NtpClient'){return @{Enabled=$ntp}}
    if($LiteralPath -like '*\Parameters'){return @{Type=$syncType;NtpServer=$server}}
    if($LiteralPath -like '*\International'){return $script:state}
    return @{CurrentBuildNumber=26100}
}
function Get-CimInstance {return @{PartOfDomain=$domain}}
function Test-Path {return $policy}
function Get-Service {return @{StartType=$startType;Status='Stopped'}}
function Start-Service($Name){if($Name -ne 'W32Time'){throw 'Bad service'};$script:started=$true}
function Set-Service($Name,$StartupType){$script:svcType=$StartupType}
function Start-Sleep {}
function Exec($file,$arguments){
    if($file -ne 'w32tm.exe'){throw 'Wrong command'}
    if($arguments -like '/config *'){$script:configs+=$arguments;return}
    if($arguments -ne '/resync /rediscover'){throw 'Wrong resync'}
    $script:attempts++
    if($script:attempts -le $failures){throw 'No clock data'}
}
LocalSetup 'region'
if($tz -ne 'SE Asia Standard Time' -or $geoCode -ne 251 -or !$separate -or $state.LocaleName -ne 'vi-VN' -or $state.sShortTime -ne 'HH:mm' -or $state.sTimeFormat -ne 'HH:mm:ss' -or $state.sShortDate -ne 'dd/MM/yyyy'){throw 'Region invalid'}
$state=@{};$domain=$false;$policy=$false;$ntp=1;$syncType='NTP';$server='existing.test';$startType='Manual';$configs=@();$attempts=0;$failures=2
LocalSetup 'timesync'
if(!$started -or $configs.Count -or $attempts -ne 3){throw 'Retry or existing source'}
$startType='Disabled';$ntp=0;$syncType='NoSync';$attempts=0;$failures=0
LocalSetup 'timesync'
if($svcType -ne 'Manual' -or $state.Enabled -ne 1 -or $configs[0] -notmatch 'time.windows.com' -or $attempts -ne 1){throw 'Disabled service'}
$domain=$true;$configs=@();$attempts=0;$state=@{};$svcType=$null
LocalSetup 'timesync'
if(!$warned -or $svcType -or $attempts){throw 'Managed disabled'}
$startType='Manual'
LocalSetup 'timesync'
if($configs.Count -or $attempts -ne 1 -or $state.Count){throw 'Managed clock'}
$attempts=0;$failures=3;$caught=$false
try{LocalSetup 'timesync'}catch{$caught=$true}
if(!$caught -or $attempts -ne 3){throw 'Persistent failure missed'}
'Vietnam region and time sync fixtures OK'
