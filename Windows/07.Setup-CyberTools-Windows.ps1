<#
.SYNOPSIS
    Installs cyber security tools picked from a menu per category: Incident Response and OSINT.

.DESCRIPTION
    Most tools come from winget. The rest are Python tools installed with uv, or downloads from
    their makers. Running with no parameters shows this help and changes nothing.

    Safe to re-run. Picking a downloaded tool again updates it.

.PARAMETER Run
    Choose tools from the menus and install them.

.PARAMETER InstallAll
    Skip the menus and install every tool in both categories.

.PARAMETER Report
    Show which tools are installed (every tool in the catalog), without changing anything.

.EXAMPLE
    .\07.Setup-CyberTools-Windows.ps1 -Run

.EXAMPLE
    .\07.Setup-CyberTools-Windows.ps1 -InstallAll

.EXAMPLE
    .\07.Setup-CyberTools-Windows.ps1 -Report
#>

# No positional values, so a mistyped switch such as --report is rejected.
[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$Run,
    [switch]$InstallAll,
    [switch]$Report
)

if (-not ($Run -or $InstallAll -or $Report)) {
    Get-Help $PSCommandPath -Detailed
    exit 0
}

# Same tools as the Mac and Fedora scripts where they exist, otherwise the closest
# equivalent. Wireshark is in 01.Setup-Windows.ps1, under Utilities. Tools without a Kind come
# from winget; the others:
#   uv           - Python command-line tool installed with uv, from PyPI unless the Id is
#                  "name@git+URL". Anything after the name is passed on as extra options.
#   github       - standalone program from a GitHub release (see $githubTools)
#   zimmerman / networkminer - downloaded from their makers' sites
$categories = @(
    [pscustomobject]@{
        Name = 'Incident Response'
        Apps = @(
            [pscustomobject]@{ Name = 'Velociraptor (evidence collection and hunting)'; Id = 'Velocidex.Velociraptor' }
            [pscustomobject]@{ Name = 'osquery (query system state with SQL)'; Id = 'osquery.osquery' }
            [pscustomobject]@{ Name = 'Volatility 3 (memory forensics)'; Id = 'volatility3'; Kind = 'uv' }
            # Exact: otherwise winget also matches VirusTotal.YARA-X and refuses to choose.
            [pscustomobject]@{ Name = 'YARA (match files against malware rules)'; Id = 'VirusTotal.YARA'; Exact = $true }
            [pscustomobject]@{ Name = 'capa (identify what a program can do)'; Id = 'mandiant/capa'; Kind = 'github' }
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
    },
    [pscustomobject]@{
        Name = 'OSINT'
        Apps = @(
            [pscustomobject]@{ Name = 'Maltego (link analysis)'; Id = 'Maltego.Maltego' }
            [pscustomobject]@{ Name = 'Sherlock (find a username across sites)'; Id = 'sherlock-project'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'Maigret (profile a username across sites)'; Id = 'maigret'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'GHunt (Google accounts)'; Id = 'ghunt'; Kind = 'uv' }
            # From GitHub: the theHarvester on PyPI is an abandoned 2019 copy.
            [pscustomobject]@{ Name = 'theHarvester (emails, names and hosts for a domain)'; Id = 'theharvester@git+https://github.com/laramies/theHarvester.git'; Kind = 'uv' }
            [pscustomobject]@{ Name = "Amass (map a domain's internet-facing systems)"; Id = 'owasp-amass/amass'; Kind = 'github' }
            [pscustomobject]@{ Name = 'Subfinder (find subdomains)'; Id = 'projectdiscovery/subfinder'; Kind = 'github' }
            [pscustomobject]@{ Name = 'dnstwist (lookalike and phishing domains)'; Id = 'dnstwist'; Kind = 'uv' }
            # Shodan's tool still needs a module that newer setuptools removed.
            [pscustomobject]@{ Name = 'Shodan (search internet-connected devices)'; Id = 'shodan --with setuptools<81'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'gowitness (screenshot websites)'; Id = 'sensepost/gowitness'; Kind = 'github' }
            [pscustomobject]@{ Name = 'waybackpack (download Wayback Machine history)'; Id = 'waybackpack'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'Instaloader (Instagram posts and metadata)'; Id = 'instaloader'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'Tor Browser'; Id = 'TorProject.TorBrowser'; Exact = $true }
            [pscustomobject]@{ Name = 'Google Earth Pro (geolocation)'; Id = 'Google.EarthPro' }
        )
    }
)

# Tools that aren't in winget are downloaded here.
$toolsDir = Join-Path "$env:LOCALAPPDATA" 'Programs\cyber-tools'

# GitHub repo -> program name and release file. The x64 builds also run on ARM PCs.
$githubTools = @{
    'mandiant/capa'              = @{ Exe = 'capa.exe'; File = '*-windows.zip' }
    'owasp-amass/amass'          = @{ Exe = 'amass.exe'; File = '*_windows_amd64.tar.gz' }
    'projectdiscovery/subfinder' = @{ Exe = 'subfinder.exe'; File = '*_windows_amd64.zip' }
    'sensepost/gowitness'        = @{ Exe = 'gowitness.exe'; File = '*-windows-amd64.exe' }
}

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
    $uvArgs = $Package -split ' '
    & uv tool install @uvArgs
    if ($LASTEXITCODE -ne 0) { throw "uv exited with code $LASTEXITCODE" }
    & uv tool update-shell
}

