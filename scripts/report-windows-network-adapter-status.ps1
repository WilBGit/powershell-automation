<#
.SYNOPSIS
Reports Windows network adapter status and IP configuration.

.DESCRIPTION
Reads selected Windows network adapters and their IP configuration and emits a
bounded JSON report. The script is read-only: it does not enable, disable, or
reconfigure adapters. It returns a structured platform error when run outside
Windows.

.EXAMPLE
pwsh -File ./report-windows-network-adapter-status.ps1 -Top 50 -Status Up

.EXAMPLE
pwsh -File ./report-windows-network-adapter-status.ps1 -Name 'Wi-Fi*'
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 10000)]
    [int]$Top = 100,

    [ValidateSet('All', 'Up', 'Down', 'Disabled', 'Unknown', 'Not Present')]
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
        name_filter = $Name
        status_filter = $Status
        requested_top = $Top
        error = 'This script requires Windows because it reads NetAdapter and NetIPConfiguration.'
        adapter_count = 0
        adapters = @()
    } | ConvertTo-Json -Depth 5
    exit 1
}

function Get-PropertyValues {
    param(
        [Parameter(Mandatory = $false)]
        [object[]]$Items,

        [Parameter(Mandatory = $true)]
        [string]$PropertyName
    )

    foreach ($item in @($Items)) {
        if ($null -eq $item) {
            continue
        }
        $property = $item.PSObject.Properties[$PropertyName]
        if ($null -eq $property) {
            continue
        }
        foreach ($value in @($property.Value)) {
            if ($null -ne $value) {
                $value
            }
        }
    }
}

function Get-StringValues {
    param(
        [Parameter(Mandatory = $false)]
        [object[]]$Values
    )

    foreach ($value in @($Values)) {
        if ($null -eq $value) {
            continue
        }
        $text = ([string]$value).Trim()
        if (-not [string]::IsNullOrWhiteSpace($text)) {
            $text
        }
    }
}

try {
    $adapters = @(Get-NetAdapter -Name $Name -ErrorAction Stop | Where-Object {
        $Status -eq 'All' -or [string]$_.Status -eq $Status
    } | Sort-Object -Property Name, InterfaceIndex | Select-Object -First $Top)

    $rows = foreach ($adapter in $adapters) {
        $ipConfiguration = $null
        $ipConfigurationError = $null
        try {
            $ipConfiguration = Get-NetIPConfiguration -InterfaceIndex ([int]$adapter.InterfaceIndex) -ErrorAction Stop
        } catch {
            $ipConfigurationError = $_.Exception.Message
        }

        $ipv4Addresses = @()
        $ipv6Addresses = @()
        $defaultGateways = @()
        $dnsServers = @()
        if ($null -ne $ipConfiguration) {
            $ipv4Addresses = @(Get-StringValues -Values (Get-PropertyValues -Items @($ipConfiguration.IPv4Address) -PropertyName 'IPv4Address'))
            $ipv6Addresses = @(Get-StringValues -Values (Get-PropertyValues -Items @($ipConfiguration.IPv6Address) -PropertyName 'IPv6Address'))
            $defaultGateways = @(Get-StringValues -Values (Get-PropertyValues -Items @($ipConfiguration.IPv4DefaultGateway, $ipConfiguration.IPv6DefaultGateway) -PropertyName 'NextHop'))
            $dnsServers = @(Get-StringValues -Values (Get-PropertyValues -Items @($ipConfiguration.DnsServer) -PropertyName 'ServerAddresses'))
        }

        [pscustomobject]@{
            name = [string]$adapter.Name
            interface_index = [int]$adapter.InterfaceIndex
            description = [string]$adapter.InterfaceDescription
            status = [string]$adapter.Status
            link_speed = [string]$adapter.LinkSpeed
            mac_address = [string]$adapter.MacAddress
            ipv4_addresses = @($ipv4Addresses)
            ipv6_addresses = @($ipv6Addresses)
            default_gateways = @($defaultGateways)
            dns_servers = @($dnsServers)
            ip_configuration_error = $ipConfigurationError
        }
    }

    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        name_filter = $Name
        status_filter = $Status
        requested_top = $Top
        adapter_count = $adapters.Count
        adapters = @($rows)
    } | ConvertTo-Json -Depth 6
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        name_filter = $Name
        status_filter = $Status
        requested_top = $Top
        adapter_count = 0
        adapters = @()
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 6
    exit 1
}
