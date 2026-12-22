param([switch]$Online)
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
foreach($module in 'Packages','Device','PrinterDrivers'){. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\$module.ps1")))}
$control=@{Cancel=$false}
$work=Join-Path "$base\obj" ('PrintTest-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($work)
function Log($s){Write-Verbose $s}
function Warn($s){throw $s}
$catalog=Get-PrinterPackages
try{
    if($Online){
        [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
        foreach($pkg in $catalog.Values){
            $source=Get-PrinterSource $pkg
            $text=[IO.File]::ReadAllText($source)
            if((Get-Item $source).Length -ne $pkg.Length -or $text -notmatch 'NTamd64'){throw $source}
            foreach($n in $pkg.Names){if(!$text.Contains('"'+$n+'"')){throw $n}}
            "OK $($pkg.Inf) $($pkg.Names -join ', ')"
        }
    }
    function Spool {}
    function Get-PrinterSource($pkg){$script:downloads++;return "$work\$($pkg.Inf)"}
    function Find-PublishedInf($length,$sha){if($saved[$sha]){'oem1.inf'}}
    function Exec($file,$arguments){
        if($file -ne 'pnputil.exe' -or $arguments -notmatch '^/add-driver ".+\.inf" /install$'){throw 'Wrong installer'}
        $script:saved[$current.Sha]=$true
    }
    function Find-PrinterStoreInf($leaf,$sha){return "C:\Fixture\$leaf"}
    function Get-PrinterDriver($Name){if($installed[$Name]){[pscustomobject]@{Name=$Name;PrinterEnvironment='Windows x64'}}}
    function Add-PrinterDriver($Name,$InfPath,$PrinterEnvironment){
        if($Name -ne $expected -or $InfPath -ne "C:\Fixture\$($current.Inf)" -or $PrinterEnvironment -ne 'Windows x64'){throw "Mismatch $Name"}
        if($installed[$Name]){throw 'Duplicate'}
        $script:installed[$Name]=$true
    }
    $saved=@{};$installed=@{};$downloads=0
    $tasks=Get-Content "$base\assets\tasks.txt" -Encoding UTF8 |Where-Object {$_ -like 'printpkg:*'}
    foreach($task in $tasks){
        $prefix,$key,$i=($task.Split('|')[0] -split ':')
        $current=$catalog[$key]
        $expected=$current.Names[[int]$i]
        Install-CatalogPrinter $key ([int]$i)
        Install-CatalogPrinter $key ([int]$i)
    }
    if($installed.Count -ne 7 -or $downloads -ne 4){throw 'Wrong task count or duplicate download'}
    'Printer packages OK'
}finally{
    if((Split-Path $work) -eq "$base\obj" -and (Split-Path $work -Leaf) -match '^PrintTest-[a-f0-9]{32}$'){[IO.Directory]::Delete($work,$true)}
}
