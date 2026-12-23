<#
.SYNOPSIS
Reports Windows registry autorun entries without emitting command values.

.DESCRIPTION
Reads common Run and RunOnce registry locations and emits bounded JSON with
value names, metadata, command lengths, and coarse risk indicators. It never
executes, changes, or prints autorun commands. It requires Windows.

.EXAMPLE
pwsh -File ./scripts/report-windows-registry-autoruns.ps1 -Top 100
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 1000)]
    [int]$Top = 200
)

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')
if (-not $runningOnWindows) {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        error = 'This script requires Windows registry provider access.'
        entries = @()
    } | ConvertTo-Json -Depth 5
    exit 1
}

function Get-RiskFlags {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$CommandText
    )

    $lower = $CommandText.ToLowerInvariant()
    $flags = [System.Collections.Generic.List[string]]::new()
    if ($lower -match '\bpowershell(?:\.exe)?\b') { [void]$flags.Add('contains_powershell') }
    if ($lower -match '\bcmd(?:\.exe)?\b') { [void]$flags.Add('contains_cmd') }
    if ($lower -match '\b(?:wscript|cscript|mshta|rundll32)(?:\.exe)?\b') { [void]$flags.Add('contains_script_or_loader') }
    if ($lower -match 'https?://|ftp://') { [void]$flags.Add('contains_url') }
    if ($lower -match '\\(?:windows\\)?temp\\|%temp%|\$env:temp') { [void]$flags.Add('contains_temp_reference') }
    if ($lower -match '%userprofile%|\$env:userprofile|\\users\\') { [void]$flags.Add('contains_user_profile_reference') }
    return @($flags)
}

$locations = @(
    [pscustomobject]@{ Scope = 'LocalMachine'; Path = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run' },
    [pscustomobject]@{ Scope = 'LocalMachine'; Path = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\RunOnce' },
    [pscustomobject]@{ Scope = 'LocalMachine'; Path = 'HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Run' },
    [pscustomobject]@{ Scope = 'LocalMachine'; Path = 'HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\RunOnce' },
    [pscustomobject]@{ Scope = 'CurrentUser'; Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' },
    [pscustomobject]@{ Scope = 'CurrentUser'; Path = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce' }
)

$entries = [System.Collections.Generic.List[object]]::new()
$errors = [System.Collections.Generic.List[string]]::new()
foreach ($location in $locations) {
    try {
        if (-not (Test-Path -LiteralPath $location.Path)) { continue }
        $properties = Get-ItemProperty -LiteralPath $location.Path -ErrorAction Stop
        foreach ($property in $properties.PSObject.Properties) {
            if ($property.Name -like 'PS*' -or $null -eq $property.Value) { continue }
            $commandText = [string]$property.Value
            [void]$entries.Add([pscustomobject]@{
                scope = $location.Scope
                key_path = $location.Path
                value_name = $property.Name
                value_type = $property.Value.GetType().Name
                command_length = $commandText.Length
                risk_flags = @(Get-RiskFlags -CommandText $commandText)
            })
        }
    } catch {
        [void]$errors.Add(('{0}: {1}' -f $location.Path, $_.Exception.Message))
    }
}

$sorted = @($entries | Sort-Object key_path, value_name)
$returned = @($sorted | Select-Object -First $Top)
[pscustomobject]@{
    generated_at = (Get-Date).ToString('o')
    entry_count = $sorted.Count
    returned_count = $returned.Count
    truncated = ($sorted.Count -gt $returned.Count)
    entries = $returned
    errors = @($errors)
    note = 'Read-only metadata inventory. Command values are intentionally omitted; effective startup behavior can also come from services, scheduled tasks, policy, and startup folders.'
} | ConvertTo-Json -Depth 6
if ($errors.Count -gt 0 -and $entries.Count -eq 0) { exit 1 }
