<#
.SYNOPSIS
    Installs cyber security tools picked from a menu per category: Incident Response,
    OSINT, Security Testing and Desktop Bookmarks.

.DESCRIPTION
    Most tools come from winget. The rest are Python tools installed with uv, or downloads from
    their makers. Running with no parameters shows this help and changes nothing.

    Safe to re-run. Picking a downloaded tool again updates it.

.PARAMETER Run
    Choose tools from the menus and install them.

.PARAMETER InstallAll
    Skip the menus and install every tool in every category.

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
#   psmodule     - PowerShell module from the PowerShell Gallery, for PowerShell 7
#   links        - a folder of website shortcuts on the Desktop (see $bookmarks)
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
            # Plaso breaks, or silently finds nothing, with library versions newer than itself, so
            # this holds everything at its 2026-10-27 release. Move the date when a newer one is out.
            [pscustomobject]@{ Name = 'Plaso (timelines from many evidence sources)'; Id = 'plaso --python 3.12 --exclude-newer 2026-10-28'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'Hayabusa (hunt through Windows event logs)'; Id = 'Yamato-Security/hayabusa'; Kind = 'github' }
            [pscustomobject]@{ Name = 'Chainsaw (search Windows event logs and other artefacts)'; Id = 'WithSecureLabs/chainsaw'; Kind = 'github' }
            [pscustomobject]@{ Name = 'bulk_extractor (pull emails, URLs and more from disk images)'; Id = 'simsong/bulk_extractor'; Kind = 'github' }
            [pscustomobject]@{ Name = 'TestDisk and PhotoRec (recover partitions and files)'; Id = 'CGSecurity.TestDisk'; Exact = $true }
            [pscustomobject]@{ Name = 'Ghidra (in-depth reverse engineering)'; Id = 'NationalSecurityAgency/ghidra'; Kind = 'github' }
            [pscustomobject]@{ Name = 'Suricata (check network traffic against intrusion rules)'; Id = 'OISF.Suricata'; Exact = $true }
            [pscustomobject]@{ Name = 'MVT (check phones for spyware)'; Id = 'mvt'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'DB Browser for SQLite (browser and phone databases)'; Id = 'DBBrowserForSQLite.DBBrowserForSQLite'; Exact = $true }
            [pscustomobject]@{ Name = 'CyberChef (decode and untangle data)'; Id = 'gchq/CyberChef'; Kind = 'github' }
            [pscustomobject]@{ Name = 'dnSpyEx (take apart .NET programs)'; Id = 'dnSpyEx.dnSpy'; Exact = $true }
            [pscustomobject]@{ Name = 'System Informer (inspect running processes)'; Id = 'WinsiderSS.SystemInformer'; Exact = $true }
            [pscustomobject]@{ Name = 'MemProcFS (browse a memory capture like a drive)'; Id = 'ufrisk/MemProcFS'; Kind = 'github' }
            [pscustomobject]@{ Name = 'YARA Forge rules (ready-made malware rules for YARA)'; Id = 'YARAHQ/yara-forge'; Kind = 'github' }
            [pscustomobject]@{ Name = 'Hindsight (browser history timelines)'; Id = 'pyhindsight'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'extract-msg (read saved Outlook emails)'; Id = 'extract-msg'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'peepdf (suspicious PDF files)'; Id = 'peepdf-3'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'Dissect (search disk images for evidence)'; Id = 'dissect-target[full]'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'Acquire (collect evidence from this PC or a disk image)'; Id = 'acquire'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'HxD (hex editor)'; Id = 'MHNexus.HxD'; Exact = $true }
            [pscustomobject]@{ Name = 'Detect It Easy (identify unknown files)'; Id = 'horsicq.DIE-engine'; Exact = $true }
            [pscustomobject]@{ Name = 'Microsoft-Extractor-Suite (collect Microsoft 365 and Entra logs)'; Id = 'Microsoft-Extractor-Suite'; Kind = 'psmodule' }
            [pscustomobject]@{ Name = 'Monkey365 (review Microsoft 365, Entra and Azure settings)'; Id = 'monkey365'; Kind = 'psmodule' }
            [pscustomobject]@{ Name = 'PersistenceSniper (find what malware set to start automatically)'; Id = 'PersistenceSniper'; Kind = 'psmodule' }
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
            [pscustomobject]@{ Name = 'httpx (check which web servers are live)'; Id = 'projectdiscovery/httpx'; Kind = 'github' }
            [pscustomobject]@{ Name = 'gallery-dl (download images from many sites)'; Id = 'mikf.gallery-dl'; Exact = $true }
        )
    },
    [pscustomobject]@{
        Name = 'Security Testing'
        Apps = @(
            [pscustomobject]@{ Name = 'Burp Suite Community (intercept and test web traffic)'; Id = 'PortSwigger.BurpSuite.Community'; Exact = $true }
            [pscustomobject]@{ Name = 'ZAP (web app scanner)'; Id = 'ZAP.ZAP'; Exact = $true }
            [pscustomobject]@{ Name = 'Nuclei (scan for known vulnerabilities)'; Id = 'projectdiscovery/nuclei'; Kind = 'github' }
            [pscustomobject]@{ Name = 'sqlmap (SQL injection)'; Id = 'sqlmap'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'ffuf (find hidden web pages)'; Id = 'ffuf.ffuf'; Exact = $true }
            [pscustomobject]@{ Name = 'SSLyze (check TLS settings - counterpart to testssl.sh)'; Id = 'sslyze'; Kind = 'uv' }
            [pscustomobject]@{ Name = 'Hashcat (password recovery)'; Id = 'hashcat/hashcat'; Kind = 'github' }
            [pscustomobject]@{ Name = 'Trivy (scan containers and code for vulnerabilities)'; Id = 'AquaSecurity.Trivy'; Exact = $true }
        )
    },
    [pscustomobject]@{
        Name = 'Desktop Bookmarks'
        Apps = @(
            [pscustomobject]@{ Name = 'VirusTotal, abuse.ch and other lookups'; Id = 'Threat Intelligence'; Kind = 'links' }
            [pscustomobject]@{ Name = 'Online sandboxes and scanners'; Id = 'Malware and Phishing Analysis'; Kind = 'links' }
            [pscustomobject]@{ Name = 'MITRE ATT&CK, LOLBAS, Sigma rules'; Id = 'Attack Techniques and Detection'; Kind = 'links' }
            [pscustomobject]@{ Name = 'CVE lookups and known exploited flaws'; Id = 'Vulnerabilities'; Kind = 'links' }
            [pscustomobject]@{ Name = 'Playbooks, guides and ransomware help'; Id = 'Incident Response'; Kind = 'links' }
            [pscustomobject]@{ Name = 'People, domains and geolocation'; Id = 'OSINT'; Kind = 'links' }
            [pscustomobject]@{ Name = 'Hands-on labs and practice cases'; Id = 'Training'; Kind = 'links' }
            [pscustomobject]@{ Name = 'Security news and incident write-ups'; Id = 'News'; Kind = 'links' }
        )
    }
)

