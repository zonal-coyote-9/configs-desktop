# Work-machine tools - each line only runs where its files exist, so this profile also
# works on machines without them.
foreach ($module in 'C:\Tools\JITShell\JITShell.psd1', 'C:\Tools\dSMS.Functions\dSMS.Functions.psm1') {
    if (Test-Path $module) { Import-Module $module }
}
if (Test-Path 'C:\CeiseData\Utils\CeiseCommonUtils.ps1') { . 'C:\CeiseData\Utils\CeiseCommonUtils.ps1' }
if (Test-Path 'C:\CeiseData\CeiseData.psd1') { $CeiseData = Import-PowerShellDataFile 'C:\CeiseData\CeiseData.psd1' }
if (Test-Path 'C:\Tools\JITShell') { Set-Location C:\Tools }

# Look and feel shared with Mac/Terminal/.zshrc and Fedora/Terminal/prompt.sh - keep this
# section identical to Mac/Terminal/Microsoft.PowerShell_profile.ps1.

# Prompt: user@host|HH:mm:ss|MM/dd/yy /full/path >   ('#' instead of '>' when elevated)
$script:PromptSymbol = if ($PSVersionTable.PSVersion.Major -lt 6 -or $IsWindows) {
    $identity = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if ($identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { '#' } else { '>' }
}
else {
    if ([Environment]::UserName -eq 'root') { '#' } else { '>' }
}

function prompt {
    $hostName = [Environment]::MachineName.Split('.')[0]
    $location = if ($PWD.Provider.Name -eq 'FileSystem') { $PWD.ProviderPath } else { $PWD.Path }
    "$([Environment]::UserName)@$hostName|$(Get-Date -Format 'HH:mm:ss|MM/dd/yy') $location $script:PromptSymbol "
}

# File listing colours to match ls on Mac and Fedora: bold blue folders, bold cyan links,
# bold green executables, nothing coloured by extension. Needs PowerShell 7.2 or later.
if ($PSStyle) {
    $PSStyle.FileInfo.Directory = "`e[1;34m"
    $PSStyle.FileInfo.SymbolicLink = "`e[1;36m"
    $PSStyle.FileInfo.Executable = "`e[1;32m"
    $PSStyle.FileInfo.Extension.Clear()
}

# Accept Unix-style ls flags, so 'ls -al' and 'ls -la' work: -a shows hidden files, and the
# other letters are ignored because Get-ChildItem always lists in long form. Anything else
# goes straight to Get-ChildItem, so 'ls -Recurse' still works.
Remove-Item Alias:ls -Force -ErrorAction SilentlyContinue
function ls {
    if (-not ($args | Where-Object { "$_" -cmatch '^-[alhFrtS1]+$' })) {
        Get-ChildItem @args
        return
    }
    $showHidden = [bool]($args | Where-Object { "$_" -cmatch '^-[lhFrtS1]*a' })
    $paths = @($args | Where-Object { "$_" -cnotmatch '^-[alhFrtS1]+$' })
    Get-ChildItem -Force:$showHidden @paths
}
function ll { Get-ChildItem -Force @args }
