<#
.SYNOPSIS
Reports Windows disk volume health and capacity.

.DESCRIPTION
Reads Windows volumes and emits a bounded JSON report containing file-system,
capacity, free-space, and health details. The script is read-only: it does not
format, mount, dismount, or otherwise modify disks or volumes. It returns a
structured platform error when run outside Windows.

.EXAMPLE
pwsh -File ./report-windows-disk-volume-status.ps1 -Top 50

.EXAMPLE
pwsh -File ./report-windows-disk-volume-status.ps1 -DriveLetter 'C*' -HealthStatus Warning
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 10000)]
    [int]$Top = 100,

    [ValidateNotNullOrEmpty()]
    [string]$DriveLetter = '*',

    [ValidateSet('All', 'Healthy', 'Warning', 'Unhealthy', 'Unknown', 'Other', 'Not Applicable')]
    [string]$HealthStatus = 'All'
)

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

if (-not $runningOnWindows) {
    [pscustomobject]@{
        platform = [string]$PSVersionTable.OS
        drive_letter_filter = $DriveLetter
        health_status_filter = $HealthStatus
        requested_top = $Top
        error = 'This script requires Windows because it reads the Storage volume inventory.'
        volume_count = 0
        volumes = @()
    } | ConvertTo-Json -Depth 5
    exit 1
}

try {
    $volumes = @(Get-Volume -ErrorAction Stop | Where-Object {
        $letter = [string]$_.DriveLetter
        $health = [string]$_.HealthStatus
        ($DriveLetter -eq '*' -or $letter -like $DriveLetter) -and
        ($HealthStatus -eq 'All' -or $health -eq $HealthStatus)
    } | Sort-Object -Property @{Expression = { [string]$_.DriveLetter }}, FileSystemLabel, Path)

    $selected = @($volumes | Select-Object -First $Top | ForEach-Object {
        $sizeBytes = if ($null -ne $_.Size) { [int64]$_.Size } else { $null }
        $remainingBytes = if ($null -ne $_.SizeRemaining) { [int64]$_.SizeRemaining } else { $null }
        $freePercent = if ($null -ne $sizeBytes -and $sizeBytes -gt 0 -and $null -ne $remainingBytes) {
            [math]::Round((100.0 * $remainingBytes / $sizeBytes), 2)
        } else {
            $null
        }

        [pscustomobject]@{
            drive_letter = [string]$_.DriveLetter
            file_system_label = [string]$_.FileSystemLabel
            file_system = [string]$_.FileSystem
            size_bytes = $sizeBytes
            size_gb = if ($null -ne $sizeBytes) { [math]::Round(($sizeBytes / 1GB), 2) } else { $null }
            size_remaining_bytes = $remainingBytes
            free_gb = if ($null -ne $remainingBytes) { [math]::Round(($remainingBytes / 1GB), 2) } else { $null }
            free_percent = $freePercent
            health_status = [string]$_.HealthStatus
            operational_status = @($_.OperationalStatus | ForEach-Object { [string]$_ })
        }
    })

    [pscustomobject]@{
        drive_letter_filter = $DriveLetter
        health_status_filter = $HealthStatus
        requested_top = $Top
        volume_count = $selected.Count
        volumes = $selected
    } | ConvertTo-Json -Depth 6
} catch {
    [pscustomobject]@{
        drive_letter_filter = $DriveLetter
        health_status_filter = $HealthStatus
        requested_top = $Top
        volume_count = 0
        volumes = @()
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 6
    exit 1
}
