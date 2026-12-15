<#
.SYNOPSIS
    Replaces Windows Terminal's settings folder with a link into OneDrive, so Terminal
    settings sync between machines.

.DESCRIPTION
    Deletes %LocalAppData%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState and
    recreates it as a symbolic link to %OneDriveConsumer%\Apps\Terminal\Win. Only run it once
    OneDrive is installed and syncing. Running with no parameters shows this help and changes
    nothing.

.PARAMETER Run
    Delete the existing settings folder and create the link.

.PARAMETER Report
    Show whether the settings folder is already linked into OneDrive, without changing
    anything.

.EXAMPLE
    .\TermSetup.ps1 -Run

.EXAMPLE
    .\TermSetup.ps1 -Report
#>

param(
    [switch]$Run,
    [switch]$Report
)

if (-not ($Run -or $Report)) {
    Get-Help $PSCommandPath -Detailed
    exit 0
}

if ($Report) {
    $localState = "$Env:LocalAppData\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState"
    $target = "$Env:OneDriveConsumer\Apps\Terminal\Win"
    $item = Get-Item -LiteralPath $localState -Force -ErrorAction SilentlyContinue
    $found = if (-not $item) { 'missing' } elseif ($item.LinkType) { "link to $($item.Target)" } else { 'local folder' }
    $rows = @(
        [pscustomobject]@{ Setting = 'OneDrive settings folder'; Expected = $target; Found = $(if (Test-Path -LiteralPath $target) { $target } else { 'missing' }) }
        [pscustomobject]@{ Setting = 'Terminal settings folder'; Expected = "link to $target"; Found = $found }
    )
    foreach ($row in $rows) { $row | Add-Member Status $(if ($row.Expected -eq $row.Found) { 'OK' } else { 'MISMATCH' }) }
    $rows | Format-Table -AutoSize
    if ($rows.Status -contains 'MISMATCH') {
        Write-Host 'Running with -Run would replace the Terminal settings folder with the link.' -ForegroundColor Yellow
    } else {
        Write-Host 'Already linked.' -ForegroundColor Green
    }
    exit 0
}

Remove-Item -Path $Env:LocalAppData\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState -Force -Recurse
New-Item -ItemType SymbolicLink -Path "$Env:LocalAppData\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState" -Target "$Env:OneDriveConsumer\Apps\Terminal\Win"