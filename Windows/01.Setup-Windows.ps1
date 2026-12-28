<#
.SYNOPSIS
    First-run Windows setup: offers to rename the PC, then installs apps picked from a menu
    per category via winget.

.DESCRIPTION
    Running with no parameters shows this help and changes nothing. Pass -Run (or
    -MachineName / -InstallAll) to actually run setup.

.PARAMETER Run
    Run setup, asking for anything not given on the command line.

.PARAMETER MachineName
    Computer name to set (letters, digits and hyphens, max 15 characters). Needs an elevated
    shell. If omitted, you're asked - but only while the PC still has its default
    DESKTOP-XXXXXXX / LAPTOP-XXXXXXX name.

.PARAMETER InstallAll
    Skip the app menus and install every app in every category.

.PARAMETER Report
    Compare this PC with what setup would do, without changing anything: the computer name
    (against -MachineName if given), every app in the catalog (what -InstallAll installs)
    and, unless -SkipPostInstallSteps is given, the Windows Terminal settings link into
    Proton Drive. Doesn't need an elevated shell.

.PARAMETER SkipPostInstallSteps
    Stop after the app installs - skip linking Windows Terminal's settings into Proton Drive
    (Terminal\TermSetup.ps1) at the end.

.EXAMPLE
    .\01.Setup-Windows.ps1 -Run
    Asks for the computer name (while it's still the default) and which apps to install.

.EXAMPLE
    .\01.Setup-Windows.ps1 -InstallAll

.EXAMPLE
    .\01.Setup-Windows.ps1 -Report
    Lists which apps are missing and whether the computer name has been set, changing nothing.

.EXAMPLE
    .\01.Setup-Windows.ps1 -MachineName WORKSTATION-01 -InstallAll
    Renames the PC and installs every app with no prompts.
#>

# No positional values: otherwise a mistyped switch such as --report would be taken as a name.
[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$Run,
    [string]$MachineName,
    [switch]$InstallAll,
    [switch]$SkipPostInstallSteps,
    [switch]$Report
)

if (-not ($Run -or $MachineName -or $InstallAll -or $Report)) {
    Get-Help $PSCommandPath -Detailed
    exit 0
}

$scriptRoot = Split-Path -Parent $PSCommandPath

$categories = @(
    [pscustomobject]@{
        Name = 'Comms'
        Apps = @(
            [pscustomobject]@{ Name = 'Discord'; Id = 'Discord.Discord' }
            [pscustomobject]@{ Name = 'Slack'; Id = 'SlackTechnologies.Slack' }
            [pscustomobject]@{ Name = 'Signal'; Id = 'OpenWhisperSystems.Signal' }
            [pscustomobject]@{ Name = 'Microsoft Teams'; Id = 'Microsoft.Teams' }
            [pscustomobject]@{ Name = 'BlueBubbles'; Id = '9p3xf8kj0lsm' }
        )
    },
    [pscustomobject]@{
        Name = 'Media'
        Apps = @(
            [pscustomobject]@{ Name = 'Spotify'; Id = 'Spotify.Spotify' }
            [pscustomobject]@{ Name = 'foobar2000'; Id = 'PeterPawlowski.foobar2000' }
            [pscustomobject]@{ Name = 'AirParrot 3'; Id = 'Squirrels.AirParrot3' }
            [pscustomobject]@{ Name = 'VLC'; Id = 'VideoLAN.VLC' }
            [pscustomobject]@{ Name = 'Jellyfin Media Player'; Id = 'Jellyfin.JellyfinMediaPlayer' }
            [pscustomobject]@{ Name = 'yt-dlp'; Id = 'yt-dlp.yt-dlp' }
        )
    },
    [pscustomobject]@{
        Name = 'Office Apps'
        Apps = @(
            [pscustomobject]@{ Name = 'Microsoft 365'; Id = 'Microsoft.Office' }
            [pscustomobject]@{ Name = 'Obsidian'; Id = 'Obsidian.Obsidian' }
        )
    },
    [pscustomobject]@{
        Name = 'Utilities'
        Apps = @(
            [pscustomobject]@{ Name = 'PowerToys'; Id = 'XP89DCGQ3K6VLD' }
            [pscustomobject]@{ Name = 'Random Dad Jokes for Cmd Pal'; Id = 'MichaelJolley.RandomDadJokesForCmdPal' }
            [pscustomobject]@{ Name = 'Duet Display'; Id = 'Kairos.DuetDisplay' }
            [pscustomobject]@{ Name = 'Fastfetch'; Id = 'Fastfetch-cli.Fastfetch' }
            [pscustomobject]@{ Name = 'Media Controls for Command Palette'; Id = 'JiriPolasek.MediaControlsforCommandPalette' }
            [pscustomobject]@{ Name = 'Proton Pass'; Id = 'Proton.ProtonPass' }
            [pscustomobject]@{ Name = 'Proton Mail Bridge'; Id = 'Proton.ProtonMailBridge' }
            [pscustomobject]@{ Name = 'Ubiquiti WiFi Man Desktop'; Id = 'Ubiquiti.WiFimanDesktop' }
            [pscustomobject]@{ Name = 'Windows Terminal'; Id = 'Microsoft.WindowsTerminal' }
            [pscustomobject]@{ Name = 'Wireshark'; Id = 'WiresharkFoundation.Wireshark' }
            [pscustomobject]@{ Name = 'Windows App'; Id = 'Microsoft.WindowsApp' }
            [pscustomobject]@{ Name = 'Microsoft Edge'; Id = 'Microsoft.Edge' }
            [pscustomobject]@{ Name = '7-Zip'; Id = '7zip.7zip' }
            [pscustomobject]@{ Name = 'balenaEtcher'; Id = 'Balena.Etcher' }
            [pscustomobject]@{ Name = 'Raspberry Pi Imager'; Id = 'RaspberryPiFoundation.RaspberryPiImager' }
            # This repo's own Functions folder. The GitHub address matters: the name alone would
            # be looked up on PyPI, where it isn't ours.
            [pscustomobject]@{ Name = 'Functions tools (genpass, genuser, group-downloads...)'; Id = 'desktop-functions @ git+https://github.com/zonal-coyote-9/configs-desktop.git#subdirectory=Functions'; Kind = 'uv' }
        )
    },
    [pscustomobject]@{
        Name = 'Cloud Storage'
        Apps = @(
            [pscustomobject]@{ Name = 'Proton Drive'; Id = 'Proton.ProtonDrive' }
            [pscustomobject]@{ Name = 'OneDrive'; Id = 'Microsoft.OneDrive' }
        )
    },
    [pscustomobject]@{
        Name = 'Dev'
        Apps = @(
            [pscustomobject]@{ Name = 'Git'; Id = 'Git.Git' }
            [pscustomobject]@{ Name = 'PowerShell'; Id = 'Microsoft.PowerShell' }
            [pscustomobject]@{ Name = 'Azure CLI'; Id = 'Microsoft.AzureCLI' }
            [pscustomobject]@{ Name = 'Visual Studio Code'; Id = 'Microsoft.VisualStudioCode' }
            [pscustomobject]@{ Name = 'Python 3.14'; Id = 'Python.Python.3.14' }
            [pscustomobject]@{ Name = '.NET Runtime 10'; Id = 'Microsoft.DotNet.Runtime.10' }
            [pscustomobject]@{ Name = 'AzCopy'; Id = 'Microsoft.Azure.AZCopy.10' }
            [pscustomobject]@{ Name = 'Azure Storage Explorer'; Id = 'Microsoft.Azure.StorageExplorer' }
            [pscustomobject]@{ Name = 'Royal TS'; Id = 'RoyalApps.RoyalTS.7' }
        )
    },
    [pscustomobject]@{
        Name = 'Creative'
        Apps = @(
            [pscustomobject]@{ Name = 'Paint.NET'; Id = 'dotPDN.PaintDotNet' }
            [pscustomobject]@{ Name = 'Adobe Acrobat Reader'; Id = 'Adobe.Acrobat.Reader.64-bit' }
            [pscustomobject]@{ Name = 'Affinity'; Id = 'Canva.Affinity' }
            [pscustomobject]@{ Name = 'draw.io'; Id = 'JGraph.Draw' }
        )
    },
    [pscustomobject]@{
        Name = 'Others'
        Apps = @(
            [pscustomobject]@{ Name = 'Steam'; Id = 'Valve.Steam' }
            [pscustomobject]@{ Name = 'Bambu Studio'; Id = 'Bambulab.Bambustudio' }
            [pscustomobject]@{ Name = 'GeForce NOW'; Id = 'Nvidia.GeForceNow' }
        )
    },
    [pscustomobject]@{
        Name = 'AI'
        Apps = @(
            [pscustomobject]@{ Name = 'Claude'; Id = 'Anthropic.Claude' }
            [pscustomobject]@{ Name = 'Claude Code'; Id = 'Anthropic.ClaudeCode' }
            [pscustomobject]@{ Name = 'ChatGPT'; Id = '9NT1R1C2HH7J' }
        )
    },
    # Same tools as the Mac and Fedora scripts where they exist, otherwise the closest
    # equivalent. Wireshark is in Utilities. Apps without a Kind come from winget; the others:
    #   uv           - Python command-line tool installed with uv, from PyPI unless the Id is
    #                  "name @ git+URL"
    #   capa / zimmerman / networkminer - downloaded from their authors into $irToolsDir
    [pscustomobject]@{
        Name = 'Incident Response'
        Apps = @(
            [pscustomobject]@{ Name = 'Velociraptor (evidence collection and hunting)'; Id = 'Velocidex.Velociraptor' }
            [pscustomobject]@{ Name = 'osquery (query system state with SQL)'; Id = 'osquery.osquery' }
            [pscustomobject]@{ Name = 'Volatility 3 (memory forensics)'; Id = 'volatility3'; Kind = 'uv' }
            # Exact: otherwise winget also matches VirusTotal.YARA-X and refuses to choose.
            [pscustomobject]@{ Name = 'YARA (match files against malware rules)'; Id = 'VirusTotal.YARA'; Exact = $true }
            [pscustomobject]@{ Name = 'capa (identify what a program can do)'; Id = 'mandiant/capa'; Kind = 'capa' }
            [pscustomobject]@{ Name = 'oletools (malicious Office files)'; Id = 'oletools'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'Cutter (reverse engineering)'; Id = 'Rizin.Cutter' }
            [pscustomobject]@{ Name = 'ClamAV (malware scanner)'; Id = 'Cisco.ClamAV' }
            [pscustomobject]@{ Name = 'ExifTool (file metadata)'; Id = 'OliverBetz.ExifTool' }
            [pscustomobject]@{ Name = 'Nmap (network discovery)'; Id = 'Insecure.Nmap' }
            [pscustomobject]@{ Name = 'Autopsy (disk forensics, built on The Sleuth Kit)'; Id = 'SleuthKit.Autopsy' }
            [pscustomobject]@{ Name = 'Sysinternals Suite (all tools)'; Id = 'Microsoft.Sysinternals.Suite' }
            [pscustomobject]@{ Name = "Eric Zimmerman's tools (all tools)"; Id = 'ericzimmermanstools.com'; Kind = 'zimmerman' }
            [pscustomobject]@{ Name = 'NetworkMiner (network forensics)'; Id = 'netresec.com'; Kind = 'networkminer' }
        )
    }
)

# Tools that aren't in winget are downloaded here.
$irToolsDir = Join-Path "$env:LOCALAPPDATA" 'Programs\ir-tools'

function Show-CategoryMenu {
    param(
        [Parameter(Mandatory = $true)]
        [string]$CategoryName,

        [Parameter(Mandatory = $true)]
        [object[]]$Apps
    )

    Write-Host "" 
    Write-Host "=== $CategoryName ===" -ForegroundColor Cyan
    Write-Host 'Select apps to install for this category.'
    Write-Host '  A = all apps'
    Write-Host '  S = skip this category'
    Write-Host '  Q = quit'

    for ($index = 0; $index -lt $Apps.Count; $index++) {
        $app = $Apps[$index]
        Write-Host ("  {0}. {1} ({2})" -f ($index + 1), $app.Name, $app.Id)
    }

    $selectionInput = Read-Host 'Enter selection (for example: 1,3 or A)'

    if ([string]::IsNullOrWhiteSpace($selectionInput)) {
        return @()
    }

    $normalizedSelection = $selectionInput.Trim().ToLowerInvariant()

    switch ($normalizedSelection) {
        'a' { return $Apps }
        'all' { return $Apps }
        's' { return @() }
        'skip' { return @() }
        'q' { throw 'Selection cancelled by user.' }
        'quit' { throw 'Selection cancelled by user.' }
    }

    $selectedApps = @()
    foreach ($token in ($selectionInput -split ',')) {
        $candidate = $token.Trim()
        if ([string]::IsNullOrWhiteSpace($candidate)) {
            continue
        }

        if ($candidate -match '^\d+$') {
            $appIndex = [int]$candidate - 1
            if ($appIndex -ge 0 -and $appIndex -lt $Apps.Count) {
                $selectedApps += $Apps[$appIndex]
            }
            else {
                Write-Warning "Ignoring invalid selection '$candidate'."
            }
        }
        else {
            Write-Warning "Ignoring invalid selection '$candidate'."
        }
    }

    return $selectedApps
}

function Install-WingetApp {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [string]$Id,

        [switch]$Exact
    )

    Write-Host "Installing $Name..." -ForegroundColor Green
    $exactArgs = @(if ($Exact) { '--exact' })
    & winget install --id $Id @exactArgs --accept-package-agreements --accept-source-agreements

    if ($LASTEXITCODE -ne 0) {
        Write-Warning "Installation failed for $Name (exit code $LASTEXITCODE)."
    }
}

