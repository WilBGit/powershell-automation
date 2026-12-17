<#
.SYNOPSIS
Reports Microsoft Defender Antivirus health indicators on Windows.

.DESCRIPTION
Reads a bounded set of scan, protection, service, and signature status fields
through Get-MpComputerStatus. It does not change Defender settings and does not
report exclusion paths, signatures, or other configuration values.

.EXAMPLE
pwsh -File ./scripts/report-microsoft-defender-health.ps1
#>
#Requires -Version 7.0
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') {
    [pscustomobject]@{
        ok = $false
        error = 'This script requires Windows and the Microsoft Defender PowerShell module.'
        status = $null
    } | ConvertTo-Json -Depth 4
    exit 1
}

try {
    $status = Get-MpComputerStatus -ErrorAction Stop
    $fieldNames = @(
        'AMServiceEnabled', 'AntivirusEnabled', 'AntispywareEnabled',
        'RealTimeProtectionEnabled', 'BehaviorMonitorEnabled',
        'IoavProtectionEnabled', 'NISEnabled', 'QuickScanAge', 'FullScanAge',
        'AntivirusSignatureAge', 'AntispywareSignatureAge', 'QuickScanStartTime',
        'FullScanStartTime', 'AntivirusSignatureLastUpdated',
        'AntispywareSignatureLastUpdated'
    )
    $fields = [ordered]@{}
    foreach ($name in $fieldNames) {
        $property = $status.PSObject.Properties[$name]
        $fields[$name] = if ($null -ne $property) { $property.Value } else { $null }
    }

    [pscustomobject]@{
        generated_at = (Get-Date).ToUniversalTime().ToString('o')
        ok = $true
        status = $fields
        values_note = 'Read-only status fields only; Defender exclusion paths and configuration values are not reported.'
    } | ConvertTo-Json -Depth 5
} catch {
    [pscustomobject]@{
        ok = $false
        error = $_.Exception.Message
        status = $null
    } | ConvertTo-Json -Depth 4
    exit 1
}
