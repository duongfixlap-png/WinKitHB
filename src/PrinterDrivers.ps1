function Get-PrinterPackages {
    return @{
        'hp402n'=@{
            Names=@('HP LaserJet Pro M402-M403 n-dne PCL-6')
            Url='https://catalog.s.download.windowsupdate.com/c/msdownload/update/driver/drvs/2016/05/20872552_25513599b53d0937df6bd3f06ca8958c1816fe99.cab'
            Cab='C3FC46F8F7919C7384655485D4633917F9668CE4594B53578ADECEDCD51F160E'
            Inf='hpdo602a4_x64.inf';Length=5326
            Sha='A346E616AC7D7C86117AB4D620F9F89189396BD9FBA87A99F9AA628C3AEBA00C'
        }
        'hp402'=@{
            Names=@('HP LaserJet Pro M402-M403 PCL-6')
            Url='https://catalog.s.download.windowsupdate.com/d/msdownload/update/driver/drvs/2016/05/20862305_7361905f88979a979ccc5f675eddc570702368dc.cab'
            Cab='E64F25BE9A88ED31B1E4B9748C35275121F52B6539BAB6EED0D2AF15EE654BDA'
            Inf='hpdo542a4_x64.inf';Length=5302
            Sha='D8FB46FB85DCB1AA93EF436AD4069FF6F7F031C2563E3BA6204972E7BAAF24B0'
        }
        'brohl'=@{
            Names=@('Brother HL-L2320D series','Brother HL-L2360D series')
            Url='https://catalog.s.download.windowsupdate.com/c/msdownload/update/driver/drvs/2017/03/7a83f3a0-c4bf-4193-a703-19cb06414fc9_b5bce34019f0d763629cd23d87c81aa9d11d34aa.cab'
            Cab='D5159C961195E005C0EC43EE0B19F7836000F2C1CD40728DA9D096DBD85A1A10'
            Inf='BROHL13A.INF';Length=11493
            Sha='9D32E02075CDFFD48AF1BF4DAEA132AB53A3301E8A18311BFFB491394D75EE88'
        }
        'bromfp'=@{
            Names=@('Brother DCP-L2520D series','Brother DCP-L2540DW series','Brother MFC-L2700DW series')
            Url='https://catalog.s.download.windowsupdate.com/d/msdownload/update/driver/drvs/2023/07/e24273f5-a117-42dc-abf2-abf28bb0c088_a7533d02288572c3e658cbd21f502dc3835d5e20.cab'
            Cab='19E9BC52F2E2E2A67392283412D44AB4061DA93540D5621D55390DE4295DD6D4'
            Inf='BRPRM13A.INF';Length=22666
            Sha='D5419F41ED39FDB7E12C331C481EC843472EE94BFECE584A5E3236ACBEB244E5'
        }
    }
}
function Get-PrinterSource($pkg){
    if($env:PROCESSOR_ARCHITECTURE -ne 'AMD64'){throw 'Gói máy in yêu cầu Windows x64.'}
    $dir=Join-Path $work $pkg.Cab
    $file=Join-Path $dir $pkg.Inf
    if(![IO.File]::Exists($file)){
        [void][IO.Directory]::CreateDirectory($dir)
        $cab=Join-Path $dir 'driver.cab'
        Log "Tải từ Microsoft Update Catalog • $($pkg.Inf)"
        Fetch $pkg.Url $cab
        if((Digest $cab) -ne $pkg.Cab){throw 'Sai SHA-256 của gói máy in.'}
        Exec 'expand.exe' ((QuotePath $cab)+' -F:* '+(QuotePath $dir))
    }
    $cat=[IO.Path]::ChangeExtension($file,'.cat')
    if((Digest $file) -ne $pkg.Sha -or !(SignedBy $cat '^Microsoft Windows Hardware Compatibility Publisher$')){
        throw 'Không xác minh được INF hoặc chữ ký Microsoft của catalog máy in.'
    }
    return $file
}
function Find-PrinterStoreInf($leaf,$sha){
    $store="$env:windir\System32\DriverStore\FileRepository"
    foreach($dir in Get-ChildItem -LiteralPath $store -Directory -Filter "$($leaf)_amd64_*"){
        $path=Join-Path $dir.FullName $leaf
        if([IO.File]::Exists($path) -and (Digest $path) -eq $sha){return $path}
    }
}
function Get-RegisteredDriver($name){
    Get-PrinterDriver -Name $name -ErrorAction Ignore |
        Where-Object {$_.Name -eq $name -and $_.PrinterEnvironment -eq 'Windows x64'} | Select-Object -First 1
}
function Register-PrintDriver($name,$leaf,$sha,[bool]$reinstall=$false){
    Spool
    if($reinstall -or !(Get-RegisteredDriver $name)){
        Log "Đang đăng ký $name với Print Spooler…"
        $params=@{Name=$name;PrinterEnvironment='Windows x64';ErrorAction='Stop'}
        $storePath=Find-PrinterStoreInf $leaf $sha
        if($storePath){$params.InfPath=$storePath}
        try{Add-PrinterDriver @params}
        catch{
            if($reinstall -or !(Get-RegisteredDriver $name)){throw "Chưa đăng ký được $name với Print Spooler • $($_.Exception.Message)"}
        }
    }
    for($i=0;$i -lt 10;$i++){
        if(Get-RegisteredDriver $name){
            Log "Đã xác nhận $name (Windows x64) trong Print Spooler. Bấm Xem driver đã cài để kiểm tra."
            return
        }
        if($control.Cancel){break}
        Start-Sleep -Milliseconds 500
    }
    throw "Print Spooler chưa nhận $name. Hãy thử lại mục lỗi."
}
function Install-CatalogPrinter($key,$index){
    $pkg=(Get-PrinterPackages)[$key]
    if(!$pkg -or $index -lt 0 -or $index -ge $pkg.Names.Count){throw 'Mẫu máy in không hợp lệ.'}
    $name=$pkg.Names[$index]
    $published=Find-PublishedInf $pkg.Length $pkg.Sha
    if(!$published){
        $source=Get-PrinterSource $pkg
        if($control.Cancel){Warn 'Đã dừng trước khi cài driver.';return}
        Exec 'pnputil.exe' ('/add-driver '+(QuotePath $source)+' /install')
        $published=Find-PublishedInf $pkg.Length $pkg.Sha
        if(!$published){throw "Chưa xác minh được INF của $name trong Windows."}
    }
    Log "$name • $published"
    if($control.Cancel){Warn 'Đã dừng trước khi đăng ký driver.';return}
    Register-PrintDriver $name $pkg.Inf $pkg.Sha
}
function Get-CanonDriverName($file,$model){
    if([IO.Path]::GetExtension($file) -ne '.inf'){throw 'Chọn tệp INF chính hãng của Canon.'}
    $inf=[IO.File]::ReadAllText($file)
    if($inf -notmatch '(?im)^\s*Class\s*=\s*"?Printer"?\s*(;.*)?$'){throw 'Hãy chọn INF máy in, không chọn INF máy quét.'}
    $pattern=switch($model){
        '241' {'MF[\s-]*(241d?|240)(?!\d)'}
        '244' {'MF[\s-]*(244dw|244|240)(?!\d)'}
        '3010' {'MF[\s-]*3010(?!\d)'}
        default {"LBP[\s-]*$model(?!\d)"}
    }
    $strings=@{}
    foreach($item in [regex]::Matches($inf,'(?im)^\s*([\w.-]+)\s*=\s*"([^"]+)"')){
        $strings[$item.Groups[1].Value]=$item.Groups[2].Value
    }
    $names=foreach($row in [regex]::Matches($inf,'(?im)^[ \t]*("[^"\r\n]+"|%[^%\r\n]+%)[ \t]*=[ \t]*[^,;\r\n]+,')){
        $token=$row.Groups[1].Value
        $name=if($token.StartsWith('%')){$strings[$token.Trim('%')]}else{$token.Trim('"')}
        if($name -match '^Canon\s' -and $name -match $pattern){$name}
    }
    $names=@($names | Select-Object -Unique)
    if($names.Count -ne 1){throw "Không xác định được duy nhất một driver Canon $model. Chọn INF máy in x64 đúng mẫu."}
    return $names[0]
}
function Find-StoredCanon($model){
    # Only inspect third-party printer packages already published by Windows.
    if($null -eq $script:canonPackages){
        $script:canonPackages=@(Get-WindowsDriver -Online -ErrorAction Stop |
            Where-Object {$_.ClassName -eq 'Printer' -and $_.ProviderName -match 'Canon' -and $_.OriginalFileName -match '_amd64_'})
    }
    $candidates=@(foreach($pkg in $script:canonPackages){
        try{$name=Get-CanonDriverName $pkg.OriginalFileName $model}catch{continue}
        [pscustomobject]@{Name=$name;Path=$pkg.OriginalFileName;Version=[version]$pkg.Version}
    })
    if(@($candidates.Name | Select-Object -Unique).Count -eq 1){
        $candidates | Sort-Object Version -Descending | Select-Object -First 1
    }
}