function Update-SessionPath {
    # Installers change PATH in the registry; pick that up without opening a new window.
    $env:PATH = (@('Machine', 'User') | ForEach-Object { [Environment]::GetEnvironmentVariable('PATH', $_) }) -join ';'
}

function Add-ToUserPath([string]$Folder) {
    $current = [Environment]::GetEnvironmentVariable('PATH', 'User')
    if (($current -split ';') -notcontains $Folder) {
        [Environment]::SetEnvironmentVariable('PATH', (@($current, $Folder) | Where-Object { $_ }) -join ';', 'User')
    }
    Update-SessionPath
}

function Add-StartMenuShortcut([string]$Name, [string]$Target) {
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut((Join-Path ([Environment]::GetFolderPath('Programs')) "$Name.lnk"))
    $shortcut.TargetPath = $Target
    $shortcut.Save()
}

function Install-UvTool([string]$Package) {
    if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
        Install-WingetApp -Name 'uv' -Id 'astral-sh.uv' -Exact
        Update-SessionPath
    }
    if ($Package -like '*git+*' -and -not (Get-Command git -ErrorAction SilentlyContinue)) {
        Install-WingetApp -Name 'Git' -Id 'Git.Git' -Exact
        Update-SessionPath
    }
    & uv tool install $Package
    if ($LASTEXITCODE -ne 0) { throw "uv exited with code $LASTEXITCODE" }
    & uv tool update-shell
}

