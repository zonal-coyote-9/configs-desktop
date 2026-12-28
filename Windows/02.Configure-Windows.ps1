<#
.SYNOPSIS
    First-run preference tweaks for Windows - the counterpart to 02.Configure-Mac.py.

.DESCRIPTION
    Applies per-user settings: 24-hour time, always showing file extensions in File
    Explorer, and the terminal look shared with the Mac and Fedora setups - the PowerShell
    profile from Terminal\ (prompt, ls colours) and the One Half Dark colour scheme in
    Windows Terminal. It also checks that Edge searches with DuckDuckGo and has its
    developer tools available, and tells you if not (Windows doesn't let a script set
    Edge's search engine on a personal PC). Run after 01.Setup-Windows.ps1, as your normal user (no elevation
    needed - everything here is per-user). Safe to re-run.

    An existing PowerShell profile or Terminal settings file is backed up as .bak before
    it's changed. The Terminal step needs PowerShell 7 and Terminal to have been opened once.

    Optionally moves Desktop, Documents and Downloads into a cloud storage folder so they
    sync - the same layout as 02.Configure-Mac.py --cloudstorage (Downloads goes inside
    Documents). Running with no parameters shows this help and changes nothing.

.PARAMETER Run
    Apply the settings, asking about cloud storage unless -CloudStorage is given.

.PARAMETER CloudStorage
    Move Desktop/Documents/Downloads into this provider's sync folder: 'Proton Drive',
    'iCloud Drive', or 'None' to skip. Case and spacing don't matter. If omitted, you're
    asked. The provider's app must already be installed, signed in and syncing.

.PARAMETER Report
    Compare every setting with what this script would set, without changing anything.
    Folder redirection is only checked when -CloudStorage is given too.

.EXAMPLE
    .\02.Configure-Windows.ps1 -Run
    Applies the settings and asks whether to move folders into cloud storage.

.EXAMPLE
    .\02.Configure-Windows.ps1 -CloudStorage 'Proton Drive'
    Applies the settings and moves the folders into Proton Drive without asking.

.EXAMPLE
    .\02.Configure-Windows.ps1 -Report -CloudStorage 'Proton Drive'
    Shows which settings, and which folders, would change - changes nothing.
#>

# No positional values: otherwise a mistyped switch such as --report would be taken as a name.
[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$Run,
    [string]$CloudStorage,
    [switch]$Report
)

if (-not ($Run -or $Report -or $PSBoundParameters.ContainsKey('CloudStorage'))) {
    Get-Help $PSCommandPath -Detailed
    exit 0
}

#region Cloud storage folder redirection
# Same providers, layout and rules as Mac/02.Configure-Mac.py, so the cloud folders look the
# same from every machine (Downloads goes inside Documents, as it did in earlier versions, so
# existing cloud folders stay put). Id is each folder's Windows known-folder GUID.
$CloudProviders = 'Proton Drive', 'iCloud Drive'
$Redirections = @(
    [pscustomobject]@{ Name = 'Desktop'; Id = 'B4BFCC3A-DB2C-424C-B029-7FE99A87C641'; CloudPath = 'Desktop' }
    [pscustomobject]@{ Name = 'Documents'; Id = 'FDD39AD0-238F-46AF-ADB4-6C85480369C7'; CloudPath = 'Documents' }
    [pscustomobject]@{ Name = 'Downloads'; Id = '374DE290-123F-4565-9164-39C4925E467B'; CloudPath = 'Documents\Downloads' }
)

function ConvertTo-CloudProvider([string]$Value) {
    # Loose match, like the Mac script: 'Proton Drive', 'protondrive', 'proton', 'icloud', 'none'...
    $key = ($Value -replace '[\s-]', '').ToLowerInvariant()
    if ($key -in 'none', 'skip', 'no') { return $null }
    foreach ($provider in $CloudProviders) {
        $name = ($provider -replace '\s', '').ToLowerInvariant()
        if ($key -eq $name -or $key -eq ($name -replace 'drive$', '')) { return $provider }
    }
    throw "Unknown cloud storage '$Value' - use 'Proton Drive', 'iCloud Drive' or 'None'."
}

