# User Guide
## PostgreSQL Backup & Restore Tool v2.3

---

## Table of Contents

1. [Getting Started](#getting-started)
2. [Main Menu](#main-menu)
3. [Backup Operations](#backup-operations)
4. [Restore Operations](#restore-operations)
5. [Interactive Database Selection](#interactive-database-selection)
6. [Advanced Features](#advanced-features)
7. [Automation](#automation)
8. [Monitoring and Logs](#monitoring-and-logs)
9. [Best Practices](#best-practices)
10. [Common Workflows](#common-workflows)

---

## Getting Started

### Launching the Tool

**Method 1: Double-click** `run.bat` in Windows Explorer.

**Method 2: Command line**
```batch
cd C:\PostgresBackupTool
run.bat
```

**Method 3: Administrator mode** (if you encounter permission issues)
```batch
RunAsAdmin.bat
```

**Method 4: PowerShell direct**
```powershell
cd C:\PostgresBackupTool
PowerShell.exe -NoProfile -ExecutionPolicy Bypass -File "Restore-PostgresDatabases.ps1"
```

Note: Always use `-File` when launching directly from PowerShell. Using `-Command "& '...'"` prevents `using module` from resolving relative paths correctly.

### Startup Sequence

The tool runs through these checks on every launch:

1. **DependencyManager** verifies `psql`, `pg_dump`, and `pg_restore` are available. If they are missing it offers guided installation.
2. **ConfigurationManager** reads `config.json` and reports the active settings.
3. **Connection test** verifies the configured PostgreSQL server is reachable.
4. **Main menu** appears.

If any check fails, read the error on screen. The tool pauses before exiting so you can see the message even when launched via `run.bat`.

### If the Terminal Closes with an Error

v2.3 batch files display the exit code and pause:

```
----------------------------------------
PowerShell exited with error code: 1
----------------------------------------
Press any key to continue . . .
```

Scroll up to read the full error. Common causes: a `.psm1` file is missing from the Modules folder, or `config.json` has invalid JSON.

---

## Main Menu

```
========================================
Main Menu
========================================

  1. Restore Databases (from backup files)
  2. Backup Databases (to backup files)
  3. Exit

Your choice (1/2/3):
```

| Option | Action |
|--------|--------|
| **1** | Restore databases from backup files in `BackupPath` |
| **2** | Backup databases from the connected PostgreSQL server |
| **3** | Exit the tool |

---

## Backup Operations

### How Backup Works

1. The tool lists all user databases from the connected server.
2. You select which databases to back up.
3. `pg_dump` creates a backup file for each database.
4. When `TempRestorePath` is empty (the default), files are written directly to `BackupDestinationPath`. No intermediate copy is made.
5. A `.metadata.json` sidecar file is created alongside each backup.

### Step-by-Step

#### Step 1: Select Backup

From the main menu type `2` and press Enter.

#### Step 2: View and Select Databases

```
========================================
Select Databases to Backup
========================================
[ ]  1. production_db                    250.75 MB [Owner: postgres, Encoding: UTF8]
[ ]  2. development_db                    45.23 MB [Owner: postgres, Encoding: UTF8]
[ ]  3. testing_db                        12.50 MB [Owner: appuser, Encoding: UTF8]

Options:
  Enter numbers (e.g., 1,2,5 or 1-5): Select specific databases
  A: Select all databases
  N: Clear selection
  C: Continue

Your choice:
```

See [Interactive Database Selection](#interactive-database-selection) for the full selection syntax.

#### Step 3: Confirm

```
========================================
FINAL CONFIRMATION
========================================

The following databases will be backed up:

  * production_db (250.75 MB)
  * testing_db (12.50 MB)

Total: 2 database(s)

Proceed with backup? (Y/N):
```

#### Step 4: Backup Runs

```
========================================
Backing Up: production_db
========================================
Database size: 250.75 MB  Tables: 45  Owner: postgres  Encoding: UTF8
Write path: C:\PostgresBackupTool\BackupsDestination\production_db-20260301-140000.backup

[OK] Backup completed successfully
Duration: 00:04:22
File size: 68.20 MB
Compression ratio: 27.2%

[OK] Database 'production_db' backed up successfully!
```

#### Step 5: Summary

```
========================================
         BACKUP SUMMARY
========================================
Successful: 2
Total duration: 00:05:33
Backups saved to: C:\PostgresBackupTool\BackupsDestination
========================================
```

### Backup File Naming

**With timestamps** (`IncludeTimestampInBackup: true`, the default):
```
production_db-20260301-140000.backup
production_db-20260301-140000.backup.metadata.json
```

**Without timestamps** (`IncludeTimestampInBackup: false`):
```
production_db.backup
production_db.backup.metadata.json
```

### Backup Formats

| Format | `config.json` value | File type | Best for |
|--------|---------------------|-----------|----------|
| Custom (default) | `"custom"` | Single `.backup` file | Most databases |
| TAR | `"tar"` | Single `.tar` file | When tar compatibility is needed |
| Directory | `"directory"` | Folder of files | Databases over 100 GB |
| Plain SQL | `"plain"` | `.sql` text file | Human-readable, version control |

---

## Restore Operations

### How Restore Works

1. The tool scans `BackupPath` for backup files.
2. You select which backup files to restore.
3. Optionally rename any database before restoring.
4. `pg_restore` (or `psql` for plain SQL) recreates each database.
5. When `TempRestorePath` is empty (the default), `pg_restore` reads the backup file directly from its source. No copy is made.
6. Post-restore operations (ANALYZE, VACUUM, REINDEX) run if configured.

**Warning**: Restoring drops existing databases with the same names. This is permanent.

### Step-by-Step

#### Step 1: Select Restore

From the main menu type `1` and press Enter.

#### Step 2: View and Select Backup Files

```
=== Scanning for Backup Files ===
Backup path: C:\PostgresBackupTool\BackupsDestination
Found 3 backup file(s)

========================================
Select Databases to Restore
========================================
[ ]  1. production_db-20260301-140000    68.20 MB
[ ]  2. production_db-20260228-020000    67.80 MB
[ ]  3. testing_db-20260301-140000        8.50 MB

Options:
  Enter numbers (e.g., 1,2,5 or 1-5): Select specific databases
  A: Select all databases
  R: Rename a database
  C: Continue

Your choice:
```

The display name includes the timestamp from the filename. When restored, the timestamp is stripped: `production_db-20260301-140000` restores into a database named `production_db`.

#### Step 3: Rename (Optional)

Press `R` to rename a database before restoring:

```
Your choice: R

Enter database number to rename (or 'C' to cancel): 1
Current name: production_db-20260301-140000
Target database name (without timestamp): production_db
Enter new name (or press Enter to keep current): production_restored

[OK] Database will be restored as: production_restored
```

#### Step 4: Continue and Confirm

Press `C` then `Y` to confirm.

```
========================================
FINAL CONFIRMATION
========================================

The following databases will be restored:

  * production_db-20260301-140000 (68.20 MB)
    -> Will be restored as: production_db
  * testing_db-20260301-140000 (8.50 MB)
    -> Will be restored as: testing_db

Total: 2 database(s)

WARNING: Existing databases with the same names will be DROPPED!

Proceed with restoration? (Y/N):
```

#### Step 5: Restore Runs

```
========================================
Restoring: production_db
========================================
Detected backup format: custom

=== Validating Backup File ===
[OK] Backup file exists (68.20 MB)
[OK] Backup format verified (pg_restore -l passed)

=== Disk Space Check ===
Available space: 450.00 GB
Required space:  0.30 GB (includes 10 GB safety buffer)
[OK] Disk space check passed

TempRestorePath not set - restoring directly from: C:\...\production_db-20260301-140000.backup

=== Restoring Database: production_db ===
[OK] Restore completed
Duration: 00:03:15

=== Post-Restore Operations ===
[OK] ANALYZE completed

Restored database info:
  Size:     248.50 MB
  Tables:   45
  Owner:    postgres
  Encoding: UTF8

[OK] Database 'production_db' restored successfully as 'production_db'!
```

### Post-Restore Operations

Configure which maintenance operations run after each restore:

```json
{
  "AnalyzeAfterRestore": true,
  "VacuumAfterRestore":  false,
  "ReindexAfterRestore": false
}
```

| Operation | Default | Duration | When to enable |
|-----------|---------|----------|---------------|
| ANALYZE | Enabled | Seconds to minutes | Always - keeps query planner statistics current |
| VACUUM | Disabled | Minutes to hours | After restoring to a heavily-modified database |
| REINDEX | Disabled | Very slow | After major-version upgrade or suspected index corruption |

---

## Interactive Database Selection

### Selection Syntax

| Input | Selects |
|-------|---------|
| `1` | Database #1 |
| `1,3,5` | Databases #1, #3, and #5 |
| `1-5` | Databases #1 through #5 |
| `1-3,7,10-12` | Combined ranges and individuals |
| `A` | All databases |
| `N` | Clear the current selection |
| `R` | Rename a database (restore mode only) |
| `C` | Continue with the current selection |

### Multi-Step Selection

Selections are cumulative. You can build your selection over multiple inputs:

```
Your choice: 1-3
Selected 3 database(s)

Your choice: 7
Selected 4 database(s)

Your choice: 10-12
Selected 7 database(s)

Your choice: C
```

### Clear and Reselect

```
Your choice: 1-10
Selected 10 database(s)

Your choice: N
Selection cleared

Your choice: 3,5,7
Selected 3 database(s)

Your choice: C
```

### How Rename Works

Rename is only available during restore. Use it to restore a backup into a database with a different name than the backup file implies. The original backup file is not affected. The production database is not touched.

```
Your choice: 1         <- select backup file
Your choice: R         <- enter rename mode
Database number: 1
New name: production_copy

Your choice: C         <- continue
```

Result: the backup `production_db-20260301-140000.backup` restores into a new database named `production_copy`.

---

## Advanced Features

### Parallel Processing

```json
{
  "Jobs": 4,
  "BackupFormat": "custom"
}
```

Requirements: PostgreSQL 9.3+, `custom` or `directory` format, multi-core CPU. Cannot be combined with `SingleTransaction: true`.

Rough performance improvement:

| Jobs | Typical speedup |
|------|----------------|
| 2 | 1.5x - 2x |
| 4 | 2x - 3x |
| 8 | 3x - 5x |

### Compression

```json
{
  "CompressionLevel": 6
}
```

| Level | Speed | Compression | Typical use |
|-------|-------|-------------|-------------|
| 0 | Fastest | None | Fast local SSD storage |
| 1-3 | Very fast | Low | Quick backups with moderate savings |
| 4-6 | Fast | Medium | Recommended balance |
| 7-9 | Slow | High | Limited storage capacity |

### Schema and Table Filtering

```json
{
  "ExcludeSchemas": ["information_schema", "pg_catalog", "temp_schema"],
  "ExcludeTables":  ["logs", "public.session_data", "audit_trail"],
  "IncludeSchemas": []
}
```

`IncludeSchemas` acts as a whitelist. When non-empty, only the listed schemas are backed up; all others are skipped.

### Schema-Only and Data-Only Backups

Schema only (structure, no rows):
```json
{ "SchemaOnly": true }
```

Data only (rows, no DDL - target schema must already exist):
```json
{ "DataOnly": true }
```

### Format Auto-Detection on Restore

The tool reads the first bytes of each backup file to detect whether it is a binary PostgreSQL dump (`PGDMP` magic header) or plain SQL, regardless of the file extension. A file named `.sql` that is actually a custom-format dump will be restored with `pg_restore`, not `psql`. You never need to tell the tool what format a backup is.

### Staging via TempRestorePath

By default `TempRestorePath` is empty and no staging occurs. Set it only when you need to isolate working files from the source or destination, for example:

```json
{
  "BackupPath":    "\\\\nas-server\\pgbackups",
  "TempRestorePath": "D:\\LocalStaging",
  "DeleteTempFilesAfterRestore": true
}
```

In this configuration the tool copies the backup from the network share to `D:\LocalStaging` before starting `pg_restore`, then deletes the copy when the restore succeeds.

---

## Automation

### Windows Task Scheduler

**Step 1**: Open Task Scheduler (`Win + R` -> `taskschd.msc`)

**Step 2**: Create Basic Task, set trigger to Daily at 2:00 AM

**Step 3**: Set action:
- Program: `PowerShell.exe`
- Arguments: `-NoProfile -ExecutionPolicy Bypass -File "C:\PostgresBackupTool\Restore-PostgresDatabases.ps1"`

**Step 4**: In Properties, General tab:
- Check "Run whether user is logged on or not"
- Check "Run with highest privileges"

**Step 5**: In Settings tab:
- Check "Run task as soon as possible after a scheduled start is missed"
- Set maximum run time to 3 hours

### Backup Rotation Script

```powershell
# cleanup_old_backups.ps1
param(
    [int]$DaysToKeep = 7,
    [string]$BackupPath = "C:\PostgresBackupTool\BackupsDestination"
)

$CutoffDate = (Get-Date).AddDays(-$DaysToKeep)

Get-ChildItem -Path $BackupPath -File |
    Where-Object { $_.LastWriteTime -lt $CutoffDate } |
    ForEach-Object {
        Write-Host "Deleting: $($_.Name)"
        Remove-Item $_.FullName -Force
    }
```

Schedule this to run after each backup to keep the destination folder tidy.

---

## Monitoring and Logs

### Log Files

Every operation produces a CSV log in `LogsPath` (default `Logs\`):

| Filename pattern | Created when |
|-----------------|-------------|
| `backup-YYYYMMDD-HHMMSS.csv` | Backup completes |
| `restore-YYYYMMDD-HHMMSS.csv` | Restore completes |
| `backup-error-YYYYMMDD-HHMMSS.csv` | Backup fails with fatal error |
| `restore-error-YYYYMMDD-HHMMSS.csv` | Restore fails with fatal error |
| `general-error-YYYYMMDD-HHMMSS.csv` | Error before mode is determined |

Each log row contains: `Timestamp`, `Type` (Info/Success/Warning/Error/Prompt), `Message`.

### Viewing Logs

```powershell
# View the latest backup log
Get-ChildItem Logs\backup-*.csv | Sort-Object LastWriteTime -Descending | Select-Object -First 1 | Import-Csv | Format-Table

# Search all logs for errors
Get-ChildItem Logs\*.csv | ForEach-Object { Import-Csv $_ } | Where-Object { $_.Type -eq "Error" }
```

### Disk Space Monitoring

```powershell
# Check available space on the backup drive
Get-PSDrive C | Select-Object Name, Used, Free

# Find large backup files
Get-ChildItem BackupsDestination\ -File | Sort-Object Length -Descending | Select-Object Name, @{N="MB";E={[math]::Round($_.Length/1MB,2)}}
```

---

## Best Practices

### Production Backups

```json
{
  "BackupFormat":            "custom",
  "CompressionLevel":        6,
  "Jobs":                    4,
  "IncludeTimestampInBackup": true,
  "TempRestorePath":         "",
  "AnalyzeAfterRestore":     true
}
```

Keep 7 daily, 4 weekly, and 12 monthly backup generations. Store at least one copy on a different physical location or cloud storage.

### Development Environment

```json
{
  "BackupFormat":            "custom",
  "CompressionLevel":        0,
  "IncludeTimestampInBackup": false,
  "AnalyzeAfterRestore":     false
}
```

Use database renaming when testing restores so you do not overwrite the working development database.

### Security

- Use `.pgpass` or environment variables rather than storing the password in `config.json`
- Restrict permissions on `config.json`: `icacls config.json /inheritance:r /grant:r "%USERNAME%:F"`
- Enable SSL for any non-local connection (`UseSSL: true`)
- Store backup files with restricted access - they contain all your data

---

## Common Workflows

### Daily Production Backup

1. Schedule `run.bat` (option 2, select A for all) nightly
2. Schedule `cleanup_old_backups.ps1` to run after backup and keep 7 days
3. Copy successful backups to off-site storage

### Clone Production to Development

1. Backup `production_db` on the production server
2. Copy the `.backup` file to the dev server's `BackupsDestination`
3. On the dev server, restore and rename to `dev_database`
4. Result: dev server has a fresh copy of production data without touching production

### Database Migration to New Server

1. Backup the database on the old server
2. Transfer the `.backup` file to the new server
3. Update `config.json` on the new server with the new host details
4. Restore the database
5. Test application connectivity
6. Update connection strings and decommission the old server

### Test Before a Major Change

1. Backup `production_db`
2. Restore with rename to `production_db_premigration_snapshot`
3. Run your migration on `production_db`
4. If something goes wrong, restore `production_db_premigration_snapshot` back to `production_db`

### Schema Deployment Across Environments

```json
{
  "BackupFormat":  "plain",
  "SchemaOnly":    true,
  "NoOwner":       true,
  "NoPrivileges":  true
}
```

1. Backup schema from development (plain SQL, schema only)
2. Review the `.sql` file
3. Restore to staging, test
4. Restore to production

---

<div align="center">

**Questions?** See the [Troubleshooting Guide](TROUBLESHOOTING.md) or [Configuration Guide](CONFIGURATION_GUIDE.md).

[Back to Top](#user-guide)

</div>
