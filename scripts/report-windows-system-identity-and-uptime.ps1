<#
.SYNOPSIS
Reports Windows system identity and uptime.

.DESCRIPTION
Reads local Win32_ComputerSystem and Win32_OperatingSystem data and emits a
structured JSON report containing non-secret computer identity, operating-system
build, last boot time, and uptime. The script is read-only: it does not change
system settings or contact remote computers. It returns a structured platform
error when run outside Windows.

.EXAMPLE
pwsh -File ./report-windows-system-identity-and-uptime.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$runningOnWindows = ($env:OS -eq 'Windows_NT') -or ($PSVersionTable.PSEdition -eq 'Desktop')

if (-not $runningOnWindows) {
    [ordered]@{
        generated_at = (Get-Date).ToString('o')
        platform = [string]$PSVersionTable.OS
        ok = $false
        computer = $null
        operating_system = $null
        boot = $null
        error = 'This script requires Windows because it reads Win32_ComputerSystem and Win32_OperatingSystem.'
    } | ConvertTo-Json -Depth 8
    exit 1
}

try {
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
    $operatingSystem = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
    if ($null -eq $computer -or $null -eq $operatingSystem) {
        throw 'Windows computer or operating-system information was not returned.'
    }

    $bootTime = if ($operatingSystem.LastBootUpTime -is [datetime]) {
        [datetime]$operatingSystem.LastBootUpTime
    } else {
        [System.Management.ManagementDateTimeConverter]::ToDateTime([string]$operatingSystem.LastBootUpTime)
    }
    $generatedAt = Get-Date
    $uptime = New-TimeSpan -Start $bootTime -End $generatedAt
    if ($uptime.TotalSeconds -lt 0) {
        throw 'The reported last boot time is in the future.'
    }

    $totalMemory = if ($null -ne $computer.TotalPhysicalMemory) {
        [uint64]$computer.TotalPhysicalMemory
    } else {
        $null
    }

    [ordered]@{
        generated_at = $generatedAt.ToString('o')
        ok = $true
        computer = [ordered]@{
            name = [string]$computer.Name
            domain = [string]$computer.Domain
            manufacturer = [string]$computer.Manufacturer
            model = [string]$computer.Model
            system_type = [string]$computer.SystemType
            total_physical_memory_bytes = $totalMemory
        }
        operating_system = [ordered]@{
            caption = [string]$operatingSystem.Caption
            version = [string]$operatingSystem.Version
            build_number = [string]$operatingSystem.BuildNumber
            architecture = [string]$operatingSystem.OSArchitecture
        }
        boot = [ordered]@{
            last_boot_time = $bootTime.ToString('o')
            uptime_seconds = [math]::Round($uptime.TotalSeconds, 0)
            uptime_days = [math]::Round($uptime.TotalDays, 2)
        }
    } | ConvertTo-Json -Depth 8
} catch {
    [ordered]@{
        generated_at = (Get-Date).ToString('o')
        ok = $false
        computer = $null
        operating_system = $null
        boot = $null
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 8
    exit 1
}
