<#
.SYNOPSIS
Reports BitLocker encryption and protection status for Windows volumes.

.DESCRIPTION
Reads volume status through Get-BitLockerVolume and emits bounded JSON. The
script does not change encryption, protectors, or lock state. Protector types
are reported, but protector IDs and recovery keys are never emitted. Requires
Windows PowerShell 7 and the BitLocker module.

.EXAMPLE
pwsh -File ./scripts/report-windows-bitlocker-status.ps1 -MountPoint 'C:'
#>
#Requires -Version 7.0
[CmdletBinding()]
param(
    [ValidateNotNullOrEmpty()]
    [string]$MountPoint = '*',

    [ValidateRange(1, 1000)]
    [int]$Top = 100
)

$ErrorActionPreference = 'Stop'
if (-not $IsWindows) {
    [pscustomobject]@{
        ok = $false
        platform = [string]$PSVersionTable.OS
        mount_point_filter = $MountPoint
        volume_count = 0
        volumes = @()
        error = 'This script requires Windows and the BitLocker PowerShell module.'
    } | ConvertTo-Json -Depth 5
    exit 1
}

try {
    $volumes = @(Get-BitLockerVolume -ErrorAction Stop |
        Where-Object { [string]$_.MountPoint -like $MountPoint } |
        Sort-Object -Property MountPoint |
        Select-Object -First $Top)

    $rows = foreach ($volume in $volumes) {
        $protectorTypes = @($volume.KeyProtector |
            ForEach-Object { [string]$_.KeyProtectorType } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
            Sort-Object -Unique)
        [pscustomobject]@{
            mount_point = [string]$volume.MountPoint
            volume_type = [string]$volume.VolumeType
            volume_status = [string]$volume.VolumeStatus
            protection_status = [string]$volume.ProtectionStatus
            lock_status = [string]$volume.LockStatus
            encryption_percentage = if ($null -ne $volume.EncryptionPercentage) { [double]$volume.EncryptionPercentage } else { $null }
            encryption_method = [string]$volume.EncryptionMethod
            auto_unlock_enabled = if ($null -ne $volume.AutoUnlockEnabled) { [bool]$volume.AutoUnlockEnabled } else { $null }
            key_protector_types = $protectorTypes
        }
    }

    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        mount_point_filter = $MountPoint
        requested_top = $Top
        volume_count = $volumes.Count
        volumes = @($rows)
        values_note = 'Protector IDs and recovery keys are not reported.'
    } | ConvertTo-Json -Depth 5
} catch {
    [pscustomobject]@{
        ok = $false
        mount_point_filter = $MountPoint
        volume_count = 0
        volumes = @()
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 4
    exit 1
}