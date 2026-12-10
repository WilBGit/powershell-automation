<#
.SYNOPSIS
Reports the status and password policy flags of local Windows accounts.

.DESCRIPTION
Reads the local accounts exposed by the Win32_UserAccount CIM class and emits a
bounded JSON report. The script is read-only: it does not create, disable,
modify, or remove accounts. It returns a structured platform error when run
outside Windows.

.EXAMPLE
pwsh -File ./report-windows-local-account-status.ps1 -Top 50

.EXAMPLE
pwsh -File ./report-windows-local-account-status.ps1 -Status Disabled -Name 'svc*'
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 10000)]
    [int]$Top = 100,

    [ValidateSet('All', 'Enabled', 'Disabled')]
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
        status_filter = $Status
        name_filter = $Name
        requested_top = $Top
        error = 'This script requires Windows because it reads the Win32_UserAccount CIM class.'
        account_count = 0
        accounts = @()
    } | ConvertTo-Json -Depth 5
    exit 1
}

try {
    $accounts = @(Get-CimInstance -ClassName Win32_UserAccount -Filter 'LocalAccount = TRUE' -ErrorAction Stop |
        Where-Object {
            $accountName = [string]$_.Name
            $fullName = [string]$_.FullName
            $disabled = [bool]$_.Disabled
            ($Name -eq '*' -or $accountName -like $Name -or $fullName -like $Name) -and
            ($Status -eq 'All' -or ($Status -eq 'Disabled' -and $disabled) -or ($Status -eq 'Enabled' -and -not $disabled))
        } |
        Sort-Object -Property Domain, Name |
        Select-Object -First $Top)

    $rows = foreach ($account in $accounts) {
        [pscustomobject]@{
            domain = [string]$account.Domain
            name = [string]$account.Name
            full_name = [string]$account.FullName
            description = [string]$account.Description
            sid = [string]$account.SID
            status = if ([bool]$account.Disabled) { 'Disabled' } else { 'Enabled' }
            disabled = [bool]$account.Disabled
            locked_out = [bool]$account.Lockout
            password_required = [bool]$account.PasswordRequired
            password_changeable = [bool]$account.PasswordChangeable
            password_expires = [bool]$account.PasswordExpires
        }
    }

    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        status_filter = $Status
        name_filter = $Name
        requested_top = $Top
        account_count = $accounts.Count
        accounts = @($rows)
    } | ConvertTo-Json -Depth 5
} catch {
    [pscustomobject]@{
        generated_at = (Get-Date).ToString('o')
        status_filter = $Status
        name_filter = $Name
        requested_top = $Top
        account_count = 0
        accounts = @()
        error = $_.Exception.Message
    } | ConvertTo-Json -Depth 5
    exit 1
}
