<#
.SYNOPSIS
Reports the state and recent run details of Windows scheduled tasks.

.DESCRIPTION
Reads the Windows Task Scheduler inventory and emits a bounded JSON report.
The script does not start, stop, enable, disable, or modify scheduled tasks.
It returns a structured platform error when run outside Windows.

.EXAMPLE
pwsh -File ./report-windows-scheduled-task-status.ps1 -Top 50 -State Running

.EXAMPLE
pwsh -File ./report-windows-scheduled-task-status.ps1 -Name 'Backup*' -TaskPath '\Microsoft\*'
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 10000)]
    [int]$Top = 100,

    [ValidateSet('All', 'Ready', 'Running', 'Disabled', 'Queued')]
    [string]$State = 'All',

    [ValidateNotNullOrEmpty()]
    [string]$Name = '*',

    [ValidateNotNullOrEmpty()]
    [string]$TaskPath = '\'
)

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

if (-not $runningOnWindows) {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        platform = [string]$PSVersionTable.OS
        error = 'This script requires Windows because it reads Task Scheduler.'
        task_count = 0
        tasks = @()
    } | ConvertTo-Json -Depth 5
    exit 1
}

try {
    $tasks = @(Get-ScheduledTask -ErrorAction Stop | Where-Object {
        $taskState = [string]$_.State
        ($Name -eq '*' -or $_.TaskName -like $Name) -and
        ($TaskPath -eq '*' -or $_.TaskPath -like $TaskPath) -and
        ($State -eq 'All' -or $taskState -eq $State)
    })
    $selected = @($tasks |
        Sort-Object -Property TaskPath, TaskName |
        Select-Object -First $Top)

    $rows = foreach ($task in $selected) {
        $info = $null
        $infoError = $null
        try {
            $info = Get-ScheduledTaskInfo -TaskName $task.TaskName -TaskPath $task.TaskPath -ErrorAction Stop
        } catch {
            $infoError = $_.Exception.Message
        }

        $lastRunTime = $null
        $nextRunTime = $null
        $lastTaskResult = $null
        $missedRuns = $null
        if ($null -ne $info) {
            if ($null -ne $info.LastRunTime -and $info.LastRunTime -ne [datetime]::MinValue) {
                $lastRunTime = $info.LastRunTime.ToString('o')
            }
            if ($null -ne $info.NextRunTime -and $info.NextRunTime -ne [datetime]::MinValue) {
                $nextRunTime = $info.NextRunTime.ToString('o')
            }
            $lastTaskResult = [int64]$info.LastTaskResult
            $missedRuns = [int]$info.NumberOfMissedRuns
        }

        [pscustomobject]@{
            name = [string]$task.TaskName
            path = [string]$task.TaskPath
            state = [string]$task.State
            author = [string]$task.Author
            last_run_time = $lastRunTime
            next_run_time = $nextRunTime
            last_task_result = $lastTaskResult
            number_of_missed_runs = $missedRuns
            info_error = $infoError
        }
    }

    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        state_filter = $State
        name_filter = $Name
        task_path_filter = $TaskPath
        requested_top = $Top
        task_count = $selected.Count
        tasks = @($rows)
    } | ConvertTo-Json -Depth 5
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        state_filter = $State
        name_filter = $Name
        task_path_filter = $TaskPath
        requested_top = $Top
        task_count = 0
        tasks = @()
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 5
    exit 1
}
