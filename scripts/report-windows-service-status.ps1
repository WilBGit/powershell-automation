<#
.SYNOPSIS
Reports the state and startup details of Windows services.

.DESCRIPTION
Reads the Windows service inventory through the read-only Win32_Service CIM
class and emits a bounded JSON report. The script does not start, stop, or
modify services. It is intended for Windows PowerShell 7 or newer.

.EXAMPLE
pwsh -File ./report-windows-service-status.ps1 -Top 50 -Status Running

.EXAMPLE
pwsh -File ./report-windows-service-status.ps1 -Name 'SQL*'
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 10000)]
    [int]$Top = 100,

    [ValidateSet('All', 'Running', 'Stopped', 'Paused')]
    [string]$Status = 'All',

    [ValidateNotNullOrEmpty()]
    [string]$Name = '*'
)

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

if (-not $runningOnWindows) {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        platform = [string]$PSVersionTable.OS
        error = 'This script requires Windows because it reads the Win32_Service CIM class.'
        service_count = 0
        services = @()
    } | ConvertTo-Json -Depth 4
    exit 1
}

try {
    $services = @(Get-CimInstance -ClassName Win32_Service -ErrorAction Stop)
    $filtered = @($services | Where-Object {
        ($Name -eq '*' -or $_.Name -like $Name -or $_.DisplayName -like $Name) -and
        ($Status -eq 'All' -or $_.State -eq $Status)
    })
    $selected = @($filtered |
        Sort-Object -Property State, DisplayName, Name |
        Select-Object -First $Top |
        ForEach-Object {
            [pscustomobject]@{
                name = [string]$_.Name
                display_name = [string]$_.DisplayName
                state = [string]$_.State
                start_mode = [string]$_.StartMode
                start_account = [string]$_.StartName
                process_id = if ([int]$_.ProcessId -gt 0) { [int]$_.ProcessId } else { $null }
                path = [string]$_.PathName
            }
        })

    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        status_filter = $Status
        name_filter = $Name
        requested_top = $Top
        service_count = $selected.Count
        services = $selected
    } | ConvertTo-Json -Depth 4
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        status_filter = $Status
        name_filter = $Name
        requested_top = $Top
        service_count = 0
        services = @()
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 4
    exit 1
}