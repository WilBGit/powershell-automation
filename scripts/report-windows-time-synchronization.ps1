<#
.SYNOPSIS
Reports the Windows Time service and Windows time synchronization queries.

.DESCRIPTION
Reads the Windows Time service and bounded output from w32tm.exe status and peer
queries. The script is read-only: it does not resynchronize the clock, change the
service, or modify time configuration. It returns a structured platform error
when run outside Windows.

.EXAMPLE
pwsh -File ./report-windows-time-synchronization.ps1

.EXAMPLE
pwsh -File ./report-windows-time-synchronization.ps1 -TimeoutSeconds 10
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 60)]
    [int]$TimeoutSeconds = 5
)

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

function Invoke-BoundedW32tmQuery {
    param(
        [Parameter(Mandatory)]
        [string[]]$Arguments,

        [Parameter(Mandatory)]
        [int]$TimeoutSeconds
    )

    $startInfo = New-Object System.Diagnostics.ProcessStartInfo
    $startInfo.FileName = 'w32tm.exe'
    $startInfo.Arguments = ($Arguments -join ' ')
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true

    $process = New-Object System.Diagnostics.Process
    try {
        $process.StartInfo = $startInfo
        if (-not $process.Start()) {
            throw 'Could not start w32tm.exe.'
        }

        if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
            try {
                $process.Kill()
            } catch {
                # The process may have exited between WaitForExit and Kill.
            }
            return [pscustomobject]@{
                arguments = $Arguments -join ' '
                exit_code = $null
                timed_out = $true
                lines = @()
                error = "w32tm.exe query exceeded $TimeoutSeconds seconds."
            }
        }

        $stdout = $process.StandardOutput.ReadToEnd()
        $stderr = $process.StandardError.ReadToEnd()
        $lines = @(
            $stdout -split "`r?`n" |
                Where-Object { $_.Trim().Length -gt 0 } |
                ForEach-Object { $_.Trim() }
        )
        $errorText = $stderr.Trim()
        if ([string]::IsNullOrWhiteSpace($errorText) -and $process.ExitCode -ne 0) {
            $errorText = "w32tm.exe exited with code $($process.ExitCode)."
        }

        return [pscustomobject]@{
            arguments = $Arguments -join ' '
            exit_code = $process.ExitCode
            timed_out = $false
            lines = $lines
            error = if ([string]::IsNullOrWhiteSpace($errorText)) { $null } else { $errorText }
        }
    } finally {
        $process.Dispose()
    }
}

function Convert-W32tmLinesToFields {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$Lines
    )

    $fields = [ordered]@{}
    foreach ($line in $Lines) {
        if ($line -match '^\s*([^:]+?)\s*:\s*(.*)$') {
            $fields[$matches[1].Trim()] = $matches[2].Trim()
        }
    }
    return [pscustomobject]$fields
}

if (-not $runningOnWindows) {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        platform = [string]$PSVersionTable.OS
        timeout_seconds = $TimeoutSeconds
        service = $null
        status = $null
        peers = $null
        ok = $false
        error = 'This script requires Windows because it reads the Windows Time service and w32tm.exe.'
    } | ConvertTo-Json -Depth 8
    exit 1
}

try {
    $service = Get-CimInstance -ClassName Win32_Service -Filter "Name = 'W32Time'" -ErrorAction Stop |
        Select-Object -First 1
    if ($null -eq $service) {
        throw 'The Windows Time service (W32Time) was not found.'
    }

    $statusQuery = Invoke-BoundedW32tmQuery -Arguments @('/query', '/status') -TimeoutSeconds $TimeoutSeconds
    $peerQuery = Invoke-BoundedW32tmQuery -Arguments @('/query', '/peers') -TimeoutSeconds $TimeoutSeconds

    $payload = [ordered]@{
        generated_at = (Get-Date).ToString('o')
        timeout_seconds = $TimeoutSeconds
        service = [ordered]@{
            name = [string]$service.Name
            display_name = [string]$service.DisplayName
            state = [string]$service.State
            start_mode = [string]$service.StartMode
            status = [string]$service.Status
            started = [bool]$service.Started
        }
        status = [ordered]@{
            exit_code = $statusQuery.exit_code
            timed_out = $statusQuery.timed_out
            fields = Convert-W32tmLinesToFields -Lines @($statusQuery.lines)
            lines = @($statusQuery.lines)
            error = $statusQuery.error
        }
        peers = [ordered]@{
            exit_code = $peerQuery.exit_code
            timed_out = $peerQuery.timed_out
            fields = Convert-W32tmLinesToFields -Lines @($peerQuery.lines)
            lines = @($peerQuery.lines)
            error = $peerQuery.error
        }
        ok = (
            $service.State -eq 'Running' -and
            $statusQuery.exit_code -eq 0 -and
            $peerQuery.exit_code -eq 0 -and
            -not $statusQuery.timed_out -and
            -not $peerQuery.timed_out
        )
    }

    $payload | ConvertTo-Json -Depth 8
    if (-not $payload.ok) {
        exit 1
    }
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        timeout_seconds = $TimeoutSeconds
        ok = $false
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 8
    exit 1
}