# Website shortcuts, one folder per group. The same list is in all three scripts.
$bookmarks = @{
    'Threat Intelligence' = [ordered]@{
        'VirusTotal' = 'https://www.virustotal.com/'
        'AbuseIPDB' = 'https://www.abuseipdb.com/'
        'AlienVault OTX' = 'https://otx.alienvault.com/'
        'MalwareBazaar' = 'https://bazaar.abuse.ch/'
        'ThreatFox' = 'https://threatfox.abuse.ch/'
        'URLhaus' = 'https://urlhaus.abuse.ch/'
        'GreyNoise' = 'https://viz.greynoise.io/'
        'Cisco Talos' = 'https://talosintelligence.com/'
        'Hunt.io' = 'https://hunt.io/'
        'Validin' = 'https://www.validin.com/'
        'ThreatHunt.app' = 'https://threathunt.app/'
    }
    'Malware and Phishing Analysis' = [ordered]@{
        'ANY.RUN' = 'https://app.any.run/'
        'Hybrid Analysis' = 'https://hybrid-analysis.com/'
        'Joe Sandbox' = 'https://www.joesandbox.com/'
        'Triage' = 'https://tria.ge/'
        'urlscan.io' = 'https://urlscan.io/'
        'PhishTank' = 'https://phishtank.org/'
        'CyberChef' = 'https://gchq.github.io/CyberChef/'
        'Unprotect Project' = 'https://unprotect.it/'
    }
    'Attack Techniques and Detection' = [ordered]@{
        'MITRE ATT&CK' = 'https://attack.mitre.org/'
        'MITRE D3FEND' = 'https://d3fend.mitre.org/'
        'LOLBAS' = 'https://lolbas-project.github.io/'
        'GTFOBins' = 'https://gtfobins.org/'
        'LOLDrivers' = 'https://www.loldrivers.io/'
        'Sigma rules' = 'https://github.com/SigmaHQ/sigma'
        'Detection.FYI' = 'https://detection.fyi/'
        'KQL Search' = 'https://www.kqlsearch.com/'
    }
    'Vulnerabilities' = [ordered]@{
        'CISA Known Exploited Vulnerabilities' = 'https://www.cisa.gov/known-exploited-vulnerabilities-catalog'
        'NVD' = 'https://nvd.nist.gov/'
        'CVE.org' = 'https://www.cve.org/'
        'EPSS' = 'https://www.first.org/epss/'
        'Exploit Database' = 'https://www.exploit-db.com/'
    }
    'Incident Response' = [ordered]@{
        'NIST Incident Response' = 'https://csrc.nist.gov/projects/incident-response'
        'NIST Cybersecurity Framework' = 'https://www.nist.gov/cyberframework'
        'CISA StopRansomware' = 'https://www.cisa.gov/stopransomware'
        'No More Ransom' = 'https://www.nomoreransom.org/'
        'ID Ransomware' = 'https://id-ransomware.malwarehunterteam.com/'
        'SANS DFIR posters and cheat sheets' = 'https://www.sans.org/posters/'
        'Awesome Incident Response' = 'https://github.com/meirwah/awesome-incident-response'
        'BlueTeam-Tools' = 'https://github.com/A-poc/BlueTeam-Tools'
    }
    'OSINT' = [ordered]@{
        'OSINT Framework' = 'https://osintframework.com/'
        'Bellingcat Toolkit' = 'https://bellingcat.gitbook.io/toolkit'
        'IntelTechniques' = 'https://inteltechniques.com/tools/'
        'Have I Been Pwned' = 'https://haveibeenpwned.com/'
        'Shodan' = 'https://www.shodan.io/'
        'Censys' = 'https://search.censys.io/'
        'crt.sh certificate search' = 'https://crt.sh/'
        'DNSDumpster' = 'https://dnsdumpster.com/'
        'Wayback Machine' = 'https://web.archive.org/'
        'SunCalc' = 'https://www.suncalc.org/'
    }
    'Training' = [ordered]@{
        'TryHackMe' = 'https://tryhackme.com/'
        'Hack The Box' = 'https://www.hackthebox.com/'
        'CyberDefenders' = 'https://cyberdefenders.org/'
        'LetsDefend' = 'https://letsdefend.io/'
        'KC7' = 'https://kc7cyber.com/'
        'Malware Traffic Analysis' = 'https://www.malware-traffic-analysis.net/'
    }
    'News' = [ordered]@{
        'The DFIR Report' = 'https://thedfirreport.com/'
        'BleepingComputer' = 'https://www.bleepingcomputer.com/'
        'Krebs on Security' = 'https://krebsonsecurity.com/'
        'SANS Internet Storm Center' = 'https://isc.sans.edu/'
        'CISA Advisories' = 'https://www.cisa.gov/news-events/cybersecurity-advisories'
        'The Hacker News' = 'https://thehackernews.com/'
    }
}
$bookmarksDir = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Cyber Bookmarks'

