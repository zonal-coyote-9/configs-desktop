<#
.SYNOPSIS
    Moves day-to-day work to a standard (non-admin) account: creates a separate local admin
    account, checks it really works, and only then removes your everyday account from the local
    Administrators group.

.DESCRIPTION
    Afterwards UAC prompts ask for the admin account's name and password instead of just
    "Yes". This is the Windows counterpart to 06.Separate-Admin-Mac.py and
    06.Separate-Admin-Fedora.sh.
    -Run and -RestoreDefaults must be run from an elevated (Administrator) PowerShell session;
    -Report works from a normal one, so you can check the result from the demoted account.
    Running with no parameters shows this help and changes nothing.

.PARAMETER Run
    Creates (or reuses) the admin account, then removes the everyday account from
    Administrators. Safety checks, in order - any failure stops BEFORE your account is demoted:
      1. you type YES to confirm the plan;
      2. you type the new account's password twice and they must match;
      3. the account must exist, be enabled and be in Administrators;
      4. its password must actually authenticate (checked against the local SAM).
    If the admin account already exists it's reused (checks 3-4 still apply). The new account's
    password is set not to expire - an expired password can't be used at a UAC prompt, which
    would leave you with no working admin. Your current elevated window keeps its rights until
    closed; sign out and back in for the change to take full effect.

.PARAMETER Report
    Changes nothing. Shows whether the everyday account is in Administrators, and whether a
    separate enabled admin account exists.

.PARAMETER RestoreDefaults
    Adds -DemoteUser back to Administrators. Run it from the admin account (right-click
    PowerShell > Run as administrator, and enter the admin account's credentials). The admin
    account is left in place - deleting accounts isn't offered.

.PARAMETER NewAdmin
    Name of the local admin account to create or reuse (implies -Run when no mode is given).
    Without it you're asked.

.PARAMETER DemoteUser
    The everyday account to remove from (or, with -RestoreDefaults, add back to)
    Administrators: a local name, or DOMAIN\name. Default: the user signed in at the console -
    even if this elevated window was started with another account's credentials.

.EXAMPLE
    .\06.Separate-Admin-Windows.ps1 -Report

.EXAMPLE
    .\06.Separate-Admin-Windows.ps1 -NewAdmin localadmin
    Creates 'localadmin' as an administrator and makes the signed-in user a standard user.

.EXAMPLE
    .\06.Separate-Admin-Windows.ps1 -RestoreDefaults -DemoteUser alice
    Run from the admin account: makes 'alice' an administrator again.
#>

[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$Run,
    [switch]$Report,
    [switch]$RestoreDefaults,
    [string]$NewAdmin,
    [string]$DemoteUser
)

#region Setup

if ($PSBoundParameters.Count -eq 0) {
    Get-Help $PSCommandPath -Detailed
    exit 0
}

if (([int]$Run.IsPresent + [int]$Report.IsPresent + [int]$RestoreDefaults.IsPresent) -gt 1) {
    Write-Error "-Run, -Report and -RestoreDefaults can't be combined - pick one."
    exit 1
}
if ($NewAdmin -and -not ($Report -or $RestoreDefaults)) { $Run = $true }
if (-not ($Run -or $Report -or $RestoreDefaults)) {
    Write-Host "Nothing to do - pass -Run, -Report or -RestoreDefaults. Run with -? for help." -ForegroundColor Yellow
    exit 0
}
if ($RestoreDefaults -and -not $DemoteUser) {
    Write-Error "-RestoreDefaults needs -DemoteUser NAME (the everyday account to make an admin again)."
    exit 1
}

$isElevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $Report -and -not $isElevated) {
    Write-Error "This must be run as Administrator. Re-launch PowerShell elevated."
    exit 1
}

$adminsSid = "S-1-5-32-544"   # BUILTIN\Administrators, whatever it's called in this language