function Install-GitHubTool([string]$Repo) {
    $tool = $githubTools[$Repo]
    $release = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/latest"
    $asset = $release.assets | Where-Object name -Like $tool.File | Select-Object -First 1
    if (-not $asset) { throw "no Windows download in $Repo $($release.tag_name)" }

    $folder = Join-Path $toolsDir 'bin'
    $unpacked = Join-Path $toolsDir "$($tool.Exe).new"
    New-Item -ItemType Directory -Path $folder, $unpacked -Force | Out-Null
    $download = Join-Path $unpacked $asset.name
    try {
        Invoke-WebRequest $asset.browser_download_url -OutFile $download -UseBasicParsing
        # GitHub publishes a SHA-256 for each file; refuse anything that doesn't match it.
        if ($asset.digest -ne "sha256:$((Get-FileHash $download -Algorithm SHA256).Hash)") {
            throw "checksum missing or wrong for $($asset.name)"
        }
        if ($asset.name -like '*.zip') {
            Expand-Archive $download -DestinationPath $unpacked -Force
        }
        elseif ($asset.name -like '*.tar.gz') {
            # Windows' own tar: Git's, if it's on PATH, misreads C:\ paths.
            & "$env:SystemRoot\System32\tar.exe" -xzf $download -C $unpacked
            if ($LASTEXITCODE -ne 0) { throw "couldn't unpack $($asset.name)" }
        }
        else {
            Rename-Item $download $tool.Exe
        }
        $program = Get-ChildItem $unpacked -Recurse -File -Filter $tool.Exe | Select-Object -First 1
        if (-not $program) { throw "$($tool.Exe) isn't in $($asset.name)" }
        Copy-Item $program.FullName (Join-Path $folder $tool.Exe) -Force
    }
    finally {
        Remove-Item $unpacked -Recurse -Force -ErrorAction SilentlyContinue
    }
    Add-ToUserPath $folder
    Write-Host "$($tool.Exe) $($release.tag_name) installed to $folder"
}

function Install-ZimmermanTools {
    # The graphical tools need the .NET Desktop Runtime.
    Install-WingetApp -Name '.NET Desktop Runtime 10' -Id 'Microsoft.DotNet.DesktopRuntime.10' -Exact

    $folder = Join-Path $toolsDir 'ZimmermanTools'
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
    New-Item -ItemType Directory -Path $toolsDir -Force | Out-Null
    $zip = Join-Path $toolsDir 'NetworkMiner.zip'
    $unpacked = Join-Path $toolsDir 'NetworkMiner.new'
    $folder = Join-Path $toolsDir 'NetworkMiner'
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
            'github' { Install-GitHubTool $App.Id }
            'zimmerman' { Install-ZimmermanTools }
            'networkminer' { Install-NetworkMiner }
        }
    }
    catch {
        Write-Warning "Installation failed for $($App.Name): $($_.Exception.Message)"
    }
}

# For tools winget doesn't know about.
function Test-NonWingetApp($App) {
    switch ($App.Kind) {
        'uv' { [bool]((Get-Command uv -ErrorAction SilentlyContinue) -and ((& uv tool list 2>$null) -match "^$(($App.Id -split '[@ ]')[0]) ")) }
        'github' { Test-Path (Join-Path $toolsDir "bin\$($githubTools[$App.Id].Exe)") }
        'zimmerman' { Test-Path (Join-Path $toolsDir 'ZimmermanTools\net') }
        'networkminer' { Test-Path (Join-Path $toolsDir 'NetworkMiner\NetworkMiner.exe') }
    }
}

#region Report (read-only)
# There are no menus in a report, so it checks the whole catalog.
if ($Report) {
    $reportResults = [System.Collections.Generic.List[object]]::new()
    function Add-ReportRow($Category, $Setting, $Expected, $Found, $Ok = $null) {
        if ($null -eq $Ok) { $Ok = "$Expected" -eq "$Found" }
        $reportResults.Add([pscustomobject]@{
            Category = $Category; Setting = $Setting; Expected = $Expected; Found = $Found
            Status   = if ($Ok) { 'OK' } else { 'MISMATCH' }
        })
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
    exit 0
}
#endregion

$selectedByCategory = @{}

if ($InstallAll) {
    Write-Host '-InstallAll: installing every tool, no menus.' -ForegroundColor Cyan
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

Write-Host ''
Write-Host 'Done. Open a new terminal to use the command-line tools.' -ForegroundColor Cyan