# Tools that aren't in winget are downloaded here.
$toolsDir = Join-Path "$env:LOCALAPPDATA" 'Programs\cyber-tools'

# GitHub repo -> program name and release file. The x64 builds also run on ARM PCs.
# Folder: the tool needs the files released with it, so the whole download is kept in a
# folder of that name. Program is then the program's name inside the download.
$githubTools = @{
    'mandiant/capa'              = @{ Exe = 'capa.exe'; File = '*-windows.zip' }
    'owasp-amass/amass'          = @{ Exe = 'amass.exe'; File = '*_windows_amd64.tar.gz' }
    'projectdiscovery/subfinder' = @{ Exe = 'subfinder.exe'; File = '*_windows_amd64.zip' }
    'sensepost/gowitness'        = @{ Exe = 'gowitness.exe'; File = '*-windows-amd64.exe' }
    'projectdiscovery/httpx'     = @{ Exe = 'httpx.exe'; File = '*_windows_amd64.zip' }
    'projectdiscovery/nuclei'    = @{ Exe = 'nuclei.exe'; File = '*_windows_amd64.zip' }
    'simsong/bulk_extractor'     = @{ Exe = 'bulk_extractor.exe'; File = 'bulk_extractor64.exe' }
    'Yamato-Security/hayabusa'   = @{ Exe = 'hayabusa.exe'; File = '*-win-x64.zip'; Folder = 'hayabusa'; Program = 'hayabusa-*.exe' }
    'WithSecureLabs/chainsaw'    = @{ Exe = 'chainsaw.exe'; File = '*_all_platforms+rules.zip'; Folder = 'chainsaw'; Program = 'chainsaw_x86_64-pc-windows-msvc.exe' }
    'NationalSecurityAgency/ghidra' = @{ Exe = 'ghidraRun.bat'; File = 'ghidra_*.zip'; Folder = 'ghidra'; Program = 'ghidraRun.bat' }
    'gchq/CyberChef'             = @{ Exe = 'CyberChef.html'; File = 'CyberChef_*.zip'; Folder = 'cyberchef'; Program = 'CyberChef_*.html' }
    'hashcat/hashcat'            = @{ Exe = 'hashcat.exe'; File = 'hashcat-*.7z'; Folder = 'hashcat'; Program = 'hashcat.exe' }
    'ufrisk/MemProcFS'           = @{ Exe = 'MemProcFS.exe'; File = '*-win_x64-latest.zip'; Folder = 'memprocfs'; Program = 'MemProcFS.exe' }
    'YARAHQ/yara-forge'          = @{ Exe = 'yara-rules-core.yar'; File = 'yara-forge-rules-core.zip'; Folder = 'yara-forge'; Program = 'yara-rules-core.yar' }
}