# Default to the user signed in at the console - if this elevated window was started with
# another account's credentials, $env:USERNAME would be that admin account, not you.
$demoteAccount = if ($DemoteUser) {
    if ($DemoteUser.Contains('\')) { $DemoteUser } else { "$env:COMPUTERNAME\$DemoteUser" }
} else {
    $console = (Get-CimInstance Win32_ComputerSystem).UserName
    if ($console) { $console } else { "$env:USERDOMAIN\$env:USERNAME" }
}
$demoteSid = try {
    (New-Object Security.Principal.NTAccount($demoteAccount)).Translate([Security.Principal.SecurityIdentifier]).Value
} catch { $null }
if (-not $demoteSid) {
    Write-Error "Couldn't find the account '$demoteAccount' - pass -DemoteUser NAME (or DOMAIN\NAME)."
    exit 1
}

# Direct members of Administrators, by SID via ADSI - Get-LocalGroupMember throws on
# Entra ID / orphaned members.
function Get-AdminMemberSids {
    $groupName = (Get-LocalGroup -SID $adminsSid).Name
    $group = [ADSI]"WinNT://./$groupName,group"
    @($group.Invoke("Members")) | ForEach-Object {
        $bytes = $_.GetType().InvokeMember("objectSid", "GetProperty", $null, $_, $null)
        (New-Object Security.Principal.SecurityIdentifier($bytes, 0)).Value
    }
}
function Test-IsAdmin($Sid) { (Get-AdminMemberSids) -contains $Sid }
function Test-LocalPassword($Name, [securestring]$Password) {
    Add-Type -AssemblyName System.DirectoryServices.AccountManagement
    $ctx = New-Object System.DirectoryServices.AccountManagement.PrincipalContext('Machine')
    try { $ctx.ValidateCredentials($Name, [Net.NetworkCredential]::new('', $Password).Password) }
    finally { $ctx.Dispose() }
}

$results = [System.Collections.Generic.List[object]]::new()
function Log($Action, $Status) {
    $results.Add([pscustomobject]@{ Category = "SeparateAdmin"; Action = $Action; Status = $Status })
    Write-Host "[SeparateAdmin] $Action -> $Status"
}

$reportResults = [System.Collections.Generic.List[object]]::new()
function Add-ReportRow($Setting, $Expected, $Found) {
    $status = if ("$Expected" -eq "$Found") { "OK" } else { "MISMATCH" }
    $reportResults.Add([pscustomobject]@{ Category = "SeparateAdmin"; Setting = $Setting; Expected = $Expected; Found = $Found; Status = $status })
}

#endregion

#region Report
if ($Report) {
    $adminSids = Get-AdminMemberSids
    Add-ReportRow "'$demoteAccount' is an administrator" "False" ($adminSids -contains $demoteSid)
    if ($NewAdmin) {
        $u = Get-LocalUser -Name $NewAdmin -ErrorAction SilentlyContinue
        Add-ReportRow "Separate admin account '$NewAdmin'" "True" ([bool]($u -and $u.Enabled -and ($adminSids -contains $u.SID.Value)))
    } else {
        $others = @(Get-LocalUser | Where-Object { $_.Enabled -and ($adminSids -contains $_.SID.Value) -and $_.SID.Value -ne $demoteSid }).Name
        $label = if ($others) { $others -join ', ' } else { 'none' }
        Add-ReportRow "Separate enabled admin account exists ($label)" "True" ([bool]$others)
    }
}
#endregion

#region Restore
if ($RestoreDefaults) {
    if (Test-IsAdmin $demoteSid) {
        Log "'$demoteAccount' admin rights" "Already an administrator - nothing to do"
    } else {
        Add-LocalGroupMember -SID $adminsSid -Member $demoteSid
        $status = if (Test-IsAdmin $demoteSid) { "Restored (sign out and back in to pick it up)" } else { "FAILED - check Computer Management > Local Users and Groups" }
        Log "'$demoteAccount' admin rights" $status
    }
    Log "Admin account" "Left in place - deleting accounts isn't offered; remove it in Settings > Accounts if you no longer need it"
}
#endregion

#region Separate (see the -Run help for the safety checks and their order)
if ($Run) {
    $name = if ($NewAdmin) { $NewAdmin } else { (Read-Host "Name for the new admin account (e.g. localadmin)").Trim() }
    $existing = Get-LocalUser -Name $name -ErrorAction SilentlyContinue

    if ($name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]{0,19}$') {
        Log "Separate" "Skipped - '$name' isn't a valid local account name (letters, digits, . _ -, max 20 characters)"
    }
    elseif ($existing -and $existing.SID.Value -eq $demoteSid) {
        Log "Separate" "Skipped - the new admin account can't be the account being demoted"
    }
    else {
        Write-Host ""
        Write-Host "This will $(if ($existing) {'reuse'} else {'create'}) the admin account '$name', then remove '$demoteAccount' from Administrators." -ForegroundColor Yellow
        Write-Host "Afterwards '$demoteAccount' can't approve UAC prompts on its own - you'll enter '$name' and its password instead." -ForegroundColor Yellow
        $ok = (Read-Host "Type YES to continue") -ceq "YES"
        if (-not $ok) { Log "Separate" "Cancelled - nothing changed" }

        if ($ok -and -not $existing) {
            $pw1 = Read-Host "Password for '$name'" -AsSecureString
            $pw2 = Read-Host "Type it again" -AsSecureString
            if ([Net.NetworkCredential]::new('', $pw1).Password -cne [Net.NetworkCredential]::new('', $pw2).Password) {
                Log "Separate" "Stopped - the passwords didn't match; nothing created, '$demoteAccount' left unchanged"
                $ok = $false
            } else {
                try {
                    New-LocalUser -Name $name -Password $pw1 -FullName "Administrator" -Description "Separate admin account (06.Separate-Admin-Windows.ps1)" -PasswordNeverExpires -ErrorAction Stop | Out-Null
                    Add-LocalGroupMember -SID $adminsSid -Member $name -ErrorAction Stop
                    Log "Admin account '$name'" "Created"
                } catch {
                    Log "Separate" "Stopped - couldn't create '$name' ($($_.Exception.Message)); '$demoteAccount' left unchanged"
                    $ok = $false
                }
            }
        } elseif ($ok) {
            Log "Admin account '$name'" "Already exists - reusing it"
            $pw1 = Read-Host "Password for '$name' (to confirm it works)" -AsSecureString
        }

        if ($ok) {
            $user = Get-LocalUser -Name $name -ErrorAction SilentlyContinue
            if (-not ($user -and $user.Enabled -and (Test-IsAdmin $user.SID.Value))) {
                Log "Separate" "Stopped - '$name' isn't an enabled administrator; '$demoteAccount' left unchanged"
            } elseif (-not (Test-LocalPassword $name $pw1)) {
                Log "Separate" "Stopped - the password for '$name' didn't authenticate; '$demoteAccount' left unchanged. Reset it in Computer Management > Local Users and Groups"
            } elseif (-not (Test-IsAdmin $demoteSid)) {
                Log "'$demoteAccount' admin rights" "Not a direct member of Administrators - nothing to remove. If it still gets admin rights, they come from a group (e.g. a domain group) in Administrators"
            } else {
                Remove-LocalGroupMember -SID $adminsSid -Member $demoteSid
                $status = if (Test-IsAdmin $demoteSid) { "FAILED - still an administrator" } else { "Removed - now a standard user; sign out and back in to finish, and use '$name' at UAC prompts" }
                Log "'$demoteAccount' admin rights" $status
            }
        }
    }
}
#endregion

#region Summary
if ($Report) {
    Write-Host "`n=== Report: Expected vs Found ===" -ForegroundColor Cyan
    $reportResults | Format-Table Category, Setting, Expected, Found, Status -AutoSize
    $mismatches = $reportResults | Where-Object Status -eq "MISMATCH"
    if ($mismatches) {
        Write-Host "$(@($mismatches).Count) setting(s) do not match:" -ForegroundColor Yellow
        foreach ($m in $mismatches) {
            Write-Host " - $($m.Setting): expected '$($m.Expected)', found '$($m.Found)'" -ForegroundColor Red
        }
    } else {
        Write-Host "The everyday account is a standard user and a separate admin account exists." -ForegroundColor Green
    }
    Write-Host "Only direct membership is checked - a group in Administrators (e.g. a domain group) can still give the account admin rights." -ForegroundColor DarkGray
} elseif ($results.Count -gt 0) {
    Write-Host "`n=== Summary ===" -ForegroundColor Cyan
    $results | Format-Table -AutoSize
}
#endregion
