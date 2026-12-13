<#
.SYNOPSIS
Checks a local backup file against an age limit and a minimum byte count.

.DESCRIPTION
Requires PowerShell 7 or later. Reads only file metadata, not the backup contents.
Use a literal path to a completed backup on a local filesystem. A passing check
is not proof of restorability. The age limit is inclusive and measured in UTC.
Exit codes: 0 within limits, 1 missing or outside limits, 2 inspection failed.

.EXAMPLE
pwsh -File ./scripts/test-backup-freshness.ps1 -Path ./nightly.bak -MaxAgeHours 26 -MinimumBytes 1024
#>
#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [string]$Path,

    [ValidateRange(1, 87600)]
    [int]$MaxAgeHours = 24,

    [ValidateRange(1, [long]::MaxValue)]
    [long]$MinimumBytes = 1
)

$ErrorActionPreference = 'Stop'
$report = [ordered]@{
    max_age_hours = $MaxAgeHours
    minimum_bytes = $MinimumBytes
    last_write_utc = $null
    age_seconds = $null
    size_bytes = $null
    findings = @()
}
$code = 0
try {
    if ($PWD.Provider.Name -ne 'FileSystem' -or $Path -match '^[\\/]{2}') {
        throw 'Expected a local filesystem path.'
    }
    $absolute = [IO.Path]::GetFullPath($Path, $PWD.ProviderPath)
    $item = Get-Item -LiteralPath $absolute -Force
    if ($item -isnot [IO.FileInfo] -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Expected a file, not a directory or link.'
    }

    $age = [DateTime]::UtcNow - $item.LastWriteTimeUtc
    $report.last_write_utc = $item.LastWriteTimeUtc.ToString('o')
    $report.age_seconds = [Math]::Round($age.TotalSeconds, 3)
    $report.size_bytes = $item.Length
    if ($age -lt [TimeSpan]::Zero) {
        $report.findings += 'future_timestamp'
    } elseif ($age -gt [TimeSpan]::FromHours($MaxAgeHours)) {
        $report.findings += 'stale'
    }
    if ($item.Length -lt $MinimumBytes) {
        $report.findings += 'too_small'
    }
    if ($report.findings.Count -gt 0) { $code = 1 }
} catch [System.Management.Automation.ItemNotFoundException] {
    $report.findings += 'missing'
    $code = 1
} catch {
    $report.findings += 'inspection_failed'
    $code = 2
}
$report | ConvertTo-Json -Depth 3
exit $code
