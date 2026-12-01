<#
.SYNOPSIS
Reports the processes using the most memory and CPU time.

.DESCRIPTION
Reads the current process list and emits a JSON report. The script is read-only,
works with PowerShell's cross-platform Get-Process cmdlet, and does not stop,
start, or modify processes.

.EXAMPLE
pwsh -File ./report-process-resource-usage.ps1 -Top 10 -MinimumWorkingSetMB 100

.EXAMPLE
pwsh -File ./report-process-resource-usage.ps1 -Name 'pwsh*' -Top 5
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 10000)]
    [int]$Top = 20,

    [ValidateRange(0, 1048576)]
    [int]$MinimumWorkingSetMB = 0,

    [string]$Name
)

$ErrorActionPreference = 'Stop'

function Get-OptionalProcessProperty {
    param(
        [Parameter(Mandatory = $true)]
        [System.Diagnostics.Process]$Process,

        [Parameter(Mandatory = $true)]
        [string]$PropertyName
    )

    try {
        return $Process.$PropertyName
    } catch {
        return $null
    }
}

$processes = @(Get-Process)
if ($Name) {
    $processes = @($processes | Where-Object { $_.ProcessName -like $Name })
}

$rows = foreach ($process in $processes) {
    $workingSetMB = [double]$process.WorkingSet64 / 1MB
    if ($workingSetMB -lt $MinimumWorkingSetMB) {
        continue
    }

    $cpuSeconds = Get-OptionalProcessProperty -Process $process -PropertyName 'CPU'
    $path = Get-OptionalProcessProperty -Process $process -PropertyName 'Path'
    $roundedCpuSeconds = $null
    if ($null -ne $cpuSeconds) {
        $roundedCpuSeconds = [math]::Round([double]$cpuSeconds, 2)
    }

    [pscustomobject]@{
        name = $process.ProcessName
        id = [int]$process.Id
        working_set_mb = [math]::Round($workingSetMB, 2)
        cpu_seconds = $roundedCpuSeconds
        path = if ($null -ne $path) { [string]$path } else { $null }
    }
}

$selected = @($rows | Sort-Object -Property working_set_mb -Descending | Select-Object -First $Top)
[pscustomobject]@{
    generated_at = (Get-Date).ToString('o')
    name_filter = if ($Name) { $Name } else { $null }
    minimum_working_set_mb = $MinimumWorkingSetMB
    requested_top = $Top
    process_count = $selected.Count
    processes = @($selected)
} | ConvertTo-Json -Depth 4