function Read-CloudProvider {
    while ($true) {
        Write-Host ''
        Write-Host 'Redirect Desktop/Documents/Downloads into cloud storage?'
        Write-Host '  0) None - leave the folders where they are'
        for ($i = 0; $i -lt $CloudProviders.Count; $i++) { Write-Host "  $($i + 1)) $($CloudProviders[$i])" }
        $choice = (Read-Host 'Choice [0]').Trim()
        if (-not $choice -or $choice -eq '0') { return $null }
        if ($choice -match '^\d+$' -and [int]$choice -ge 1 -and [int]$choice -le $CloudProviders.Count) {
            return $CloudProviders[[int]$choice - 1]
        }
        Write-Warning "Invalid selection: '$choice'."
    }
}

function Find-CloudRoot([string]$Provider) {
    # Sync apps register their folders with Windows, so this only finds a folder that's
    # really being synced for you - not one left behind by an app that's gone.
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $keyPattern = switch ($Provider) {
        'Proton Drive' { '^ProtonDrive!' }
        'iCloud Drive' { '^iCloud' }
    }
    $roots = foreach ($key in Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\SyncRootManager' -ErrorAction SilentlyContinue) {
        if ($key.PSChildName -notmatch $keyPattern) { continue }
        $path = (Get-ItemProperty (Join-Path $key.PSPath 'UserSyncRoots') -ErrorAction SilentlyContinue).$sid
        if ($path -and (Test-Path -LiteralPath $path -PathType Container)) {
            [pscustomobject]@{ Key = $key.PSChildName; Path = $path }
        }
    }
    # Prefer Proton Drive's "My files" over its "Other computers" backups.
    $best = $roots | Sort-Object {
        if ($_.Path -match '\\My files$') { 0 }
        elseif ($_.Path -match '\\Other computers\\') { 2 }
        else { 1 }
    } | Select-Object -First 1
    if ($best) { return $best.Path }
    if ($Provider -eq 'iCloud Drive' -and (Test-Path "$env:USERPROFILE\iCloudDrive" -PathType Container)) {
        return "$env:USERPROFILE\iCloudDrive"
    }
    return $null
}

Add-Type -Namespace ConfigsDesktop -Name KnownFolders -MemberDefinition @'
[DllImport("shell32.dll")]
public static extern int SHGetKnownFolderPath(ref Guid rfid, uint dwFlags, IntPtr hToken, [MarshalAs(UnmanagedType.LPWStr)] out string ppszPath);
[DllImport("shell32.dll")]
public static extern int SHSetKnownFolderPath(ref Guid rfid, uint dwFlags, IntPtr hToken, [MarshalAs(UnmanagedType.LPWStr)] string pszPath);
'@

