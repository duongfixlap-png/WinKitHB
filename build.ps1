#requires -Version 7
param([switch]$Production)
$ErrorActionPreference='Stop'
Push-Location $PSScriptRoot
try{
    $folder=if($Production){"Release"}else{"Studio"}
    $out=Join-Path (Split-Path $PSScriptRoot) $folder
    $null=New-Item -ItemType Directory -Path $out,obj -Force
    $pe=Join-Path $out 'PE'
    $null=New-Item -ItemType Directory -Path $pe -Force
    foreach($module in 'Media','Deployment','CheckPE','SetupGuard','NewDisk'){
        $scriptFile="src\$module.ps1"
        $parseErrors=$null
        $null=[System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $scriptFile),[ref]$null,[ref]$parseErrors)
        if($parseErrors.Count){throw ($parseErrors.Message -join ' ')}
        if($module -notin 'SetupGuard','NewDisk'){Copy-Item -LiteralPath $scriptFile -Destination $pe -Force}
    }
    $roslyn=Join-Path (Split-Path (Get-Command dotnet.exe).Source) "sdk\$(dotnet --version)\Roslyn\bincore\csc.dll"
    $fx="$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319"
    $sma=(& "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -Command '[System.Management.Automation.PSObject].Assembly.Location').Trim()
    $references=@('mscorlib','System','System.Core','System.Xml','System.Xml.Linq','System.Drawing','System.Windows.Forms','System.Web.Extensions','System.Management','System.Printing','System.IO.Compression','System.IO.Compression.FileSystem','WPF\PresentationFramework','WPF\PresentationCore','WPF\WindowsBase','System.Xaml')|ForEach-Object {if(Test-Path "$fx\$_.dll"){"/reference:$fx\$_.dll"}else{"/reference:$fx\WPF\$_.dll"}}
    $data=Get-Content 'assets\winutil-registry.json' -Raw | ConvertFrom-Json -AsHashtable
    $selected=@{}
    foreach($line in Get-Content 'assets\tasks.txt'){
        if($line -match '^reg:(\w+)\|'){
            $k=$Matches[1]
            $selected[$k]=$data[$k]
            if(!$selected[$k]){throw "Unknown WinUtil registry item $k"}
        }
    }
    $selected|ConvertTo-Json -Depth 7|Set-Content obj\tweaks.json -Encoding utf8
    $pkgs=@(Get-Content assets\packages.json -Raw |ConvertFrom-Json)
    $pkgs+=@{key='dx';type='legacy';name='DirectX';url='https://download.microsoft.com/download/8/4/a/84a35bf1-dafe-4ae8-82af-ad2ae20b6b14/directx_Jun2010_redist.exe';sha='053F76DCBB28802E23341B6A787E3B0791C0FA5C8D4D011B1044172DBF89C73B';version='June 2010'}
    $pkgs+=@{key='unicode';type='font';name='Noto Sans';url='https://raw.githubusercontent.com/google/fonts/main/ofl/notosans/NotoSans%5Bwdth,wght%5D.ttf';sha='BFB7BB691513F12E734DC346C03A03F784912432D7E3FA8E56EFCF906FE86B3D';version='Noto Sans'}
    foreach($p in $pkgs){if($p.sha -notmatch '^[a-f0-9]{64}$' -or $p.url -notlike 'https://*'){throw "Bad manifest $($p.key)"}}
    $pkgs|ConvertTo-Json -Depth 5|Set-Content obj\catalog.json -Encoding utf8
    $parts='Packages','AppUpdates','Device','PrinterDrivers','System','Uninstall','Startup','StoreSetup','WindowsUpdates','Desktop'|ForEach-Object {Get-Content "src\$_.ps1" -Raw}
    (Get-Content src\Engine.ps1 -Raw).Replace('#modules',($parts -join [Environment]::NewLine))|Set-Content obj\engine.ps1 -Encoding utf8BOM
    & powershell.exe -NoProfile -NonInteractive -Command '$e=$null; $null=[System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path obj\engine.ps1),[ref]$null,[ref]$e); if($e.Count){$e|ForEach-Object { Write-Host $_.Message $_.Extent.Text};exit 1}'
    if($LASTEXITCODE){throw 'PowerShell syntax error'}
    Add-Type -AssemblyName System.Drawing
    $image=[Drawing.Image]::FromFile("$PSScriptRoot\assets\hb.jpg")
    $canvas=New-Object Drawing.Bitmap 128,128
    $g=[Drawing.Graphics]::FromImage($canvas);$g.Clear([Drawing.Color]::White);$g.DrawImage($image,0,20,128,84);$g.Dispose()
    $mem=[IO.MemoryStream]::new();$canvas.Save($mem,[Drawing.Imaging.ImageFormat]::Png)
    $wr=[IO.BinaryWriter]::new([IO.File]::Create("$PSScriptRoot\obj\hb.ico"))
    $wr.Write([byte[]](0,0,1,0,1,0,128,128,0,0,1,0,32,0));$wr.Write([int]$mem.Length);$wr.Write(22);$wr.Write($mem.ToArray());$wr.Dispose()
    $image.Dispose();$mem.Dispose();$canvas.Dispose()
    $resources='assets\hb.jpg','assets\publisher.xml','assets\LICENSE-WinUtil.txt','assets\OFL.txt','assets\tasks.txt','assets\fonts-hb.json','obj\engine.ps1','obj\catalog.json','obj\tweaks.json','obj\hb.ico'|ForEach-Object {"/resource:$_,$([IO.Path]::GetFileName($_))"}
    $src=@((Get-ChildItem src\*.cs).FullName)
    foreach($edition in 'HoTroHB','WinKitHB'){
        $more=@("/define:CUSTOMER")
        if($edition -eq 'WinKitHB'){$more='/define:TECH','/resource:src\FinishPE.cmd,FinishPE.cmd','/resource:src\NewDisk.ps1,NewDisk.ps1','/resource:src\SetupGuard.ps1,SetupGuard.ps1','/resource:src\Media.ps1,Media.ps1','/resource:src\Deployment.ps1,Deployment.ps1',"/resource:$out\HoTroHB.exe,client",'/resource:assets\HB-Windows-10.png,HB-Windows-10.png','/resource:assets\HB-Windows-11.png,HB-Windows-11.png'}
        if(!$Production -and $edition -eq "HoTroHB"){$more+="/define:SUPPORT_PREVIEW"}
        & dotnet $roslyn /nologo /noconfig /nostdlib+ /deterministic+ /langversion:latest /target:winexe /platform:x64 /win32icon:obj\hb.ico /win32manifest:assets\app.manifest /optimize+ "/out:$out\$edition.exe" "/reference:$sma" @references @resources @more @src
        if($LASTEXITCODE){throw 'Build failed'}
    }
    Copy-Item assets\LICENSE-WinUtil.txt,assets\OFL.txt -Destination $out -Force
    Get-ChildItem "$out\*.exe"|Select-Object Name,Length
}finally{Pop-Location}
