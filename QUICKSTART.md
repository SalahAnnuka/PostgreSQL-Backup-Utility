# Quick Start Guide

Get up and running with the PostgreSQL Backup & Restore Tool v2.3 in 5 minutes.

---

## Table of Contents

1. [Pre-Flight Checklist](#pre-flight-checklist)
2. [Installation](#installation)
3. [First Run](#first-run)
4. [Your First Backup](#your-first-backup)
5. [Your First Restore](#your-first-restore)
6. [Next Steps](#next-steps)

---

## Pre-Flight Checklist

Before you begin, ensure you have:

- [ ] **Windows 10/11** or **Windows Server 2016+**
- [ ] **PowerShell 5.1+** (built into Windows - check with `$PSVersionTable.PSVersion`)
- [ ] **Basic connection details**: hostname, port, username, password

PostgreSQL client tools (`pg_dump`, `pg_restore`, `psql`) are required but do not need to be installed in advance. If the tool does not find them at launch, it will walk you through installation automatically.

---

## Installation

### Step 1: Download and Extract

1. Download the tool package
2. Extract to a folder of your choice, for example `C:\PostgresBackupTool`
3. If Windows shows a security warning on the extracted files, follow Step 2 below

### Step 2: Unblock Files (if prompted by Windows)

```powershell
cd C:\PostgresBackupTool
Get-ChildItem -Recurse | Unblock-File
```

Or manually: right-click each `.ps1`, `.psm1`, and `.bat` file, select Properties, check Unblock, click OK.

### Step 3: Verify File Structure

Your folder should contain:

```
PostgresBackupTool/
+-- run.bat
+-- RunAsAdmin.bat
+-- config.json
+-- Restore-PostgresDatabases.ps1
+-- Modules/
    +-- RestoreConfiguration.psm1
    +-- Logger.psm1
    +-- InteractiveDatabaseSelector.psm1
    +-- DependencyManager.psm1
    +-- ConfigurationManager.psm1
    +-- PostgresConnectionManager.psm1
    +-- FileOperationsManager.psm1
    +-- DatabaseRestoreManager.psm1
    +-- DatabaseBackupManager.psm1
    +-- RestoreOrchestrator.psm1
    +-- BackupOrchestrator.psm1
    +-- PostgresVersionInfo.psm1
```

Note that all module files use the `.psm1` extension in v2.3. If you see `.ps1` files in the Modules folder you have an older version.

---

## First Run

### Option A: Default Settings

If PostgreSQL is running on `localhost:5432` with username `postgres`, just:

1. Double-click `run.bat`
2. The tool will find your PostgreSQL installation automatically

### Option B: Custom Connection

1. Open `config.json` in a text editor
2. Edit the connection section:

```json
{
  "Host": "localhost",
  "Port": 5432,
  "Username": "postgres",
  "Password": "YourPassword",
  "Database": "postgres"
}
```

3. Save the file and double-click `run.bat`

### What You Will See

A successful launch looks like this:

```
==========================================================================
   PostgreSQL Backup & Restore Tool  v2.3
==========================================================================

=== Checking PostgreSQL Tools ===
[OK] All PostgreSQL tools found
PostgreSQL Client Version: 16.2

=== Loading Configuration ===
Configuration loaded successfully

=== Testing PostgreSQL Connection ===
[OK] Successfully connected to PostgreSQL
Server: PostgreSQL 16.2 on x86_64-windows

========================================
Main Menu
========================================

  1. Restore Databases (from backup files)
  2. Backup Databases (to backup files)
  3. Exit

Your choice (1/2/3):
```

If you see this menu you are ready to go.

### If PostgreSQL Tools Are Not Found

The `DependencyManager` will guide you through your options:

```
PostgreSQL command-line tools not found!

Found package manager: winget

Installation Options:
  1. Auto-install via winget (Recommended)
  2. Manual download and install
  3. Tools are installed, just add to PATH
  4. Exit and install manually later
```

Option 1 attempts an automatic install. Option 3 lets you point the tool at an existing PostgreSQL installation that is not on the system PATH.

---

## Your First Backup

### Step 1: Choose Backup

From the main menu press **2** then Enter.

### Step 2: Select Databases

The tool connects and lists your databases:

```
========================================
Select Databases to Backup
========================================
[ ]  1. mydatabase                        45.23 MB
[ ]  2. testdb                            12.50 MB
[ ]  3. production_db                    250.75 MB

Options:
  Enter numbers (e.g., 1,2,5 or 1-5): Select specific databases
  A: Select all databases
  N: Clear selection
  C: Continue

Your choice:
```

Enter a number, a range, or a combination:

| Input | What is selected |
|-------|-----------------|
| `1` | Database #1 only |
| `1,3` | Databases #1 and #3 |
| `1-3` | Databases #1, #2, and #3 |
| `A` | All databases |

### Step 3: Continue and Confirm

Type `C` to continue, then `Y` to confirm.

### Step 4: Watch the Backup

```
========================================
Backing Up: mydatabase
========================================
Database size: 45.23 MB  Tables: 25  Owner: postgres  Encoding: UTF8
Write path: C:\PostgresBackupTool\BackupsDestination\mydatabase-20260301-140000.backup

[OK] Backup completed successfully
Duration: 00:00:12
File size: 12.34 MB
Compression ratio: 27.3%

[OK] Database 'mydatabase' backed up successfully!
```

The backup is written directly to `BackupsDestination` with no intermediate temp copy.

### Step 5: Verify

Check your `BackupsDestination` folder. You will see the `.backup` file and a `.metadata.json` sidecar file.

---

## Your First Restore

**Warning**: Restoring drops the existing database and recreates it from the backup file. This cannot be undone.

### Step 1: Choose Restore

From the main menu press **1** then Enter.

### Step 2: Select a Backup

The tool scans `BackupsDestination` and lists the files it finds:

```
========================================
Select Databases to Restore
========================================
[ ]  1. mydatabase-20260301-140000        12.34 MB

Options:
  Enter numbers (e.g., 1,2,5 or 1-5): Select specific databases
  A: Select all
  R: Rename a database
  C: Continue

Your choice:
```

Select the backup you want to restore and press `C`.

### Step 3: Confirm

```
========================================
FINAL CONFIRMATION
========================================

The following databases will be restored:

  * mydatabase-20260301-140000 (12.34 MB)
    -> Will be restored as: mydatabase

Total: 1 database(s)

WARNING: Existing databases with the same names will be DROPPED!

Proceed with restoration? (Y/N):
```

Type `Y` only if you are sure.

### Step 4: Watch the Restore

```
========================================
Restoring: mydatabase
========================================
Detected backup format: custom

=== Validating Backup File ===
[OK] Backup file exists (12.34 MB)
[OK] Backup format verified

=== Restoring Database: mydatabase ===
[OK] Restore completed
Duration: 00:00:08

=== Post-Restore Operations ===
[OK] ANALYZE completed

[OK] Database 'mydatabase' restored successfully as 'mydatabase'!
```

Because `TempRestorePath` is empty by default, the restore reads the file from `BackupsDestination` directly with no intermediate copy.

---

## Next Steps

### Rename a Database During Restore

Press `R` at the selection screen to rename before restoring:

```
Your choice: R
Enter database number to rename: 1
Enter new name: mydatabase_test
[OK] Database will be restored as: mydatabase_test
```

This is useful for creating a parallel copy without touching the live database.

### Configure Backup Options

Edit `config.json`:

```json
{
  "BackupFormat": "custom",
  "CompressionLevel": 6,
  "Jobs": 4,
  "IncludeTimestampInBackup": true
}
```

### If the Window Closes with an Error

v2.3 batch files display the PowerShell exit code and pause when a non-zero exit code is returned:

```
----------------------------------------
PowerShell exited with error code: 1
----------------------------------------
Press any key to continue . . .
```

Scroll up to read the full error message above that line. The most common cause is a missing or mismatched `.psm1` file in the Modules folder.

---

## Quick Reference

### Database Selection Syntax

| Input | Selects |
|-------|---------|
| `1` | Database #1 |
| `1,3,5` | Databases #1, #3, and #5 |
| `1-5` | Databases #1 through #5 |
| `1-3,7,10-12` | Combined ranges |
| `A` | All databases |
| `N` | Clear selection |
| `R` | Rename (restore only) |
| `C` | Continue with current selection |

### Key Configuration Settings

```json
{
  "Host": "localhost",
  "Port": 5432,
  "Username": "postgres",
  "Password": "password",

  "BackupFormat": "custom",
  "CompressionLevel": 0,
  "Jobs": 1,

  "TempRestorePath": "",

  "CreateDatabase": true,
  "Clean": true,
  "IfExists": true,

  "IncludeTimestampInBackup": true,
  "MinimumFreeSpaceGB": 10
}
```

### File Locations

| Item | Default Location |
|------|-----------------|
| Config | `config.json` (tool root) |
| Backups | `BackupsDestination/` |
| Logs | `Logs/` |
| Temp staging | None by default (TempRestorePath is empty) |

---

## Getting Help

- **Stuck?** See [Troubleshooting](TROUBLESHOOTING.md)
- **Full feature reference**: [User Guide](USER_GUIDE.md)
- **All configuration options**: [Configuration Guide](CONFIGURATION_GUIDE.md)

---

<div align="center">

**Ready for more?** Check the [User Guide](USER_GUIDE.md) for advanced features.

[Back to Top](#quick-start-guide)

</div>
