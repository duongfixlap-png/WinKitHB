$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot
. ([scriptblock]::Create([IO.File]::ReadAllText("$base\src\WindowsUpdates.ps1")))
function Log($s){}
function Warn($s){$script:warning=$true}
function RestartNeeded {$script:restart=$true}
$control=@{Cancel=$false}
foreach($title in 'Cumulative Update Preview','Firmware','BIOS','Windows 11, version 25H2','Feature update to Windows 11','Insider preview'){
    if(Test-HBStandardPatch @{Title=$title}){throw $title}
}
if(Test-HBStandardPatch @{Title='Update';BrowseOnly=$true}){throw 'Optional'}
if(Test-HBStandardPatch @{Title='Windows';Categories=@(@{CategoryID='3689BDC8-B205-4AF4-8D4A-A63924C5E9D5'})}){throw 'Upgrade'}
if(!(Test-HBStandardPatch @{Title='2026-12 Cumulative Update for .NET Framework'})){throw 'Missing standard patch'}
function Find-HBPatches($session){
    $script:scans++
    if($scans -le 2){
        $id=if($case -eq 'stuck'){1}else{$scans}
        [pscustomobject]@{Title="Update $id";Identity=@{UpdateID=$id;RevisionNumber=1};InstallationBehavior=@{CanRequestUserInput=$false}}
    }
}
function Install-HBPatch($session,$patch){
    $script:installs++
    if($case -eq 'restart'){return 'restart'}
    if($case -eq 'failure'){throw 'test'}
    return 'done'
}
foreach($case in 'normal','stuck','restart','failure','cancel'){
    $scans=0;$installs=0;$restart=$false;$warning=$false;$control.Cancel=$case -eq 'cancel'
    Invoke-HBPatchRounds 'mock'
    switch($case){
        normal {if($scans -ne 3 -or $installs -ne 2 -or $warning){throw $case}}
        stuck {if($installs -ne 1 -or !$warning){throw $case}}
        restart {if(!$restart -or $installs -ne 1){throw $case}}
        failure {if(!$warning -or $scans -ne 1){throw $case}}
        cancel {if($scans -or $installs){throw $case}}
    }
}
'Windows Update fixtures OK'