# Other modules a PowerShell module needs but doesn't install by itself.
$psModuleExtras = @{
    'Microsoft-Extractor-Suite' = @(
        'ExchangeOnlineManagement', 'Az.Accounts'
        # The parts of Microsoft.Graph it uses. All of Microsoft.Graph is about 40 modules.
        'Microsoft.Graph.Applications'
        'Microsoft.Graph.Authentication'
        'Microsoft.Graph.Groups'
        'Microsoft.Graph.Identity.DirectoryManagement'
        'Microsoft.Graph.Identity.SignIns'
        'Microsoft.Graph.Mail'
        'Microsoft.Graph.Security'
        'Microsoft.Graph.Users'
    )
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

function Expand-ToolFolder($Tool, [string]$Archive, [string]$Unpacked) {
    # Keeps the whole release, replacing the previous version (old rules left behind would
    # still be used).
    $files = Join-Path $Unpacked 'files'
    New-Item -ItemType Directory -Path $files -Force | Out-Null
    if ($Archive -like '*.7z') {
        $sevenZip = "$env:ProgramFiles\7-Zip\7z.exe"
        if (-not (Test-Path $sevenZip)) { Install-WingetApp -Name '7-Zip' -Id '7zip.7zip' -Exact }
        & $sevenZip x $Archive "-o$files" -y | Out-Null
    }
    else {
        & "$env:SystemRoot\System32\tar.exe" -xf $Archive -C $files
    }
    if ($LASTEXITCODE -ne 0) { throw "couldn't unpack $(Split-Path $Archive -Leaf)" }
    $program = Get-ChildItem $files -Recurse -File -Filter $Tool.Program | Select-Object -First 1
    if (-not $program) { throw "$($Tool.Program) isn't in the download" }
    if ($program.Name -ne $Tool.Exe) { Rename-Item $program.FullName $Tool.Exe }

    $folder = Join-Path $toolsDir $Tool.Folder
    if (Test-Path $folder) { Remove-Item $folder -Recurse -Force }
    # The program's own folder becomes the tool's folder, without the version in its name.
    Move-Item $program.DirectoryName $folder
}

function Install-GitHubTool([string]$Repo) {
    $ProgressPreference = 'SilentlyContinue'   # the progress bar makes big downloads very slow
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
        if ($tool.Folder) {
            Expand-ToolFolder $tool $download $unpacked
        }
        elseif ($asset.name -like '*.zip') {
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
        if (-not $tool.Folder) {
            $program = Get-ChildItem $unpacked -Recurse -File -Filter $tool.Exe | Select-Object -First 1
            if (-not $program) { throw "$($tool.Exe) isn't in $($asset.name)" }
            Copy-Item $program.FullName (Join-Path $folder $tool.Exe) -Force
        }
    }
    finally {
        Remove-Item $unpacked -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($tool.Folder) { $folder = Join-Path $toolsDir $tool.Folder }
    switch ($tool.Folder) {
        'ghidra' {
            # Ghidra needs a Java development kit.
            Install-WingetApp -Name 'Java 25 (Temurin JDK)' -Id 'EclipseAdoptium.Temurin.25.JDK' -Exact
            Add-StartMenuShortcut 'Ghidra' (Join-Path $folder $tool.Exe)
        }
        'cyberchef' { Add-StartMenuShortcut 'CyberChef' (Join-Path $folder $tool.Exe) }   # a web page that runs offline
        # Hashcat expects to be run from its own folder.
        'hashcat' { Add-StartMenuShortcut 'Hashcat folder' $folder }
        'memprocfs' {
            # Dokany is the driver that shows the memory capture as a drive.
            Install-WingetApp -Name 'Dokany' -Id 'dokan-dev.Dokany' -Exact
            Add-ToUserPath $folder
        }
        'yara-forge' {
            # Rules, not a program: "yara-forge FILE" scans with them.
            $bin = Join-Path $toolsDir 'bin'
            Set-Content (Join-Path $bin 'yara-forge.cmd') '@yara -w "%~dp0..\yara-forge\yara-rules-core.yar" %*' -Encoding ASCII
            Add-ToUserPath $bin
        }
        default { Add-ToUserPath $folder }
    }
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

function Get-MissingPSModule([string]$Name) {
    $folder = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Modules'
    @($Name) + @($psModuleExtras[$Name]) | Where-Object { $_ -and -not (Test-Path (Join-Path $folder $_)) }
}

function Install-PSModule([string]$Name) {
    if (-not (Get-Command pwsh -ErrorAction SilentlyContinue)) {
        Install-WingetApp -Name 'PowerShell 7' -Id 'Microsoft.PowerShell' -Exact
        Update-SessionPath
    }
    $names = (@($Name) + @($psModuleExtras[$Name]) | Where-Object { $_ } | ForEach-Object { "'$_'" }) -join ', '
    & pwsh -NoProfile -Command "`$ProgressPreference = 'SilentlyContinue'; Install-PSResource -Name $names -Repository PSGallery -Scope CurrentUser -TrustRepository -AcceptLicense"
    # Checked this way because it can print errors about a lookup that didn't matter.
    $missing = @(Get-MissingPSModule $Name)
    if ($missing) { throw "not installed: $($missing -join ', ')" }
    Write-Host "$Name installed for PowerShell 7"
}

function Install-Bookmarks([string]$Group) {
    # Only adds or refreshes the shortcuts listed here; anything else in the folder stays.
    $folder = Join-Path $bookmarksDir $Group
    New-Item -ItemType Directory -Path $folder -Force | Out-Null
    foreach ($link in $bookmarks[$Group].GetEnumerator()) {
        Set-Content -Path (Join-Path $folder "$($link.Key).url") -Value '[InternetShortcut]', "URL=$($link.Value)" -Encoding ASCII
    }
    Write-Host "$($bookmarks[$Group].Count) bookmarks saved to $folder"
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
            'psmodule' { Install-PSModule $App.Id }
            'links' { Install-Bookmarks $App.Id }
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
        'uv' { [bool]((Get-Command uv -ErrorAction SilentlyContinue) -and ((& uv tool list 2>$null) -match "^$(($App.Id -split '[@ \[]')[0]) ")) }
        'github' {
            $tool = $githubTools[$App.Id]
            Test-Path (Join-Path $toolsDir "$(if ($tool.Folder) { $tool.Folder } else { 'bin' })\$($tool.Exe)")
        }
        'psmodule' { -not (Get-MissingPSModule $App.Id) }
        'links' { Test-Path (Join-Path $bookmarksDir $App.Id) }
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
