$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\Packages.ps1")))
$work=Join-Path $base ('obj\media-'+[guid]::NewGuid().ToString('N'))
$root=$work
$tech=$true;$mode='install'
$opt=@{Year='2021';Edition='Volume';Language='en-us';Arch='64';Extras=@('Outlook')}
$packages=@{}
function Log($s){}
function TrustedSetup($file,$pattern){$script:verified=$file}
function GetPackage {return "$work\odt.exe"}
function Exec($file,$arguments){
    if($arguments -like '/quiet /extract:*'){return}
    if($file -ne $script:verified){throw 'Not verified'}
    if($arguments -notmatch '^/(config|configure) "([^"]+)"$'){throw "Unexpected interactive command $arguments"}
    $script:verb=$Matches[1]
    $script:config=([xml][IO.File]::ReadAllText($Matches[2])).Configuration
    $script:calls++
}
function Fixture([string]$path){
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    [IO.File]::WriteAllText($path,'fixture')
}
function Check-Refusal($folder,$expected){
    $prior=$script:calls
    try{Install-OfficeMedia $folder;throw 'Unexpected success'}catch{if($_.Exception.Message -notlike $expected){throw}}
    if($prior -ne $script:calls){throw 'Should not launch'}
}
try{
    $calls=0
    $disc=Join-Path $work 'Office & Test'
    Fixture "$disc\setup.exe"
    Check-Refusal $disc '*Không nhận diện*'
    foreach($platform in 'x64','x86'){
        $opt.Arch=if($platform -eq 'x64'){'64'}else{'32'}
        $build='16.0.12345.12345'
        $src="$disc\Office\Data\$build"
        Fixture "$src\stream.$platform.x-none.dat"
        Check-Refusal $disc '*thiếu ngôn ngữ*'
        Fixture "$src\stream.$platform.en-us.dat"
        foreach($year in '2016','2019','2021','2024'){
            $opt.Year=$year
            $opt.Edition=if($year -eq '2016'){'Retail'}else{'Volume'}
            Install-OfficeMedia $disc
            $a=$config.Add
            if($verb -ne 'configure' -or $config.Display.Level -ne 'None' -or $config.Display.AcceptEULA -ne 'TRUE' -or $a.SourcePath -ne $disc -or $a.Version -ne $build -or $a.OfficeClientEdition -ne $opt.Arch -or $a.Product.ExcludeApp.ID -contains 'Outlook'){throw 'Bad ODT config'}
        }
    }
    $opt.Year='2016';$opt.Arch='64'
    foreach($sku in 'ProPlus','Standard'){
        $folder=Join-Path $work $sku
        $path=if($sku -eq 'ProPlus'){"$folder\x64"}else{$folder}
        Fixture "$path\setup.exe"
        Fixture "$path\$sku.WW\$($sku)WW.msi"
        Install-OfficeMedia $folder
        if($verb -ne 'config' -or $config.Product -ne $sku -or $config.Display.Level -ne 'none' -or $config.Display.AcceptEula -ne 'yes' -or $config.Display.SuppressModal -ne 'yes' -or $config.Display.CompletionNotice -ne 'no'){throw 'Bad MSI config'}
    }
    if($calls -ne 10){throw 'Wrong command count'}
    $opt.Iso="$work\sample.img";Fixture $opt.Iso
    function Get-DiskImage { @{Attached=$script:attached} }
    function Mount-DiskImage { @{Attached=$true} }
    function Get-Volume {process{[pscustomobject]@{DriveLetter='Z'}}}
    function Dismount-DiskImage {$script:unmounted++}
    function Install-OfficeMedia($media){throw 'Simulated setup failure'}
    foreach($attached in $false,$true){
        try{InstallOffice;throw 'Unexpected success'}catch{if($_.Exception.Message -ne 'Simulated setup failure'){throw}}
        if($unmounted -ne 1){throw 'Incorrect unmount'}
    }
    'Office media OK: 8 Click-to-Run, 2 MSI, invalid media and mount cleanup'
}finally{
    if((Split-Path $work) -eq (Join-Path $base 'obj') -and (Split-Path $work -Leaf) -match '^media-[a-f0-9]{32}$' -and [IO.Directory]::Exists($work)){[IO.Directory]::Delete($work,$true)}
}
