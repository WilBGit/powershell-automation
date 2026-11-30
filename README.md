# PowerShell Automation

Practical PowerShell automation scripts, one useful addition per day.

## Repository rules

* Every script has a focused purpose, safe defaults, documentation, and a usage example.
* `catalog.json` is the duplicate guard. Do not add an idea, title, slug, purpose, file, or content hash already present in the catalog.
* Run `python3 tools/validate_catalog.py` before committing.
* Scripts that change files or system state must support `-WhatIf` or an equivalent dry run.

## Current script

`rotate-and-compress-logs.ps1` archives files older than a selected age. It defaults to preview mode through PowerShell's `-WhatIf` behavior.

```powershell
pwsh -File ./scripts/rotate-and-compress-logs.ps1 `
  -SourcePath ./sample-logs `
  -ArchivePath ./archive `
  -OlderThanDays 30 `
  -WhatIf
```

## Catalog

See [`catalog.json`](./catalog.json) for the machine-readable history of scripts, topics, dates, and SHA-256 hashes.