function Install-Capa {
    $release = Invoke-RestMethod 'https://api.github.com/repos/mandiant/capa/releases/latest'
    $asset = $release.assets | Where-Object name -Like '*-windows.zip' | Select-Object -First 1
    if (-not $asset) { throw "no Windows download in capa $($release.tag_name)" }

    $folder = Join-Path $irToolsDir 'bin'
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $zip = Join-Path $irToolsDir $asset.name
    try {
        Invoke-WebRequest $asset.browser_download_url -OutFile $zip -UseBasicParsing
        # GitHub publishes a SHA-256 for each file; refuse anything that doesn't match it.
        if ($asset.digest -ne "sha256:$((Get-FileHash $zip -Algorithm SHA256).Hash)") {
            throw "checksum missing or wrong for $($asset.name)"
        }
        Expand-Archive $zip -DestinationPath $folder -Force
    }
    finally {
        Remove-Item $zip -ErrorAction SilentlyContinue
    }
    Add-ToUserPath $folder
}

function Install-ZimmermanTools {
    # The graphical tools need the .NET Desktop Runtime.
    Install-WingetApp -Name '.NET Desktop Runtime 10' -Id 'Microsoft.DotNet.DesktopRuntime.10' -Exact

    $folder = Join-Path $irToolsDir 'ZimmermanTools'
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    $zip = Join-Path $folder 'Get-ZimmermanTools.zip'
    Invoke-WebRequest 'https://download.ericzimmermanstools.com/Get-ZimmermanTools.zip' -OutFile $zip -UseBasicParsing
    Expand-Archive $zip -DestinationPath $folder -Force
    Remove-Item $zip
    # The author's own downloader. Re-running it only fetches tools that changed.
    & (Join-Path $folder 'Get-ZimmermanTools.ps1') -Dest $folder -NetVersion 10 -NoUpdate

    $tools = Join-Path $folder 'net'
    if (-not (Get-ChildItem $tools -Filter *.exe -Recurse -ErrorAction SilentlyContinue)) { throw 'no tools were downloaded' }
    Add-ToUserPath $tools
    Add-StartMenuShortcut "Eric Zimmerman's Tools" $tools
}

