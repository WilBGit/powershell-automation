<#
.SYNOPSIS
Reports recent warning, error, and critical Windows event log entries.

.DESCRIPTION
Reads selected Windows event logs and emits a bounded JSON report. The script is
read-only: it does not clear, acknowledge, or modify event logs. Logs that are
not available are returned as structured errors so one unavailable log does not
hide events from the others.

.EXAMPLE
pwsh -File ./report-windows-event-log-alerts.ps1 -SinceHours 24 -Top 50

.EXAMPLE
pwsh -File ./report-windows-event-log-alerts.ps1 -LogName Application,System -Level Error,Warning
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 8760)]
    [int]$SinceHours = 24,

    [ValidateNotNullOrEmpty()]
    [string[]]$LogName = @('Application', 'System'),

    [ValidateSet('Critical', 'Error', 'Warning', 'Information')]
    [string[]]$Level = @('Critical', 'Error', 'Warning'),

    [ValidateRange(1, 10000)]
    [int]$Top = 100
)

$ErrorActionPreference = 'Stop'
$levelMap = @{
    Critical = 1
    Error = 2
    Warning = 3
    Information = 4
}
$levels = @($Level | ForEach-Object { $levelMap[$_] })
$startTime = (Get-Date).AddHours(-$SinceHours)
$events = [System.Collections.Generic.List[object]]::new()
$logErrors = [System.Collections.Generic.List[object]]::new()

foreach ($log in $LogName) {
    try {
        $records = @(Get-WinEvent -FilterHashtable @{
            LogName = $log
            StartTime = $startTime
            Level = $levels
        } -ErrorAction Stop)

        foreach ($record in $records) {
            $message = $null
            try {
                $message = $record.Message
            } catch {
                $message = $null
            }

            $events.Add([pscustomobject]@{
                log_name = [string]$record.LogName
                time_created = if ($null -ne $record.TimeCreated) { $record.TimeCreated.ToString('o') } else { $null }
                level = [string]$record.LevelDisplayName
                id = [int]$record.Id
                provider = [string]$record.ProviderName
                message = $message
            })
        }
    } catch {
        $logErrors.Add([pscustomobject]@{
            log_name = $log
            error = $_.Exception.Message
        })
    }
}

$selected = @($events | Sort-Object -Property time_created -Descending | Select-Object -First $Top)
[pscustomobject]@{
    generated_at = (Get-Date).ToString('o')
    since = $startTime.ToString('o')
    since_hours = $SinceHours
    logs = @($LogName)
    levels = @($Level)
    event_count = $selected.Count
    log_errors = @($logErrors)
    events = @($selected)
} | ConvertTo-Json -Depth 5
