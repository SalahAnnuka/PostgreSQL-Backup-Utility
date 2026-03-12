# PostgreSQL Backup & Restore Tool

<div align="center">

**A powerful, enterprise-grade PowerShell tool for PostgreSQL database backup and restoration**

![Version](https://img.shields.io/badge/version-2.3-blue.svg)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1+-green.svg)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-9.0+-blue.svg)
![License](https://img.shields.io/badge/license-MIT-green.svg)

[Features](#features) • [Quick Start](#quick-start) • [Documentation](#documentation) • [Requirements](#requirements)

</div>

---

## Overview

The PostgreSQL Backup & Restore Tool is a modular, production-ready solution for managing PostgreSQL database backups and restorations. Built with PowerShell 5.1, it provides an intuitive interactive interface for database administrators while offering powerful automation capabilities.

### Key Highlights

- **Zero Configuration Required**: Works out of the box with sensible defaults
- **Interactive UI**: Console interface with database selection and progress tracking
- **Enterprise Features**: Parallel processing, retry logic, compression, and validation
- **Format Flexibility**: Supports custom, tar, directory, and plain SQL formats
- **Comprehensive Logging**: Detailed CSV logs for auditing and troubleshooting
- **Proper Module Architecture**: Full `.psm1` module system with `using module` dependency declarations
- **Direct I/O by Default**: Backup and restore operations work directly on source/destination files with no unnecessary staging copies

---

## What's New in v2.3

### Proper PowerShell Module System

All modules have been converted from dot-sourced `.ps1` files to proper `.psm1` modules. Each module declares its own `using module` dependencies so class types are always visible at parse time, regardless of load order in the main script.

### DependencyManager

The old `ModuleManager` module has been renamed to `DependencyManager`, reflecting what it actually does: it detects, installs, and validates PostgreSQL binary dependencies (`pg_dump`, `pg_restore`, `psql`). The class name, file name, and all references have been updated accordingly.

### Direct I/O When TempRestorePath Is Empty

The previous behaviour fell back to the system `%TEMP%` folder whenever `TempRestorePath` was left blank, creating unnecessary intermediate copies of backup files. In v2.3, an empty `TempRestorePath` means exactly that: no staging. Backup writes go directly to `BackupDestinationPath`, and restores read directly from the source file. Set `TempRestorePath` to a path only if you specifically need a staging area.

### Persistent Terminal on Error

Both `run.bat` and `RunAsAdmin.bat` now pause and display the PowerShell exit code when the process exits with an error, so parse-time failures (such as missing modules or syntax errors) are visible instead of the window closing immediately.

---

## Features

### Core Capabilities

- **Automatic PostgreSQL Detection**: Finds `pg_dump`, `pg_restore`, and `psql` automatically, with guided installation if they are missing
- **Interactive Database Selection**: Select individual databases, ranges (`1-5`), comma-separated lists (`1,3,7`), or combined forms (`1-5,10-15`); visual size display for capacity planning; database renaming during restore
- **Multiple Backup Formats**: Custom (default, compressed binary), TAR archive, Directory (filesystem dump), Plain SQL (human-readable)
- **Parallel Processing**: Leverage multiple CPU cores for faster operations (PostgreSQL 9.3+)
- **Compression Control**: 10 compression levels (0-9) for custom and directory formats

### Reliability & Safety

- **Automatic Retry Logic**: Configurable retry attempts with configurable delays
- **Disk Space Validation**: Prevents operations when free space is below the configured minimum
- **Backup File Verification**: Reads the file header to detect the real format before restoration
- **Connection Testing**: Verifies PostgreSQL connectivity before any operation begins
- **Transaction Control**: Optional single-transaction mode for consistency
- **Error Recovery**: Graceful error handling with detailed messages and stack traces

### Advanced Options

- **Schema Control**: Include/exclude specific schemas or tables
- **Extension Support**: Handles PostgreSQL extensions
- **Large Object Support**: BLOB handling for binary data
- **Post-Restore Operations**: ANALYZE, VACUUM, REINDEX
- **Authentication Flexibility**: Password in config, `.pgpass` file, or environment variables
- **Timestamp Control**: Optional timestamped backup filenames
- **Format Auto-Detection**: Reads the `PGDMP` binary header to detect format regardless of file extension

### Monitoring & Logging

- **Real-Time Output**: Color-coded console feedback during operations
- **CSV Logs**: Structured log files saved for every operation
- **Summary Reports**: Success/failure counts and timing information
- **Version Detection**: Automatic PostgreSQL version detection and feature adaptation

---

## Quick Start

### Prerequisites

- **Windows**: Windows 10/11 or Windows Server 2016+
- **PowerShell**: Version 5.1 or higher (built into Windows)
- **PostgreSQL**: Version 9.0 or higher (client tools required)

### Installation

1. Download and extract the tool package to any folder, for example `C:\PostgresBackupTool`.

2. Edit `config.json` with your PostgreSQL connection details:
   ```json
   {
     "Host": "localhost",
     "Port": 5432,
     "Username": "postgres",
     "Password": "your_password"
   }
   ```

3. Double-click `run.bat`.

### First Backup

1. Launch with `run.bat`
2. Select option **2** (Backup Databases)
3. Choose databases: enter `A` for all, or specific numbers like `1-5` or `1,3,7`
4. Confirm and the backup runs to `BackupsDestination` directly

### First Restore

1. Ensure backup files exist in `BackupsDestination`
2. Launch with `run.bat`
3. Select option **1** (Restore Databases)
4. Choose the backup files to restore
5. Confirm

**Warning**: Existing databases with the same names will be dropped and recreated.

---

## Documentation

| Document | Description |
|----------|-------------|
| [Quick Start Guide](QUICKSTART.md) | Get up and running in 5 minutes |
| [Configuration Guide](CONFIGURATION_GUIDE.md) | Complete configuration reference |
| [User Guide](USER_GUIDE.md) | How to use all features |
| [Troubleshooting](TROUBLESHOOTING.md) | Common issues and solutions |
| [Architecture](ARCHITECTURE.md) | Developer documentation |

---

## Requirements

### Minimum Requirements

- **OS**: Windows 10, Windows Server 2016, or higher
- **PowerShell**: 5.1+ (check with `$PSVersionTable.PSVersion`)
- **PostgreSQL**: 9.0+ (client tools: `pg_dump`, `pg_restore`, `psql`)
- **Disk Space**: Tool ~1 MB; backups vary by database size (plan for 1-2x database size)

### Recommended

- **PostgreSQL**: 10+ for best compatibility
- **Disk**: SSD storage for backup/restore operations
- **Memory**: 4 GB+ RAM for large databases
- **CPU**: Multi-core processor (for parallel jobs)

### PostgreSQL Client Tools

The tool requires `pg_dump`, `pg_restore`, and `psql`. If they are not found at launch, the `DependencyManager` walks you through installation options including auto-install via winget, Chocolatey, or Scoop, manual download links, or adding an existing installation to the system PATH.

The tool scans for tools in:
- System PATH
- `C:\Program Files\PostgreSQL\{version}\bin`
- `C:\Program Files (x86)\PostgreSQL\{version}\bin`
- `%LOCALAPPDATA%\Programs\PostgreSQL\{version}\bin`

---

## File Structure

```
PostgresBackupTool/
|
+-- run.bat                          # Normal execution launcher
+-- RunAsAdmin.bat                   # Administrator mode launcher
+-- config.json                      # Configuration file
+-- Restore-PostgresDatabases.ps1    # Main script (entry point)
|
+-- Modules/                         # PowerShell modules (.psm1)
|   +-- RestoreConfiguration.psm1   # Configuration class definition
|   +-- Logger.psm1                  # Logging system
|   +-- InteractiveDatabaseSelector.psm1
|   +-- DependencyManager.psm1       # PostgreSQL tool detection/installation
|   +-- ConfigurationManager.psm1   # Configuration loading
|   +-- PostgresConnectionManager.psm1
|   +-- FileOperationsManager.psm1  # File and path operations
|   +-- DatabaseRestoreManager.psm1
|   +-- DatabaseBackupManager.psm1
|   +-- RestoreOrchestrator.psm1    # Restore workflow
|   +-- BackupOrchestrator.psm1     # Backup workflow
|   +-- PostgresVersionInfo.psm1    # Version detection
|
+-- BackupsDestination/             # Default backup storage
+-- Logs/                           # Operation logs (CSV)
+-- Docs/                           # Documentation
    +-- README.md
    +-- QUICKSTART.md
    +-- CONFIGURATION_GUIDE.md
    +-- USER_GUIDE.md
    +-- TROUBLESHOOTING.md
    +-- ARCHITECTURE.md
```

---

## Configuration Highlights

```json
{
  "Host": "localhost",
  "Port": 5432,
  "Username": "postgres",
  "Password": "your_password",

  "BackupFormat": "custom",
  "CompressionLevel": 0,
  "Jobs": 1,

  "TempRestorePath": "",

  "CreateDatabase": true,
  "Clean": true,
  "IfExists": true,

  "IncludeTimestampInBackup": true,
  "AnalyzeAfterRestore": true,
  "MinimumFreeSpaceGB": 10
}
```

`TempRestorePath` left empty (the default) means backup and restore operations work directly on the source and destination paths with no intermediate file copies. See the [Configuration Guide](CONFIGURATION_GUIDE.md) for the full reference.

---

## Security Considerations

The `config.json` file contains your PostgreSQL password in plain text. Protect it:

```powershell
icacls config.json /inheritance:r /grant:r "%USERNAME%:F"
```

Better alternatives:
- Use a `.pgpass` file (`UsePgPass: true`)
- Use environment variables (`UseEnvironmentVariables: true`)
- Remove the password from config and enter it manually

For remote servers, enable SSL (`UseSSL: true`, `SSLMode: "require"` or higher).

---

## Troubleshooting Quick Reference

| Issue | Solution |
|-------|----------|
| "PostgreSQL tools not found" | The DependencyManager will guide you through installation |
| "Unable to find type [Logger]" | Ensure you are running v2.3 modules - all `.psm1` files must be present |
| "Connection refused" | Check PostgreSQL is running; verify host/port in config.json |
| "Authentication failed" | Verify username/password in config.json |
| "Insufficient disk space" | Free up space or change backup destination |
| "Invalid JSON" | Validate config.json syntax at jsonlint.com |
| Window closes immediately | v2.3 batch files display the exit code - check for module errors above it |

See [Troubleshooting](TROUBLESHOOTING.md) for detailed solutions.

---

<div align="center">

**Made for the PostgreSQL community**

[Back to Top](#postgresql-backup--restore-tool)

</div>
