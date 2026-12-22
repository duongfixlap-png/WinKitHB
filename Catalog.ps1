#requires -Version 7.0
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
$catalog=Get-Content assets\packages.json -Raw | ConvertFrom-Json
$names=@{'VNGCorp.Zalo'='Zalo PC';'CocCoc.CocCoc'='Cốc Cốc';'lamquangminh.EVKey'='EVKey';'DucFabulous.UltraViewer'='UltraViewer';'Microsoft.EdgeWebView2Runtime'='Microsoft Edge WebView2';'Microsoft.OfficeDeploymentTool'='Office Deployment Tool';'TeamViewer.TeamViewer'='TeamViewer'}
$ids=(Get-Content assets\winget.txt -Raw).Trim().Split(' ')|Where-Object {$_ -notin 'Microsoft.DirectX','UniKey.UniKey','TeamViewer.TeamViewer'}
$meta=$ids|ForEach-Object -Parallel {
    $id=$_
    $raw=(winget show -e --id $id --source winget --disable-interactivity | Out-String)
    $data=@{id=$id}
    foreach($k in 'Installer Url','Installer Type','Installer SHA256','Version'){
        if($raw -match "(?im)^\s*$k\s*:\s*(.+)$"){$data[($k -replace 'Installer ','').ToLower()]=$Matches[1].Trim()}
    }
    [pscustomobject]$data
} -ThrottleLimit 5
$all=foreach($id in $ids){
    $v=$meta|Where-Object id -eq $id
    $hit=$catalog|Where-Object key -eq $id|Select-Object -First 1
    if($id -eq 'lamquangminh.EVKey'){
        $release=Invoke-RestMethod 'https://api.github.com/repos/lamquangminh/EVKey/releases/tags/Release'
        $asset=$release.assets|Where-Object name -eq 'EVKey.zip'
        if($asset.digest -notmatch '^sha256:[0-9a-f]{64}$'){throw 'EVKey digest missing'}
        $hit.sha=$asset.digest.Substring(7)
        $hit.version=$asset.updated_at.ToString().Substring(0,10)
        $hit
        continue
    }
    if(!$v.sha256 -or $v.url -notmatch '^https://'){Write-Warning "Keep previous $id";if($hit){$hit};continue}
    $label=if($names[$id]){$names[$id]}else{$hit.name}
    if(!$label){$label=$id}
    [ordered]@{key=$id;name=$label;url=$v.url;sha=$v.sha256;version=$v.version;type=$v.type}
}
$all|ConvertTo-Json -Depth 5|Set-Content assets\packages.json -Encoding utf8
"Resolved $($all.Count) packages"