function Install-NetworkMiner {
    New-Item -ItemType Directory -Path $irToolsDir -Force | Out-Null
    $zip = Join-Path $irToolsDir 'NetworkMiner.zip'
    $unpacked = Join-Path $irToolsDir 'NetworkMiner.new'
    $folder = Join-Path $irToolsDir 'NetworkMiner'
    try {
        Invoke-WebRequest 'https://www.netresec.com/?download=NetworkMiner' -OutFile $zip -UseBasicParsing
        Expand-Archive $zip -DestinationPath $unpacked -Force
        # Copied over the top, never deleted first: NetworkMiner keeps extracted evidence
        # (AssembledFiles) in its own folder.
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        $source = Get-ChildItem $unpacked -Directory -Filter 'NetworkMiner_*' | Select-Object -First 1
        if (-not $source) { throw 'unexpected contents in the NetworkMiner download' }
        Get-ChildItem $source.FullName -Force | Copy-Item -Destination $folder -Recurse -Force
    }
    finally {
        Remove-Item $zip, $unpacked -Recurse -Force -ErrorAction SilentlyContinue
    }
    Add-StartMenuShortcut 'NetworkMiner' (Join-Path $folder 'NetworkMiner.exe')
}

function Install-App($App) {
    if (-not $App.Kind) {
        Install-WingetApp -Name $App.Name -Id $App.Id -Exact:([bool]$App.Exact)
        return
    }
    Write-Host "Installing $($App.Name)..." -ForegroundColor Green
    try {
        $ErrorActionPreference = 'Stop'
        switch ($App.Kind) {
            'uv' { Install-UvTool $App.Id }
            'capa' { Install-Capa }
            'zimmerman' { Install-ZimmermanTools }
            'networkminer' { Install-NetworkMiner }
        }
    }
    catch {
        Write-Warning "Installation failed for $($App.Name): $($_.Exception.Message)"
    }
}

