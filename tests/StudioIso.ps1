#requires -RunAsAdministrator
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
$lab=Join-Path $base ('obj\iso-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path "$lab\src","$lab\media\sources"
$iso="$lab\fixture.iso"
try{
    'Read only'|Set-Content "$lab\src\test.txt"
    New-WindowsImage -ImagePath "$lab\media\sources\install.wim" -CapturePath "$lab\src" -Name 'HB Sample'|Out-Null
    # Signed placeholder for inspect only. Never launch Windows Setup.
    Copy-Item "$env:windir\System32\oobe\Setup.exe" "$lab\media\setup.exe"
    Add-Type -TypeDefinition @"
using System.IO;
using System.Runtime.InteropServices;
using System.Runtime.InteropServices.ComTypes;
public class FixtureISO {
    public static void Save(object stream,string path,int block,int blocks){
        var input=(IStream)stream;
        var bytes=new byte[block];
        using(var file=File.Create(path)){
            for(int i=0;i<blocks;i++){
                input.Read(bytes,block,System.IntPtr.Zero);
                file.Write(bytes,0,block);
            }
        }
    }
}
"@
    $fs=New-Object -ComObject IMAPI2FS.MsftFileSystemImage
    $fs.ChooseImageDefaultsForMediaType(12)
    $fs.FileSystemsToCreate=4
    $fs.Root.AddTree("$lab\media",$false)
    $image=$fs.CreateResultImage()
    [FixtureISO]::Save($image.ImageStream,$iso,$image.BlockSize,$image.TotalBlocks)
    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($image)
    [void][Runtime.InteropServices.Marshal]::FinalReleaseComObject($fs)
    [GC]::Collect()
    [GC]::WaitForPendingFinalizers()
    $result=& "$base\src\Media.ps1" inspect $iso |ConvertFrom-Json
    if($result.images[0].name -ne 'HB Sample' -or (Get-DiskImage -ImagePath $iso).Attached){throw 'Read or dismount failed'}
    Mount-DiskImage -ImagePath $iso -Access ReadOnly|Out-Null
    $result=& "$base\src\Media.ps1" inspect $iso|ConvertFrom-Json
    if(!(Get-DiskImage -ImagePath $iso).Attached){throw 'Existing mount lost'}
    'ISO synthetic: read WIM index, only dismounted own mount'
}finally{
    if((Test-Path -LiteralPath $iso) -and (Get-DiskImage -ImagePath $iso).Attached){Dismount-DiskImage -ImagePath $iso|Out-Null}
    if((Resolve-Path -LiteralPath $lab).Path -eq $lab -and $lab.StartsWith("$base\obj\iso-")){Remove-Item -LiteralPath $lab -Recurse -Force}
}
