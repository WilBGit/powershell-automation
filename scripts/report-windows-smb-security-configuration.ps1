<#
.SYNOPSIS
Reports selected Windows SMB client and server security settings.

.DESCRIPTION
Reads an allowlist of SMB protocol, signing, encryption, and guest-access
settings and emits bounded JSON. The script does not change SMB configuration.
It requires Windows and the SMB cmdlets provided by Windows.

.EXAMPLE
pwsh -File ./scripts/report-windows-smb-security-configuration.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')
if (-not $runningOnWindows) {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        error = 'This script requires Windows SMB configuration cmdlets.'
        server = $null
        client = $null
    } | ConvertTo-Json -Depth 4
    exit 1
}

function Get-AllowlistedSettings {
    param(
        [Parameter(Mandatory = $true)] [object]$Configuration,
        [Parameter(Mandatory = $true)] [string[]]$Names
    )
    $result = [ordered]@{}
    foreach ($name in $Names) {
        $property = $Configuration.PSObject.Properties[$name]
        if ($null -ne $property) {
            $result[$name] = $property.Value
        }
    }
    return [pscustomobject]$result
}

try {
    $server = Get-SmbServerConfiguration -ErrorAction Stop
    $client = Get-SmbClientConfiguration -ErrorAction Stop
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        server = Get-AllowlistedSettings -Configuration $server -Names @(
            'EnableSMB1Protocol', 'EnableSMB2Protocol', 'EncryptData',
            'RejectUnencryptedAccess', 'RequireSecuritySignature', 'EnableSecuritySignature'
        )
        client = Get-AllowlistedSettings -Configuration $client -Names @(
            'RequireSecuritySignature', 'EnableSecuritySignature',
            'EnableInsecureGuestLogons', 'RequireEncryption'
        )
        note = 'Read-only configuration snapshot; effective policy may also depend on Group Policy and Windows version.'
    } | ConvertTo-Json -Depth 4
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        error = $_.Exception.Message
        server = $null
        client = $null
    } | ConvertTo-Json -Depth 4
    exit 1
}
