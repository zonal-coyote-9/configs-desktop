<#
.SYNOPSIS
    Replaces Windows Terminal's settings folder with a link into Proton Drive, so Terminal
    settings sync between machines.

.DESCRIPTION
    Makes %LocalAppData%\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState a
    symbolic link to Apps\Terminal\Win inside your Proton Drive "My files" folder. Proton
    Drive must be installed, signed in and syncing - the folder is found from the sync
    location Proton Drive registers with Windows, the same way 02.Configure-Windows.ps1
    finds it.

    If Apps\Terminal\Win doesn't exist in Proton Drive yet (the first machine you run this
    on), this machine's current Terminal settings are copied there first, so nothing is
    lost. If it does exist, this machine's settings folder is replaced by the synced one.
    Running with no parameters shows this help and changes nothing.

.PARAMETER Run
    Create the link, replacing the existing settings folder.

.PARAMETER Report
    Show whether the settings folder is already linked into Proton Drive, without changing
    anything.

.EXAMPLE
    .\TermSetup.ps1 -Run

.EXAMPLE
    .\TermSetup.ps1 -Report
#>

# No positional values: otherwise a mistyped switch such as --report would be ignored.
[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$Run,
    [switch]$Report
)

if (-not ($Run -or $Report)) {
    Get-Help $PSCommandPath -Detailed
    exit 0
}

$localState = "$Env:LocalAppData\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState"

function Find-ProtonDriveRoot {
    # Proton Drive registers its sync folders with Windows, so this only finds a folder that's
    # really being synced for you. Prefers "My files" over "Other computers" backups.
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $roots = foreach ($key in Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\SyncRootManager' -ErrorAction SilentlyContinue) {
        if ($key.PSChildName -notmatch '^ProtonDrive!') { continue }
        $path = (Get-ItemProperty (Join-Path $key.PSPath 'UserSyncRoots') -ErrorAction SilentlyContinue).$sid
        if ($path -and (Test-Path -LiteralPath $path -PathType Container)) { $path }
    }
    $roots | Sort-Object {
        if ($_ -match '\\My files$') { 0 } elseif ($_ -match '\\Other computers\\') { 2 } else { 1 }
    } | Select-Object -First 1
}

$protonRoot = Find-ProtonDriveRoot
$target = if ($protonRoot) { Join-Path $protonRoot 'Apps\Terminal\Win' } else { $null }
$item = Get-Item -LiteralPath $localState -Force -ErrorAction SilentlyContinue
$linked = $target -and $item -and $item.LinkType -and "$($item.Target)".TrimEnd('\') -ieq $target.TrimEnd('\')

if ($Report) {
    $found = if (-not $item) { 'missing' } elseif ($item.LinkType) { "link to $($item.Target)" } else { 'local folder' }
    $rows = @(
        [pscustomobject]@{ Setting = 'Proton Drive sync folder'; Expected = 'found'; Found = $(if ($protonRoot) { $protonRoot } else { 'not found' }); Status = $(if ($protonRoot) { 'OK' } else { 'MISMATCH' }) }
        [pscustomobject]@{ Setting = 'Terminal settings folder'; Expected = $(if ($target) { "link to $target" } else { 'link into Proton Drive' }); Found = $found; Status = $(if ($linked) { 'OK' } else { 'MISMATCH' }) }
    )
    $rows | Format-Table -AutoSize
    if ($linked) {
        Write-Host 'Already linked.' -ForegroundColor Green
    } elseif (-not $protonRoot) {
        Write-Host 'Install Proton Drive, sign in and let it finish syncing before running with -Run.' -ForegroundColor Yellow
    } elseif (Test-Path -LiteralPath $target) {
        Write-Host "Running with -Run would replace this machine's Terminal settings with the synced ones in $target." -ForegroundColor Yellow
    } else {
        Write-Host "Running with -Run would copy this machine's Terminal settings to $target, then link to them." -ForegroundColor Yellow
    }
    exit 0
}

if (-not $protonRoot) {
    Write-Error "Proton Drive's sync folder wasn't found - install Proton Drive, sign in and let it finish syncing, then re-run."
    exit 1
}
if ($linked) {
    Write-Host "Terminal settings are already linked to $target." -ForegroundColor Green
    exit 0
}

if (-not (Test-Path -LiteralPath $target)) {
    # First machine: seed the synced folder with this machine's settings before replacing them.
    New-Item -ItemType Directory -Path $target -Force | Out-Null
    if ($item -and -not $item.LinkType) {
        Copy-Item -Path (Join-Path $localState '*') -Destination $target -Recurse -Force
        Write-Host "Copied this machine's Terminal settings to $target." -ForegroundColor Green
    }
}

if ($item -and $item.LinkType) {
    # An existing link (e.g. to the old OneDrive folder): remove just the link. Remove-Item
    # -Recurse on a link in Windows PowerShell 5.1 would delete what it points to.
    $item.Delete()
} elseif ($item) {
    Remove-Item -LiteralPath $localState -Force -Recurse
}
New-Item -ItemType SymbolicLink -Path $localState -Target $target | Out-Null
Write-Host "Terminal settings now link to $target - restart Windows Terminal to pick them up." -ForegroundColor Green