# For apps winget doesn't know about.
function Test-NonWingetApp($App) {
    switch ($App.Kind) {
        'uv' { [bool]((Get-Command uv -ErrorAction SilentlyContinue) -and ((& uv tool list 2>$null) -match "^$(($App.Id -split ' ')[0]) ")) }
        'capa' { Test-Path (Join-Path $irToolsDir 'bin\capa.exe') }
        'zimmerman' { Test-Path (Join-Path $irToolsDir 'ZimmermanTools\net') }
        'networkminer' { Test-Path (Join-Path $irToolsDir 'NetworkMiner\NetworkMiner.exe') }
    }
}

function Set-MachineName([string]$RequestedName) {
    # Same idea as the Mac/Fedora setup scripts: without -MachineName, only prompt while the
    # PC still has Windows' auto-generated name, so re-running setup doesn't ask again. A name
    # passed with -MachineName is applied even if the PC was renamed before.
    if (-not $RequestedName -and $env:COMPUTERNAME -notmatch '^(DESKTOP|LAPTOP)-[A-Z0-9]{7}$') {
        Write-Host "Computer name already set to '$env:COMPUTERNAME', skipping" -ForegroundColor Yellow
        return
    }

    $isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if (-not $isAdmin) {
        Write-Warning "Renaming the PC needs an elevated shell - re-run as Administrator, or use Settings > System > About > Rename this PC."
        return
    }

    $newName = if ($RequestedName) { $RequestedName.Trim() } else { (Read-Host "Enter machine name [$env:COMPUTERNAME]").Trim() }
    if ([string]::IsNullOrWhiteSpace($newName) -or $newName -eq $env:COMPUTERNAME) {
        Write-Host "Keeping computer name '$env:COMPUTERNAME'." -ForegroundColor Yellow
        return
    }
    # NetBIOS names: letters, digits and hyphens, at most 15 characters.
    if ($newName -notmatch '^[A-Za-z0-9-]{1,15}$') {
        Write-Warning "'$newName' isn't a valid computer name (letters, digits, hyphens, max 15 characters) - skipping rename."
        return
    }
    Rename-Computer -NewName $newName -Force
    Write-Host "Computer will be renamed to '$newName' after the next restart." -ForegroundColor Green
}

