<#
.SYNOPSIS
Reports installed Windows software from standard uninstall registry locations.

.DESCRIPTION
Reads the standard per-machine and per-user Windows uninstall registry locations
and emits a bounded JSON report. The script is read-only: it does not uninstall,
install, or modify software or registry values. It returns a structured platform
error when run outside Windows.

.EXAMPLE
pwsh -File ./report-windows-installed-software.ps1 -Top 50

.EXAMPLE
pwsh -File ./report-windows-installed-software.ps1 -Name 'PowerShell*' -Publisher 'Microsoft*'
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 10000)]
    [int]$Top = 100,

    [ValidateNotNullOrEmpty()]
    [string]$Name = '*',

    [ValidateNotNullOrEmpty()]
    [string]$Publisher = '*',

    [switch]$IncludeSystemComponents
)

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

if (-not $runningOnWindows) {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        platform = [string]$PSVersionTable.OS
        name_filter = $Name
        publisher_filter = $Publisher
        requested_top = $Top
        include_system_components = [bool]$IncludeSystemComponents
        error = 'This script requires Windows because it reads the uninstall registry locations.'
        software_count = 0
        software = @()
    } | ConvertTo-Json -Depth 5
    exit 1
}

function Get-PropertyValue {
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

$registryPaths = @(
    'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$software = [System.Collections.Generic.List[object]]::new()
$registryErrors = [System.Collections.Generic.List[object]]::new()

foreach ($registryPath in $registryPaths) {
    try {
        $items = @(Get-ItemProperty -Path $registryPath -ErrorAction Stop)
        foreach ($item in $items) {
            $displayName = [string](Get-PropertyValue -Object $item -PropertyName 'DisplayName')
            if ([string]::IsNullOrWhiteSpace($displayName)) {
                continue
            }

            $publisherValue = [string](Get-PropertyValue -Object $item -PropertyName 'Publisher')
            if (($Name -ne '*' -and $displayName -notlike $Name) -or
                ($Publisher -ne '*' -and $publisherValue -notlike $Publisher)) {
                continue
            }

            $systemComponentRaw = Get-PropertyValue -Object $item -PropertyName 'SystemComponent'
            $systemComponent = $null
            if ($null -ne $systemComponentRaw) {
                $systemComponent = [int]$systemComponentRaw
            }
            if (-not $IncludeSystemComponents -and $systemComponent -eq 1) {
                continue
            }

            $estimatedSizeRaw = Get-PropertyValue -Object $item -PropertyName 'EstimatedSize'
            $estimatedSizeMB = $null
            if ($null -ne $estimatedSizeRaw -and [string]$estimatedSizeRaw -match '^\d+$') {
                $estimatedSizeMB = [math]::Round(([double]$estimatedSizeRaw / 1024), 2)
            }

            $registryKey = [string](Get-PropertyValue -Object $item -PropertyName 'PSPath')
            $software.Add([pscustomobject]@{
                name = $displayName
                version = [string](Get-PropertyValue -Object $item -PropertyName 'DisplayVersion')
                publisher = $publisherValue
                install_date = [string](Get-PropertyValue -Object $item -PropertyName 'InstallDate')
                estimated_size_mb = $estimatedSizeMB
                system_component = $systemComponent
                registry_path = $registryKey
            })
        }
    } catch {
        $registryErrors.Add([pscustomobject]@{
            registry_path = $registryPath
            error = $_.Exception.Message
        })
    }
}

$selected = @($software |
    Sort-Object -Property name, version, publisher, install_date, registry_path |
    Select-Object -First $Top)

[pscustomobject]@{
    generated_at = (Get-Date).ToString('o')
    name_filter = $Name
    publisher_filter = $Publisher
    requested_top = $Top
    include_system_components = [bool]$IncludeSystemComponents
    registry_path_count = $registryPaths.Count
    software_count = $selected.Count
    registry_errors = @($registryErrors)
    software = @($selected)
} | ConvertTo-Json -Depth 5
