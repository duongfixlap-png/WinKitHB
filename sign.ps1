#requires -Version 7.0
param([switch]$Init)
$ErrorActionPreference='Stop'
$homeKey=Join-Path $env:LOCALAPPDATA 'WinKitHB-Publisher'
$private=Join-Path $homeKey 'Release.dpapi'
$pub=Join-Path $PSScriptRoot 'assets\publisher.xml'
$rsa=[Security.Cryptography.RSA]::Create(3072)
$scope=[Security.Cryptography.DataProtectionScope]::CurrentUser
try {
    if($Init -and !(Test-Path $private) -and !(Test-Path $pub)){
        [void][IO.Directory]::CreateDirectory($homeKey)
        [IO.File]::WriteAllBytes($private,[Security.Cryptography.ProtectedData]::Protect($rsa.ExportPkcs8PrivateKey(),$null,$scope))
        [IO.File]::WriteAllText($pub,$rsa.ToXmlString($false))
        return
    }
    if(!(Test-Path $private)){throw 'Không có khóa phát hành trong hồ sơ Windows này.'}
    $read=0
    $rsa.ImportPkcs8PrivateKey([Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($private),$null,$scope),[ref]$read)
    if($rsa.ToXmlString($false) -cne [IO.File]::ReadAllText($pub).Trim()){throw 'Khóa ký không khớp mã nguồn.'}
    if($Init){return}
    $folder=Join-Path (Split-Path $PSScriptRoot) 'Release'
    foreach($name in 'HoTroHB','WinKitHB'){
        $exe=Join-Path $folder "$name.exe"
        $bytes=[IO.File]::ReadAllBytes($exe)
        $version=[Reflection.AssemblyName]::GetAssemblyName($exe).Version.ToString()
        $header=[Text.Encoding]::ASCII.GetBytes("WinKitHB1|$name|$version|")
        [byte[]]$payload=$header+$bytes
        $sig=$rsa.SignData($payload,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)
        [IO.File]::WriteAllBytes("$folder\$name.hbupdate",[byte[]]($sig+$payload))
        Write-Host "Đã ký $name $version"
    }
} finally {$rsa.Dispose()}
