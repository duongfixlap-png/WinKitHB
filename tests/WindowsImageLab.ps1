#requires -RunAsAdministrator
param([Parameter(Mandatory=$true)][string]$Iso,
      [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$ExpectedHash,
      [Parameter(Mandatory=$true)][int]$Index)
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
if(!(Test-Path -LiteralPath $Iso -PathType Leaf) -or $Iso -notmatch '\.iso$'){throw 'ISO required'}
$lab=Join-Path $base ('obj\boot-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $lab
$vhd="$lab\fixture.vhdx"
if((Get-PSDrive -Name $lab.Substring(0,1)).Free -lt 50GB){throw 'Need 50 GB free'}
$media=Get-Content -Raw "$base\src\Media.ps1"
try{
    if($vhd -notmatch '^[A-Za-z]:\\[\w \.\\-]+$' -or (Test-Path -LiteralPath $vhd)){throw 'Bad fixture path'}
    ('create vdisk file="'+$vhd+'" maximum=73728 type=expandable')|Set-Content "$lab\create.txt" -Encoding ASCII
    diskpart.exe /s "$lab\create.txt"|Out-Null
    if($LASTEXITCODE -or !(Test-Path -LiteralPath $vhd)){throw 'VHDX unavailable'}
    $image=Mount-DiskImage -ImagePath $vhd -PassThru -NoDriveLetter
    $disk=Get-Disk -Number $image.Number
    if(!$image.Attached -or $disk.Size -ne 72GB -or $disk.BusType -ne 'File Backed Virtual' -or $disk.PartitionStyle -ne 'RAW' -or $disk.IsSystem -or $disk.IsBoot){throw "Not a new virtual disk $($disk.BusType)"}
    # Restrict the installer to the new lab file. No caller-specified destination.
    $labGuard={
    function Get-HBNewDisk($key,[string]$style){
        $mounted=Get-DiskImage -ImagePath $vhd
        if(!$mounted.Attached){throw 'Unexpected dismount'}
        $now=Get-Disk -Number $mounted.Number
        if($now.Path -ne $key.Path -or $now.PartitionStyle -ne $style -or $now.BusType -ne 'File Backed Virtual' -or $now.Size -ne 72GB -or $now.IsSystem -or $now.IsBoot){throw 'Wrong disk'}
        if($style -eq 'GPT' -and $now.Guid -ne $key.Guid){throw 'Wrong GUID'}
        $now
    }
    }
    $ssd=Get-Content -Raw "$base\src\NewDisk.ps1"
    $run=[scriptblock]::Create($media.Replace('#newdisk',$ssd+[Environment]::NewLine+$labGuard.ToString()))
    $guard=@{Path=$disk.Path;Bytes=$disk.Size;Hash=$ExpectedHash;Approved=$true;BlankCheck=[Func[string,long,bool]]{
        param($device,$length)
        $a=Get-DiskImage -ImagePath $vhd
        $test=Get-Disk -Number $a.Number
        return ($a.Attached -and $test.Path -eq $device -and $length -eq 72GB -and $test.PartitionStyle -eq 'RAW' -and $test.BusType -eq 'File Backed Virtual')
    }}
    $code=& $run newssd $Iso $ExpectedHash $Index '' $guard
    if($code -ne 'SSD_READY'){throw "Unexpected result $code"}
    Write-Output "Staged and validated offline on $vhd"
}finally{
    if($image){Dismount-DiskImage -ImagePath $vhd|Out-Null}
}
