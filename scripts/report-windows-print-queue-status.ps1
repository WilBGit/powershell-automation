<#
.SYNOPSIS
Reports Windows printer queue status and pending job counts.

.DESCRIPTION
Requires PowerShell 7 and the Windows PrintManagement module. Reads printer
queue metadata only. It does not pause, clear, restart, or otherwise change
queues or jobs. Outside Windows it emits a platform error and exits 1.

.EXAMPLE
pwsh -File ./scripts/report-windows-print-queue-status.ps1 -Name 'Office*' -Top 25
#>
#Requires -Version 7.0
[CmdletBinding()]
param(
    [ValidateRange(1, 1000)]
    [int]$Top = 100,

    [ValidateNotNullOrEmpty()]
    [string]$Name = '*'
)

$ErrorActionPreference = 'Stop'

if (-not $IsWindows) {
    [pscustomobject]@{
        name_filter = $Name
        requested_top = $Top
        queue_count = 0
        queues = @()
        error = 'This script requires Windows and the PrintManagement module.'
    } | ConvertTo-Json -Depth 4
    exit 1
}

try {
    $printers = @(Get-Printer -ErrorAction Stop | Where-Object {
        [string]$_.Name -like $Name
    } | Sort-Object -Property Name | Select-Object -First $Top)

    $queues = @($printers | ForEach-Object {
        $jobCount = $null
        if ($null -ne $_.JobCount) {
            $jobCount = [int]$_.JobCount
        }
        [pscustomobject]@{
            name = [string]$_.Name
            computer_name = [string]$_.ComputerName
            printer_type = [string]$_.Type
            status = [string]$_.PrinterStatus
            job_count = $jobCount
            driver_name = [string]$_.DriverName
            port_name = [string]$_.PortName
            shared = [bool]$_.Shared
            published = [bool]$_.Published
        }
    })
    $knownJobCount = [int64]0
    foreach ($queue in $queues) {
        if ($null -ne $queue.job_count) { $knownJobCount += [int64]$queue.job_count }
    }

    [pscustomobject]@{
        name_filter = $Name
        requested_top = $Top
        queue_count = $queues.Count
        reported_pending_jobs = $knownJobCount
        queues = $queues
    } | ConvertTo-Json -Depth 5
} catch {
    [pscustomobject]@{
        name_filter = $Name
        requested_top = $Top
        queue_count = 0
        queues = @()
        error = 'Printer inventory query failed.'
    } | ConvertTo-Json -Depth 4
    exit 1
}
