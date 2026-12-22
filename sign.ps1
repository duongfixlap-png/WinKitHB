#requires -Version 7.0
param([switch]$Init,[switch]$CatalogOnly)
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
    if($CatalogOnly){
        $items=Get-Content "$PSScriptRoot\assets\packages.json" -Raw | ConvertFrom-Json
        foreach($item in $items){
            if($item.sha -notmatch '^[a-f0-9]{64}$' -or $item.url -notmatch '^https://' -or !$item.version){throw "Invalid package $($item.key)"}
        }
        $json=ConvertTo-Json -InputObject @($items) -Depth 5 -Compress
        $payload=[Text.Encoding]::UTF8.GetBytes("WinKitHB-Catalog-1|"+$json)
        $sig=$rsa.SignData($payload,[Security.Cryptography.HashAlgorithmName]::SHA256,[Security.Cryptography.RSASignaturePadding]::Pkcs1)
        [IO.File]::WriteAllText("$PSScriptRoot\assets\catalog.hbs",[Convert]::ToBase64String($sig)+'.'+[Convert]::ToBase64String($payload))
        return
    }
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
