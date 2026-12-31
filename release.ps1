#requires -Version 7.0
# Chỉ thực hiện phát hành trên máy giữ khóa. GitHub CLI xử lý đăng nhập.
param([switch]$Publish)
$ErrorActionPreference='Stop'
Push-Location $PSScriptRoot
try{
    if($Publish){
        if(git status --porcelain){throw 'Cần kiểm tra và commit thay đổi trước khi phát hành.'}
        $head=git rev-parse HEAD
        $remote=(git ls-remote origin refs/heads/main) -split '\s+'
        if($remote[0] -ne $head){throw 'main trên GitHub chưa trùng với phiên bản cục bộ.'}
        if(!(Get-Command gh -ErrorAction Ignore)){throw 'Cần GitHub CLI để dùng -Publish.'}
    }
    & .\build.ps1 -Production
    & .\sign.ps1
    $folder=Join-Path (Split-Path $PSScriptRoot) Release
    foreach($name in 'WinKitHB','HoTroHB'){
        $file=Join-Path $folder "$name.exe"
        $version=[Reflection.AssemblyName]::GetAssemblyName($file).Version.ToString()
        $p=Start-Process -WindowStyle Hidden -FilePath $file -ArgumentList '--verify --update-test' -PassThru -Wait
        if($p.ExitCode -ne 0){throw "Xem $file.test.txt"}
    }
    [IO.File]::WriteAllText("$folder\version.txt",$version,[Text.Encoding]::ASCII)
    $files=@('WinKitHB.exe','HoTroHB.exe','WinKitHB.hbupdate','HoTroHB.hbupdate','version.txt','LICENSE-WinUtil.txt','OFL.txt')|ForEach-Object {Join-Path $folder $_}
    if($version -eq '1.0.0.10'){
        $zip=Join-Path $folder 'Bo_Font_Full.zip'
        if((Get-FileHash -LiteralPath $zip).Hash -ne '7ae8418ffac08476e8a409efe103fb4873092e2007d23c713a053b1e788f4a94'){throw 'Thiếu bộ font HB đã xác minh.'}
        $files+=$zip
    }
    $files|ForEach-Object { "$( (Get-FileHash $_).Hash.ToLowerInvariant() )  $([IO.Path]::GetFileName($_))" }|Set-Content "$folder\SHA256SUMS.txt" -Encoding ascii
    if($Publish){
        $tag='v'+$version
        gh release create $tag @files "$folder\SHA256SUMS.txt" --repo duongfixlap-png/WinKitHB --target $head --title "WinKit HB $version" --generate-notes --latest
        if($LASTEXITCODE){throw 'GitHub chưa xác nhận phát hành.'}
    }else{Write-Host "Đã kiểm tra và chuẩn bị gói $version trong $folder."}
}finally{Pop-Location}