#region Report (read-only - compares this PC with what setup would do)
# There are no menus in a report, so the apps checked are the whole catalog (what -InstallAll
# installs).
if ($Report) {
    $reportResults = [System.Collections.Generic.List[object]]::new()
    function Add-ReportRow($Category, $Setting, $Expected, $Found, $Ok = $null) {
        if ($null -eq $Ok) { $Ok = "$Expected" -eq "$Found" }
        $reportResults.Add([pscustomobject]@{
            Category = $Category; Setting = $Setting; Expected = $Expected; Found = $Found
            Status   = if ($Ok) { 'OK' } else { 'MISMATCH' }
        })
    }

    if ($MachineName) {
        Add-ReportRow 'Computer name' 'Name' $MachineName.Trim() $env:COMPUTERNAME ($env:COMPUTERNAME -ieq $MachineName.Trim())
    } else {
        Add-ReportRow 'Computer name' 'Name' 'a name you chose (not DESKTOP-/LAPTOP-XXXXXXX)' $env:COMPUTERNAME ($env:COMPUTERNAME -notmatch '^(DESKTOP|LAPTOP)-[A-Z0-9]{7}$')
    }

    # One query for everything when the WinGet PowerShell module is installed; otherwise one
    # 'winget list' per app (slower, but needs nothing extra).
    $installedIds = $null
    if (Get-Command Get-WinGetPackage -ErrorAction SilentlyContinue) {
        Write-Host 'Reading installed apps (WinGet module)...'
        $installedIds = @(Get-WinGetPackage -ErrorAction SilentlyContinue | ForEach-Object { $_.Id })
    } elseif (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Write-Warning 'winget not found - apps not checked.'
    } else {
        Write-Host 'Checking each app with winget (this takes a minute or two)...'
    }
    if ($installedIds -or (Get-Command winget -ErrorAction SilentlyContinue)) {
        foreach ($category in $categories) {
            foreach ($app in $category.Apps) {
                $found = if ($app.Kind) {
                    Test-NonWingetApp $app
                } elseif ($null -ne $installedIds) {
                    $installedIds -contains $app.Id
                } else {
                    & winget list --id $app.Id --exact --accept-source-agreements --disable-interactivity *> $null
                    $LASTEXITCODE -eq 0
                }
                Add-ReportRow $category.Name $app.Name 'installed' $(if ($found) { 'installed' } else { 'missing' })
            }
        }
    }

    Write-Host "`n=== Report: Expected vs Found ===" -ForegroundColor Cyan
    $reportResults | Format-Table Category, Setting, Expected, Found, Status -AutoSize
    $mismatches = @($reportResults | Where-Object Status -eq 'MISMATCH')
    if ($mismatches.Count) {
        foreach ($m in $mismatches) { Write-Host " - [$($m.Category)] $($m.Setting): expected '$($m.Expected)', found '$($m.Found)'" -ForegroundColor Red }
        Write-Host "$($mismatches.Count) item(s) would change." -ForegroundColor Yellow
    } else {
        Write-Host 'Everything already matches.' -ForegroundColor Green
    }

    if (-not $SkipPostInstallSteps) {
        # The post-install step links Terminal's settings into Proton Drive - TermSetup.ps1
        # reports on that itself.
        Write-Host "`n=== Post-install: Windows Terminal settings link ===" -ForegroundColor Cyan
        & (Join-Path $scriptRoot 'Terminal\TermSetup.ps1') -Report
    }
    exit 0
}
#endregion

