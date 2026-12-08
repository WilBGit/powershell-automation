<#
.SYNOPSIS
Reports Windows Defender Firewall profile status and logging configuration.

.DESCRIPTION
Reads the Domain, Private, and Public Windows Defender Firewall profiles and
emits a bounded JSON report. The script is read-only: it does not enable,
disable, or modify firewall policy. It returns a structured platform error when
run outside Windows.

.EXAMPLE
pwsh -File ./report-windows-firewall-profile-status.ps1

.EXAMPLE
pwsh -File ./report-windows-firewall-profile-status.ps1 -Profile Public
#>
[CmdletBinding()]
param(
    [ValidateSet('All', 'Domain', 'Private', 'Public')]
    [string]$Profile = 'All',

    [ValidateRange(1, 100)]
    [int]$Top = 10
)

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

if (-not $runningOnWindows) {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        platform = [string]$PSVersionTable.OS
        profile_filter = $Profile
        requested_top = $Top
        error = 'This script requires Windows because it reads Windows Defender Firewall profiles.'
        profile_count = 0
        profiles = @()
    } | ConvertTo-Json -Depth 5
    exit 1
}

function Get-OptionalPropertyValue {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Object,

        [Parameter(Mandatory = $true)]
        [string]$PropertyName
    )

    $property = $Object.PSObject.Properties[$PropertyName]
    if ($null -ne $property) {
        return $property.Value
    }
    return $null
}

try {
    $profiles = @(Get-NetFirewallProfile -ErrorAction Stop |
        Where-Object { $Profile -eq 'All' -or [string]$_.Name -eq $Profile } |
        Sort-Object -Property Name |
        Select-Object -First $Top)

    $rows = foreach ($item in $profiles) {
        $logMaxSize = Get-OptionalPropertyValue -Object $item -PropertyName 'LogMaxSizeKilobytes'
        [pscustomobject]@{
            name = [string](Get-OptionalPropertyValue -Object $item -PropertyName 'Name')
            enabled = [bool](Get-OptionalPropertyValue -Object $item -PropertyName 'Enabled')
            default_inbound_action = [string](Get-OptionalPropertyValue -Object $item -PropertyName 'DefaultInboundAction')
            default_outbound_action = [string](Get-OptionalPropertyValue -Object $item -PropertyName 'DefaultOutboundAction')
            allow_local_firewall_rules = [bool](Get-OptionalPropertyValue -Object $item -PropertyName 'AllowLocalFirewallRules')
            allow_local_ipsec_rules = [bool](Get-OptionalPropertyValue -Object $item -PropertyName 'AllowLocalIPsecRules')
            notification_disabled = [bool](Get-OptionalPropertyValue -Object $item -PropertyName 'DisableInboundNotifications')
            log_file_name = [string](Get-OptionalPropertyValue -Object $item -PropertyName 'LogFileName')
            log_max_size_kb = if ($null -ne $logMaxSize) { [int64]$logMaxSize } else { $null }
            log_allowed = [bool](Get-OptionalPropertyValue -Object $item -PropertyName 'LogAllowed')
            log_blocked = [bool](Get-OptionalPropertyValue -Object $item -PropertyName 'LogBlocked')
        }
    }

    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        profile_filter = $Profile
        requested_top = $Top
        profile_count = $profiles.Count
        profiles = @($rows)
    } | ConvertTo-Json -Depth 5
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        profile_filter = $Profile
        requested_top = $Top
        profile_count = 0
        profiles = @()
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 5
    exit 1
}