function Move-KnownFolder($Folder, [string]$CloudRoot) {
    $guid = [Guid]$Folder.Id
    $current = $null
    if ([ConfigsDesktop.KnownFolders]::SHGetKnownFolderPath([ref]$guid, 0, [IntPtr]::Zero, [ref]$current) -ne 0 -or -not $current) {
        Write-Warning "Couldn't find where $($Folder.Name) is now - skipping it."
        return
    }
    $target = Join-Path $CloudRoot $Folder.CloudPath

    if ($current.TrimEnd('\') -ieq $target.TrimEnd('\')) {
        Write-Host "$($Folder.Name) is already in $target, skipping" -ForegroundColor Yellow
        return
    }
    # Like the Mac script skipping a folder that's already a link: never pull files out of
    # somewhere else they were deliberately put (such as another provider's sync folder).
    $default = Join-Path $env:USERPROFILE $Folder.Name
    if ($current.TrimEnd('\') -ine $default) {
        Write-Warning "$($Folder.Name) is already redirected to $current - skipping. To move it, first use Restore Default on the folder's Properties > Location tab, then re-run."
        return
    }

    New-Item -ItemType Directory -Path $target -Force | Out-Null
    $notMoved = 0
    if (Test-Path -LiteralPath $current) {
        # desktop.ini only sets the folder's icon and name, and the hidden 'My Music'-style
        # links in Documents are Windows' own compatibility shortcuts - both stay behind.
        $items = @(Get-ChildItem -LiteralPath $current -Force | Where-Object {
            $_.Name -ne 'desktop.ini' -and
            -not (($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -and ($_.Attributes -band [IO.FileAttributes]::System))
        })
        Write-Host "Moving $($items.Count) item(s) from $current to $target"
        foreach ($item in $items) {
            $destination = Join-Path $target $item.Name
            if (Test-Path -LiteralPath $destination) {
                Write-Warning "Skipping $($item.Name): already exists at $destination"
                $notMoved++
                continue
            }
            try { Move-Item -LiteralPath $item.FullName -Destination $destination -ErrorAction Stop }
            catch { Write-Warning "Couldn't move $($item.Name): $($_.Exception.Message)"; $notMoved++ }
        }
    }
    if ($notMoved) {
        # Pointing Windows at the cloud copy now would hide these files from you.
        Write-Warning "$($Folder.Name) left where it is: $notMoved item(s) couldn't be moved (see above)."
        return
    }

    $result = [ConfigsDesktop.KnownFolders]::SHSetKnownFolderPath([ref]$guid, 0, [IntPtr]::Zero, $target)
    if ($result -ne 0) {
        Write-Warning ("Couldn't point {0} at {1} (error 0x{2:X8})." -f $Folder.Name, $target, $result)
        return
    }
    Write-Host "$($Folder.Name) now lives in $target" -ForegroundColor Green
}

function Set-CloudFolders([string]$Provider) {
    if (-not $Provider) {
        Write-Host 'Folder redirection: skipped' -ForegroundColor Yellow
        return
    }
    $cloudRoot = Find-CloudRoot $Provider
    if (-not $cloudRoot) {
        # Moving files into a folder the sync app isn't watching would strand them locally
        # under a misleading name, so wait for the real thing.
        Write-Warning "Folder redirection: $Provider's sync folder wasn't found - install $Provider, sign in and let it finish setting up, then re-run with -CloudStorage '$Provider'."
        return
    }
    Write-Host "Folder redirection: $Provider at $cloudRoot" -ForegroundColor Cyan
    foreach ($folder in $Redirections) { Move-KnownFolder $folder $cloudRoot }
    Write-Host 'Sign out and back in so every app picks up the new folder locations.' -ForegroundColor Yellow
}
#endregion

# Asked up front, before the slower steps, so the rest runs unattended.
try {
    $cloudProvider = if ($PSBoundParameters.ContainsKey('CloudStorage')) { ConvertTo-CloudProvider $CloudStorage }
                     elseif ($Report) { $null }
                     else { Read-CloudProvider }
}
catch {
    Write-Error $_.Exception.Message
    exit 1
}

#region Edge search engine and developer tools
# Edge's DefaultSearchProvider policies only apply on PCs joined to a domain or enrolled in
# device management, and Edge resets its settings file if a script edits it - so on a
# personal PC the search engine can't be set from here. These only check, and remind.
function Get-EdgeSearchEngine {
    $prefs = Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data\Default\Preferences'
    if (-not (Test-Path $prefs)) { return '(Edge not opened yet)' }
    try {
        $data = (Get-Content $prefs -Raw | ConvertFrom-Json).default_search_provider_data.template_url_data
    } catch { return '(could not read)' }
    if ($data.short_name) { $data.short_name } else { 'Bing (Edge default)' }
}

function Get-EdgeDevToolsState {
    # DeveloperToolsAvailability: 0/1 or unset = available, 2 = blocked by policy.
    $value = (Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' -Name DeveloperToolsAvailability -ErrorAction SilentlyContinue).DeveloperToolsAvailability
    if ($value -eq 2) { 'blocked by policy' } else { 'available' }
}

function Show-EdgeSettings {
    $engine = Get-EdgeSearchEngine
    if ($engine -like '*DuckDuckGo*') {
        Write-Host 'Edge already searches with DuckDuckGo.' -ForegroundColor Green
    } else {
        Write-Host "Edge searches with $engine - switch to DuckDuckGo yourself at edge://settings/search > 'Search engine used in the address bar'." -ForegroundColor Yellow
    }
    if ((Get-EdgeDevToolsState) -eq 'available') {
        Write-Host 'Edge developer tools available (F12).' -ForegroundColor Green
    } else {
        Write-Warning 'Edge developer tools are blocked by the DeveloperToolsAvailability policy - remove it from HKLM:\SOFTWARE\Policies\Microsoft\Edge (needs Administrator).'
    }
}
#endregion

#region Report (read-only - compares each setting with what this script would set)
if ($Report) {
    $reportResults = [System.Collections.Generic.List[object]]::new()
    function Add-ReportRow($Category, $Setting, $Expected, $Found, $Ok = $null) {
        if ($null -eq $Ok) { $Ok = "$Expected" -eq "$Found" }
        $reportResults.Add([pscustomobject]@{
            Category = $Category; Setting = $Setting; Expected = $Expected; Found = $Found
            Status   = if ($Ok) { 'OK' } else { 'MISMATCH' }
        })
    }
    function Get-RegValue($Path, $Name) {
        $value = (Get-ItemProperty -Path $Path -Name $Name -ErrorAction SilentlyContinue).$Name
        if ($null -eq $value) { '(not set)' } else { "$value" }
    }

    $international = 'HKCU:\Control Panel\International'
    foreach ($setting in @(@('sShortTime', 'HH:mm'), @('sTimeFormat', 'HH:mm:ss'), @('iTime', '1'), @('iTLZero', '1'))) {
        Add-ReportRow '24-hour time' $setting[0] $setting[1] (Get-RegValue $international $setting[0])
    }
    Add-ReportRow 'File Explorer' 'HideFileExt (show extensions)' '0' (Get-RegValue 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'HideFileExt')

    if ($cloudProvider) {
        $cloudRoot = Find-CloudRoot $cloudProvider
        if (-not $cloudRoot) {
            Add-ReportRow 'Cloud storage' "$cloudProvider sync folder" 'found' 'not found - install, sign in and sync first'
        } else {
            foreach ($folder in $Redirections) {
                $guid = [Guid]$folder.Id
                $current = $null
                [void][ConfigsDesktop.KnownFolders]::SHGetKnownFolderPath([ref]$guid, 0, [IntPtr]::Zero, [ref]$current)
                $target = Join-Path $cloudRoot $folder.CloudPath
                Add-ReportRow 'Cloud storage' $folder.Name $target $current ("$current".TrimEnd('\') -ieq $target.TrimEnd('\'))
            }
        }
    } else {
        Write-Host 'Folder redirection not checked - add -CloudStorage NAME to compare it too.' -ForegroundColor Yellow
    }

    $engine = Get-EdgeSearchEngine
    Add-ReportRow 'Edge' 'Search engine (set by hand: edge://settings/search)' 'DuckDuckGo' $engine ($engine -like '*DuckDuckGo*')
    Add-ReportRow 'Edge' 'Developer tools' 'available' (Get-EdgeDevToolsState)

    # Same destinations as Install-PowerShellProfile.
    $source = Join-Path $PSScriptRoot 'Terminal\Microsoft.PowerShell_profile.ps1'
    $documents = [Environment]::GetFolderPath('MyDocuments')
    foreach ($folder in 'PowerShell', 'WindowsPowerShell') {
        $destination = Join-Path $documents "$folder\Microsoft.PowerShell_profile.ps1"
        $state = if (-not (Test-Path $destination)) { 'missing' }
                 elseif (-not (Test-Path $source)) { 'repo copy not found' }
                 elseif ((Get-FileHash $destination).Hash -eq (Get-FileHash $source).Hash) { 'same as repo' }
                 else { 'different' }
        Add-ReportRow 'PowerShell profile' $destination 'same as repo' $state
    }

    $settingsFile = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
    if (-not (Test-Path $settingsFile)) {
        Add-ReportRow 'Windows Terminal' 'settings.json' 'found' 'missing - open Windows Terminal once'
    } elseif ($PSVersionTable.PSVersion.Major -lt 7) {
        Add-ReportRow 'Windows Terminal' 'Colour scheme and font' 'checked' 'not checked - run the report from PowerShell 7 (pwsh)'
    } else {
        $defaults = (Get-Content $settingsFile -Raw | ConvertFrom-Json).profiles.defaults
        Add-ReportRow 'Windows Terminal' 'Default colour scheme' 'One Half Dark' $(if ($defaults.colorScheme) { $defaults.colorScheme } else { '(not set)' })
        Add-ReportRow 'Windows Terminal' 'Default font' 'Cascadia Mono 12' $(if ($defaults.font.face) { "$($defaults.font.face) $($defaults.font.size)" } else { '(not set)' })
    }

    Write-Host "`n=== Report: Expected vs Found ===" -ForegroundColor Cyan
    $reportResults | Format-Table Category, Setting, Expected, Found, Status -AutoSize
    $mismatches = @($reportResults | Where-Object Status -eq 'MISMATCH')
    if ($mismatches.Count) {
        foreach ($m in $mismatches) { Write-Host " - [$($m.Category)] $($m.Setting): expected '$($m.Expected)', found '$($m.Found)'" -ForegroundColor Red }
        Write-Host "$($mismatches.Count) setting(s) would change." -ForegroundColor Yellow
    } else {
        Write-Host 'Every setting already matches.' -ForegroundColor Green
    }
    exit 0
}
#endregion

function Set-24HourTime {
    # Per-user regional format settings (Settings > Time & language > Language & region >
    # Regional format). The taskbar clock uses sShortTime. Takes effect after sign-out.
    $international = 'HKCU:\Control Panel\International'
    Set-ItemProperty -Path $international -Name 'sShortTime' -Value 'HH:mm'
    Set-ItemProperty -Path $international -Name 'sTimeFormat' -Value 'HH:mm:ss'
    Set-ItemProperty -Path $international -Name 'iTime' -Value '1'
    Set-ItemProperty -Path $international -Name 'iTLZero' -Value '1'
    Write-Host '24-hour time enabled (sign out and back in to apply everywhere).' -ForegroundColor Green
}

function Set-ExplorerDefaults {
    # Always show file extensions, same as the Mac setup's AppleShowAllExtensions - also
    # keeps 'invoice.pdf.exe'-style names from hiding their real type.
    $advanced = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Set-ItemProperty -Path $advanced -Name 'HideFileExt' -Value 0 -Type DWord
    Write-Host 'File extensions shown in File Explorer (restart Explorer or sign out to apply).' -ForegroundColor Green
}

function Install-PowerShellProfile {
    # Same prompt and listing colours as Mac/Terminal/.zshrc and Fedora/Terminal/prompt.sh.
    # Installed for both PowerShell 7 and Windows PowerShell 5.1.
    $source = Join-Path $PSScriptRoot 'Terminal\Microsoft.PowerShell_profile.ps1'
    if (-not (Test-Path $source)) {
        Write-Warning "PowerShell profile not found at $source - clone the whole repository to install it."
        return
    }
    $documents = [Environment]::GetFolderPath('MyDocuments')
    foreach ($folder in 'PowerShell', 'WindowsPowerShell') {
        $destination = Join-Path $documents "$folder\Microsoft.PowerShell_profile.ps1"
        New-Item -ItemType Directory -Path (Split-Path $destination) -Force | Out-Null
        if ((Test-Path $destination) -and (Get-FileHash $destination).Hash -ne (Get-FileHash $source).Hash) {
            Copy-Item $destination "$destination.bak" -Force
            Write-Host "Backed up your existing profile to $destination.bak" -ForegroundColor Yellow
        }
        Copy-Item $source $destination -Force
        Write-Host "Installed $destination" -ForegroundColor Green
    }
}

function Set-TerminalScheme {
    # One Half Dark is built into Windows Terminal; Mac/02.Configure-Mac.py and
    # Fedora/Terminal/One Half Dark.palette use the same colours. Only the default colour
    # scheme and font are changed - the rest of your settings stay as they are.
    if ($PSVersionTable.PSVersion.Major -lt 7) {
        # Windows PowerShell 5.1 can't read the comments Terminal puts in settings.json.
        Write-Warning 'Terminal colour scheme not set - re-run this script from PowerShell 7 (pwsh) to apply it.'
        return
    }
    $settingsFile = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json'
    if (-not (Test-Path $settingsFile)) {
        Write-Warning 'Windows Terminal settings not found - open Windows Terminal once, then re-run this script.'
        return
    }

    $settings = Get-Content $settingsFile -Raw | ConvertFrom-Json
    # Very old settings files have 'profiles' as a plain list instead of { defaults, list }.
    if ($settings.profiles -is [array]) {
        $settings.profiles = [pscustomobject]@{ defaults = [pscustomobject]@{}; list = $settings.profiles }
    }
    if ($null -eq $settings.profiles.defaults) {
        $settings.profiles | Add-Member -NotePropertyName defaults -NotePropertyValue ([pscustomobject]@{}) -Force
    }
    $defaults = $settings.profiles.defaults
    $defaults | Add-Member -NotePropertyName colorScheme -NotePropertyValue 'One Half Dark' -Force
    $defaults | Add-Member -NotePropertyName font -NotePropertyValue ([pscustomobject]@{ face = 'Cascadia Mono'; size = 12 }) -Force

    Copy-Item $settingsFile "$settingsFile.bak" -Force
    $settings | ConvertTo-Json -Depth 32 | Set-Content $settingsFile -Encoding utf8NoBOM
    Write-Host "Windows Terminal set to One Half Dark with Cascadia Mono (previous settings saved as settings.json.bak)." -ForegroundColor Green
}

Set-24HourTime
Set-ExplorerDefaults
# Before the profile install, so the profile lands in Documents' new location.
Set-CloudFolders $cloudProvider
Install-PowerShellProfile
Set-TerminalScheme
Show-EdgeSettings
