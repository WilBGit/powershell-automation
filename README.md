# PowerShell Automation

Practical PowerShell automation scripts, one useful addition per day.

## Repository rules

* Every script has a focused purpose, safe defaults, documentation, and a usage example.
* `catalog.json` is the duplicate guard. Do not add an idea, title, slug, purpose, file, or content hash already present in the catalog.
* Run `python3 tools/validate_catalog.py` before committing.
* Scripts that change files or system state must support `-WhatIf` or an equivalent dry run.

## Scripts

`rotate-and-compress-logs.ps1` archives files older than a selected age. It defaults to preview mode through PowerShell's `-WhatIf` behavior.

```powershell
pwsh -File ./scripts/rotate-and-compress-logs.ps1 `
  -SourcePath ./sample-logs `
  -ArchivePath ./archive `
  -OlderThanDays 30 `
  -WhatIf
```

`report-process-resource-usage.ps1` reports the processes using the most working-set memory and CPU time without changing system state.

```powershell
pwsh -File ./scripts/report-process-resource-usage.ps1 -Top 10 -MinimumWorkingSetMB 100
```

`report-windows-event-log-alerts.ps1` reads recent warning, error, and critical entries from selected Windows event logs without changing them. Unavailable logs are returned as errors in the JSON report.

```powershell
pwsh -File ./scripts/report-windows-event-log-alerts.ps1 -SinceHours 24 -Top 50
```

`report-windows-service-status.ps1` reports Windows service state, startup mode, and process details without starting, stopping, or modifying services.

```powershell
pwsh -File ./scripts/report-windows-service-status.ps1 -Top 50 -Status Running
```

`report-windows-scheduled-task-status.ps1` reports scheduled task state and recent run details without changing Task Scheduler.

```powershell
pwsh -File ./scripts/report-windows-scheduled-task-status.ps1 -Top 50 -State Running
```

`report-windows-network-adapter-status.ps1` reports Windows adapter state, link details, IP addresses, gateways, and DNS servers without changing network configuration. It returns a platform error outside Windows.

```powershell
pwsh -File ./scripts/report-windows-network-adapter-status.ps1 -Top 50 -Status Up
```

`report-windows-disk-volume-status.ps1` reports Windows volume capacity, free space, file-system details, operational status, and health without changing disks or volumes. It returns a platform error outside Windows.

```powershell
pwsh -File ./scripts/report-windows-disk-volume-status.ps1 -Top 50 -HealthStatus Warning
```

`report-windows-installed-software.ps1` reports installed software from standard Windows uninstall registry locations without uninstalling software or changing registry values. It returns a platform error outside Windows.

```powershell
pwsh -File ./scripts/report-windows-installed-software.ps1 -Top 50 -Name 'PowerShell*' -Publisher 'Microsoft*'
```

`report-windows-firewall-profile-status.ps1` reports Windows Defender Firewall profile state, default traffic actions, local policy settings, and logging configuration without changing firewall policy. It returns a platform error outside Windows.

```powershell
pwsh -File ./scripts/report-windows-firewall-profile-status.ps1 -Profile Public
```

`report-windows-listening-ports.ps1` reports Windows TCP listening addresses, ports, and owning process details without changing network connections. It returns a platform error outside Windows.

```powershell
pwsh -File ./scripts/report-windows-listening-ports.ps1 -Top 50 -LocalPort 443
```

`report-windows-local-account-status.ps1` reports local Windows account state and password policy flags without modifying accounts. It returns a platform error outside Windows.

```powershell
pwsh -File ./scripts/report-windows-local-account-status.ps1 -Top 50 -Status Disabled
```

`report-windows-time-synchronization.ps1` reports the Windows Time service and bounded `w32tm` status and peer queries without changing clock or time configuration. It returns a platform error outside Windows.

```powershell
pwsh -File ./scripts/report-windows-time-synchronization.ps1 -TimeoutSeconds 10
```

`report-windows-system-identity-and-uptime.ps1` reports local Windows computer identity, operating-system build, last boot time, and uptime without changing system state. It returns a platform error outside Windows.

```powershell
pwsh -File ./scripts/report-windows-system-identity-and-uptime.ps1
```

`test-backup-freshness.ps1` checks a completed local backup against age and size limits using PowerShell 7+. It returns 1 for a missing, stale, future-dated or undersized file. It does not test restorability.

```powershell
pwsh -File ./scripts/test-backup-freshness.ps1 -Path ./nightly.bak -MaxAgeHours 26 -MinimumBytes 1024
```

`report-windows-print-queue-status.ps1` reports Windows printer status and pending job counts without changing queues or jobs. It requires PowerShell 7 and the PrintManagement module.

```powershell
pwsh -File ./scripts/report-windows-print-queue-status.ps1 -Name 'Office*' -Top 25
```

`report-windows-pending-reboot.ps1` reads common Windows Update, servicing, and pending-file-rename restart indicators without changing registry state. The markers are informative, not a complete restart diagnosis.

```powershell
pwsh -File ./scripts/report-windows-pending-reboot.ps1
```

`report-windows-bitlocker-status.ps1` reads BitLocker volume status and reports protector types only. It never emits protector IDs or recovery keys and does not change encryption or lock state. Windows and the BitLocker module are required.

```powershell
pwsh -File ./scripts/report-windows-bitlocker-status.ps1 -MountPoint 'C:' -Top 100
```

`report-microsoft-defender-health.ps1` reads selected Defender service, protection, scan-age, and signature-freshness indicators without changing settings or reporting exclusion paths. Windows and the Microsoft Defender PowerShell module are required.

```powershell
pwsh -File ./scripts/report-microsoft-defender-health.ps1
```

`report-windows-smb-security-configuration.ps1` reports selected SMB server and client protocol, signing, encryption, and guest-access settings without changing them. It requires Windows and the SMB PowerShell cmdlets.

```powershell
pwsh -File ./scripts/report-windows-smb-security-configuration.ps1
```

`report-windows-registry-autoruns.ps1` inventories common Run and RunOnce registry values without printing or executing their command values. It reports coarse indicators such as PowerShell, script-host, URL, and temporary-path references and requires Windows.

```powershell
pwsh -File ./scripts/report-windows-registry-autoruns.ps1 -Top 100
```

`report-windows-dns-client-cache.ps1` reports bounded local DNS client cache records without flushing the cache or making DNS requests. It requires Windows and the DnsClient cmdlets.

```powershell
pwsh -File ./scripts/report-windows-dns-client-cache.ps1 -Name '*.example.com' -Type A -Top 50
```

## Catalog

See [`catalog.json`](./catalog.json) for the machine-readable history of scripts, topics, dates, and SHA-256 hashes.
