<#
.SYNOPSIS
Reports common Windows registry indicators that a restart is pending.

.DESCRIPTION
Reads the Component Based Servicing and Windows Update reboot markers and
pending file-rename operations. This is a read-only indicator check, not proof
that a restart is required or that all restart causes were detected. Returns a
platform error when run outside Windows.

.EXAMPLE
pwsh -File ./scripts/report-windows-pending-reboot.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

if (-not $runningOnWindows) {
    [pscustomobject]@{
        ok = $false
        platform = [string]$PSVersionTable.OS
        error = 'This script requires Windows registry access.'
    } | ConvertTo-Json -Depth 4
    exit 2
}

try {
    $cbsPath = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'
    $windowsUpdatePath = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'
    $sessionManagerPath = 'Registry::HKEY_LOCAL_MACHINE\SYSTEM\CurrentControlSet\Control\Session Manager'

    $cbsPending = Test-Path -LiteralPath $cbsPath -PathType Container
    $windowsUpdatePending = Test-Path -LiteralPath $windowsUpdatePath -PathType Container
    $pendingRenameCount = 0
    $sessionManager = Get-ItemProperty -LiteralPath $sessionManagerPath -Name 'PendingFileRenameOperations' -ErrorAction SilentlyContinue
    if ($null -ne $sessionManager) {
        $pendingRenameCount = @(
            $sessionManager.PendingFileRenameOperations |
                Where-Object { $_ -is [string] -and $_.Length -gt 0 }
        ).Count
    }

    $payload = [ordered]@{
        generated_at = (Get-Date).ToString('o')
        ok = $true
        reboot_pending = ($cbsPending -or $windowsUpdatePending -or $pendingRenameCount -gt 0)
        indicators = [ordered]@{
            component_servicing_reboot_pending = $cbsPending
            windows_update_reboot_required = $windowsUpdatePending
            pending_file_rename_operation_count = $pendingRenameCount
        }
        note = 'Registry indicators only; this is not a complete or definitive restart assessment.'
    }
    $payload | ConvertTo-Json -Depth 5
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        ok = $false
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 4
    exit 1
}
