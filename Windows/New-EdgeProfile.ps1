<#
.SYNOPSIS
    Creates a set of named Microsoft Edge profiles.

.DESCRIPTION
    Launches Edge once per profile name with its own profile directory, which creates the
    profile. Running with no parameters shows this help and changes nothing.

.PARAMETER Run
    Create the default profiles: Personal, School, ADM-CCE, ADM-TPM, ADM-Nativemode.

.PARAMETER Profiles
    Create these profiles instead of the defaults.

.PARAMETER Report
    Show which of the profiles (the defaults, or -Profiles) already exist, without opening
    Edge or creating anything.

.EXAMPLE
    .\New-EdgeProfile.ps1 -Run

.EXAMPLE
    .\New-EdgeProfile.ps1 -Profiles Work, Banking

.EXAMPLE
    .\New-EdgeProfile.ps1 -Report
#>

# No positional values: otherwise a mistyped switch such as --report would be taken as a name.
[CmdletBinding(PositionalBinding = $false)]
param (
    [switch]$Run,
    $Profiles = ("Personal","School","ADM-CCE","ADM-TPM","ADM-Nativemode"),
    [switch]$Report
)

if (-not ($Run -or $Report -or $PSBoundParameters.ContainsKey('Profiles'))) {
    Get-Help $PSCommandPath -Detailed
    exit 0
}

if ($Report) {
    # Edge keeps each profile in its own folder under User Data, named by --profile-directory.
    $userData = "$env:LOCALAPPDATA\Microsoft\Edge\User Data"
    $rows = foreach ($Profile in $Profiles) {
        $exists = Test-Path -LiteralPath (Join-Path $userData "profile-$Profile")
        [pscustomobject]@{
            Profile  = $Profile
            Expected = 'exists'
            Found    = if ($exists) { 'exists' } else { 'missing' }
            Status   = if ($exists) { 'OK' } else { 'MISMATCH' }
        }
    }
    $rows | Format-Table -AutoSize
    $missing = @($rows | Where-Object Status -eq 'MISMATCH')
    if ($missing.Count) {
        Write-Host "$($missing.Count) profile(s) would be created: $($missing.Profile -join ', ')" -ForegroundColor Yellow
    } else {
        Write-Host 'Every profile already exists.' -ForegroundColor Green
    }
    exit 0
}

Foreach ($Profile in $Profiles) {
	Write-Host "Creating profile: $Profile"
	$profilePath = "profile-" + $Profile
	$proc = Start-Process -FilePath "C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe" -ArgumentList "--profile-directory=$profilePath --no-first-run --no-default-browser-check --flag-switches-begin --flag-switches-end --site-per-process" -passThru

	Write-Output "Profile $Profile created, go to edge://settings/profiles"
}

