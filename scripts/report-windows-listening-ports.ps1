<#
.SYNOPSIS
Reports Windows TCP listening endpoints and their owning processes.

.DESCRIPTION
Reads the Windows TCP listener table and emits a bounded JSON report with local
addresses, ports, address families, and owning process names. The script is
read-only: it does not open, close, or change network connections. It returns a
structured platform error when run outside Windows.

.EXAMPLE
pwsh -File ./report-windows-listening-ports.ps1 -Top 50

.EXAMPLE
pwsh -File ./report-windows-listening-ports.ps1 -LocalPort 443 -ProcessName 'w3wp*'
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 10000)]
    [int]$Top = 100,

    [ValidateNotNullOrEmpty()]
    [string]$LocalAddress = '*',

    [ValidateRange(0, 65535)]
    [int]$LocalPort = 0,

    [ValidateNotNullOrEmpty()]
    [string]$ProcessName = '*'
)

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

if (-not $runningOnWindows) {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        platform = [string]$PSVersionTable.OS
        local_address_filter = $LocalAddress
        local_port_filter = $LocalPort
        process_name_filter = $ProcessName
        error = 'This script requires Windows because it reads the Windows TCP connection table.'
        listener_count = 0
        listeners = @()
    } | ConvertTo-Json -Depth 5
    exit 1
}

try {
    $connections = @(Get-NetTCPConnection -State Listen -ErrorAction Stop | Where-Object {
        ($LocalAddress -eq '*' -or [string]$_.LocalAddress -like $LocalAddress) -and
        ($LocalPort -eq 0 -or [int]$_.LocalPort -eq $LocalPort)
    })

    $rows = foreach ($connection in $connections) {
        $ownerName = $null
        $ownerError = $null
        $processId = [int]$connection.OwningProcess
        if ($processId -gt 0) {
            try {
                $ownerName = [string](Get-Process -Id $processId -ErrorAction Stop).ProcessName
            } catch {
                $ownerError = $_.Exception.Message
            }
        }

        if ($ProcessName -ne '*' -and ($null -eq $ownerName -or $ownerName -notlike $ProcessName)) {
            continue
        }

        [pscustomobject]@{
            local_address = [string]$connection.LocalAddress
            local_port = [int]$connection.LocalPort
            address_family = [string]$connection.AddressFamily
            owning_process_id = if ($processId -gt 0) { $processId } else { $null }
            owning_process_name = $ownerName
            process_lookup_error = $ownerError
        }
    }

    $selected = @($rows |
        Sort-Object -Property local_address, local_port, owning_process_id, owning_process_name |
        Select-Object -First $Top)

    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        local_address_filter = $LocalAddress
        local_port_filter = $LocalPort
        process_name_filter = $ProcessName
        requested_top = $Top
        listener_count = $selected.Count
        listeners = @($selected)
    } | ConvertTo-Json -Depth 5
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        local_address_filter = $LocalAddress
        local_port_filter = $LocalPort
        process_name_filter = $ProcessName
        requested_top = $Top
        listener_count = 0
        listeners = @()
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 5
    exit 1
}
