<#
.SYNOPSIS
Reports the local Windows DNS client cache.

.DESCRIPTION
Reads bounded DNS client cache records, optionally filtered by record name and
type, and emits JSON. The script never flushes the cache, makes DNS requests,
or changes network configuration. It requires Windows and the DnsClient
PowerShell cmdlets.

.EXAMPLE
pwsh -File ./scripts/report-windows-dns-client-cache.ps1 -Top 50

.EXAMPLE
pwsh -File ./scripts/report-windows-dns-client-cache.ps1 -Name '*.example.com' -Type A
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 10000)]
    [int]$Top = 100,

    [ValidateNotNullOrEmpty()]
    [string]$Name = '*',

    [ValidateNotNullOrEmpty()]
    [string]$Type = '*'
)

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

if (-not $runningOnWindows) {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        name_filter = $Name
        type_filter = $Type
        requested_top = $Top
        cache_entry_count = 0
        matching_count = 0
        returned_count = 0
        truncated = $false
        records = @()
        error = 'This script requires Windows because it reads the Windows DNS client cache.'
    } | ConvertTo-Json -Depth 5
    exit 1
}

function Get-PropertyText {
    param(
        [Parameter(Mandatory = $true)]
        [object]$Item,

        [Parameter(Mandatory = $true)]
        [string[]]$Names
    )

    foreach ($name in $Names) {
        $property = $Item.PSObject.Properties[$name]
        if ($null -ne $property -and $null -ne $property.Value) {
            return [string]$property.Value
        }
    }
    return ''
}

try {
    $cache = @(Get-DnsClientCache -ErrorAction Stop)
    $matching = @(
        $cache |
            Where-Object {
                $recordName = Get-PropertyText -Item $_ -Names @('RecordName', 'Entry')
                $recordType = Get-PropertyText -Item $_ -Names @('RecordType', 'Type')
                ($recordName -like $Name) -and ($Type -eq '*' -or $recordType -eq $Type)
            } |
            Sort-Object -Property @{
                Expression = { Get-PropertyText -Item $_ -Names @('RecordName', 'Entry') }
            }, @{
                Expression = { Get-PropertyText -Item $_ -Names @('RecordType', 'Type') }
            }, Data
    )
    $entries = @($matching | Select-Object -First $Top)
    $rows = foreach ($entry in $entries) {
        $timeToLive = $null
        $ttlProperty = $entry.PSObject.Properties['TimeToLive']
        if ($null -ne $ttlProperty -and $null -ne $ttlProperty.Value) {
            $timeToLive = [int64]$ttlProperty.Value
        }
        [pscustomobject]@{
            record_name = Get-PropertyText -Item $entry -Names @('RecordName', 'Entry')
            record_type = Get-PropertyText -Item $entry -Names @('RecordType', 'Type')
            status = Get-PropertyText -Item $entry -Names @('Status')
            time_to_live_seconds = $timeToLive
            data = Get-PropertyText -Item $entry -Names @('Data')
        }
    }

    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        name_filter = $Name
        type_filter = $Type
        requested_top = $Top
        cache_entry_count = $cache.Count
        matching_count = $matching.Count
        returned_count = @($rows).Count
        truncated = ($matching.Count -gt $Top)
        records = @($rows)
        note = 'Read-only DNS client cache snapshot; records can expire or change after collection.'
    } | ConvertTo-Json -Depth 5
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        name_filter = $Name
        type_filter = $Type
        requested_top = $Top
        cache_entry_count = 0
        matching_count = 0
        returned_count = 0
        truncated = $false
        records = @()
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 5
    exit 1
}