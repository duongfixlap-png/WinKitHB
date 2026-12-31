$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. "$base\src\Deployment.ps1"
function Test-Inventory {
    $raw=@(
        @{number=0;id='D';serial='S0';style='GPT';size=900;parts=@(@{id='OTHER';kind='Basic';number=1;offset=1;size=899})},
        @{number=1;id='W';serial='S1';style='GPT';size=500;parts=@(
            @{id='EFI';kind='System';efi=$true;number=1;offset=1;size=20},
            @{id='OS';kind='Basic';boot=$true;number=2;offset=21;size=400},
            @{id='DATA';kind='Basic';number=3;offset=421;size=79})}
    )
    $raw|ConvertTo-Json -Depth 6|ConvertFrom-Json
}
$initial=Test-Inventory
$plan=New-HBLayout $initial
$initial[1].number=4
$initial[1].parts[1].number=5
$r=Resolve-HBLayout $plan $initial
if($r.Disk -ne 4 -or $r.Windows -ne 5 -or $r.EFI -ne 1){throw 'Disk reordering'}
foreach($change in @(
    {$sample[0].id='W'},
    {$sample[0].parts[0].id='OS'},
    {$sample[1].parts[1].offset=27},
    {$sample[1].serial=''},
    {$sample[1].parts[2].size=80},
    {$sample[1].parts[1].kind='Recovery'},
    {$sample[1].parts+=$sample[0].parts[0]},
    {$sample[1].style='MBR'}
)){
    $sample=Test-Inventory
    & $change
    $rejected=$false
    try{$null=Resolve-HBLayout $plan $sample}catch{$rejected=$true}
    if(!$rejected){throw "Unsafe layout $change"}
}
'Layout: changed numbers OK, 8 invalid layouts rejected'
