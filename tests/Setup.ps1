$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
foreach($file in 'System','Device'){. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\$file.ps1")))}
function Log($message){$script:report+=$message}
function Warn($message){Log $message}
function RestartNeeded {$script:restart=$true}
function Get-CimInstance { @{PartOfDomain=$domain} }
function Get-ItemProperty { @{CurrentBuildNumber=19045;EnableLUA=1} }
function Get-ItemPropertyValue { $script:setting }
function Set-ItemProperty($LiteralPath,$Name,$Value,$Type){
    if($Name -ne 'EnableLUA' -or $Value -ne 0 -or $Type -ne 'DWord'){throw 'Unexpected write'}
    $script:writes++
    if(!$blocked){$script:setting=$Value}
}
function Get-MpComputerStatus {}
function Get-BitLockerVolume { @{VolumeStatus=$state;ProtectionStatus='Off';EncryptionPercentage=42} }
$writes=0;$setting=1;$restart=$false;$report=''
foreach($tech in $false,$true){
    foreach($mode in 'preview','cache','refresh','install'){
        foreach($confirmed in $false,$true){
            foreach($domain in $true,$null,$false){
                $req=@{ConfirmedSetup=$confirmed}
                if($tech -and $mode -eq 'install' -and $confirmed -and $domain -eq $false){continue}
                $failed=$false
                try{LocalSetup 'setupUac'}catch{$failed=$true}
                if(!$failed -or $writes -or $restart){throw 'Unexpected change'}
            }
        }
    }
}
$domain=$false;$mode='install';$tech=$true;$req=@{ConfirmedSetup=$true}
$blocked=$true;$failed=$false
try{LocalSetup 'setupUac'}catch{$failed=$true}
if(!$failed -or $restart -or $writes -ne 1){throw 'Policy failure ignored'}
$blocked=$false
LocalSetup 'setupUac'
if(!$restart -or $writes -ne 2 -or $setting -ne 0){throw 'Setup failed'}
$restart=$false
LocalSetup 'setupUac'
if($restart -or $writes -ne 2){throw 'Repeated write'}
foreach($case in @{'FullyDecrypted'='Ổ không mã hóa';'EncryptionInProgress'='đang mã hóa';'EncryptionPaused'='tạm dừng mã hóa';'DecryptionInProgress'='42%';'DecryptionPaused'='tạm dừng';'FullyEncrypted'='vẫn mã hóa'}.GetEnumerator()){
    $report='';$state=$case.Key
    DeviceInfo 'checksecurity'
    if(!$report.Contains($case.Value)){throw $report}
}
'Setup mocks OK'