Set-MachineName $MachineName

$selectedByCategory = @{}

if ($InstallAll) {
    Write-Host '-InstallAll: installing every app in every category, no menus.' -ForegroundColor Cyan
}

try {
    foreach ($category in $categories) {
        $selectedApps = if ($InstallAll) { $category.Apps } else { Show-CategoryMenu -CategoryName $category.Name -Apps $category.Apps }
        $selectedByCategory[$category.Name] = $selectedApps
    }
}
catch {
    Write-Host 'Selection cancelled. Exiting.' -ForegroundColor Yellow
    exit 1
}

foreach ($category in $categories) {
    $selectedApps = $selectedByCategory[$category.Name]

    if ($null -eq $selectedApps -or $selectedApps.Count -eq 0) {
        Write-Host "Skipping $($category.Name)." -ForegroundColor Yellow
        continue
    }

    Write-Host "" 
    Write-Host "Installing apps for $($category.Name)..." -ForegroundColor Yellow

    foreach ($app in $selectedApps) {
        Install-App $app
    }
}

Write-Host ""
Write-Host 'App installs done. Next: run .\02.Configure-Windows.ps1 -Run to apply Windows preference settings.' -ForegroundColor Cyan

if ($SkipPostInstallSteps) {
    Write-Host 'Skipping post-install setup steps.' -ForegroundColor Yellow
    exit 0
}

Write-Host "" 
Write-Host 'Running post-install setup...' -ForegroundColor Cyan

# Links Windows Terminal's settings into Proton Drive so they sync between machines.
$terminalSetupScript = Join-Path $scriptRoot 'Terminal\TermSetup.ps1'
if (Test-Path $terminalSetupScript) {
    & $terminalSetupScript -Run
}
else {
    Write-Warning "Terminal setup script not found at $terminalSetupScript - clone the whole repository to run it."
}