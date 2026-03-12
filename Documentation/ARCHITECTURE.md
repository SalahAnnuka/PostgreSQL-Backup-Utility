# Architecture Guide
## PostgreSQL Backup & Restore Tool v2.3

Developer documentation for the PostgreSQL Backup & Restore Tool.

---

## Table of Contents

1. [Overview](#overview)
2. [Design Principles](#design-principles)
3. [Project Structure](#project-structure)
4. [Module System](#module-system)
5. [Core Components](#core-components)
6. [Dependency Chain](#dependency-chain)
7. [Data Flow](#data-flow)
8. [Module Reference](#module-reference)
9. [Extension Guide](#extension-guide)
10. [Testing](#testing)

---

## Overview

The tool is built on PowerShell 5.1 classes organized into `.psm1` modules. Each module is a self-contained unit that declares its own dependencies via `using module` at the top of the file.

### Technology Stack

- **Language**: PowerShell 5.1+
- **Module system**: `.psm1` files with `using module` dependency declarations
- **PostgreSQL tools**: `pg_dump`, `pg_restore`, `psql`
- **OS**: Windows 10+ / Windows Server 2016+

---

## Design Principles

### Single Responsibility

Each module has one clearly defined job:

| Module | Responsibility |
|--------|---------------|
| `RestoreConfiguration` | Data structure for all configuration values |
| `Logger` | Console output and log file management |
| `DependencyManager` | Detect, install, and validate PostgreSQL binary tools |
| `ConfigurationManager` | Read and apply `config.json` |
| `PostgresConnectionManager` | All SQL queries and psql/pg_* invocations |
| `FileOperationsManager` | Path resolution, disk space checks, staging logic |
| `DatabaseBackupManager` | Build and execute `pg_dump` commands |
| `DatabaseRestoreManager` | Build and execute `pg_restore`/`psql` commands |
| `InteractiveDatabaseSelector` | Console UI for database selection and renaming |
| `BackupOrchestrator` | Coordinate the full backup workflow |
| `RestoreOrchestrator` | Coordinate the full restore workflow |
| `PostgresVersionInfo` | Parse version strings and derive feature flags |

### Dependency Injection

Components receive dependencies through constructors rather than creating them internally:

```powershell
class RestoreOrchestrator {
    [PostgresRestoreConfiguration]$Config
    [PostgresConnectionManager]$Connection
    [FileOperationsManager]$FileOps
    [DatabaseRestoreManager]$RestoreManager
    [InteractiveDatabaseSelector]$Selector

    RestoreOrchestrator([PostgresRestoreConfiguration]$Config, [string]$ScriptPath, [hashtable]$Tools) {
        $this.Config         = $Config
        $this.Connection     = [PostgresConnectionManager]::new($Config, $Tools)
        $this.FileOps        = [FileOperationsManager]::new($Config, $ScriptPath)
        $this.RestoreManager = [DatabaseRestoreManager]::new($this.Connection, $Config)
        $this.Selector       = [InteractiveDatabaseSelector]::new()
    }
}
```

### Configuration-Driven

All behaviour is controlled via `config.json`. No hard-coded values exist in the module code. Feature flags, paths, timeouts, and format choices all come from the `PostgresRestoreConfiguration` object.

### Fail Fast with Retry

Validation (connection, disk space, file existence, format) happens before any destructive operation. When a transient failure occurs, the retry loop (configurable via `MaxRetries` and `RetryDelaySeconds`) handles recovery automatically.

---

## Project Structure

```
PostgresBackupTool/
|
+-- Restore-PostgresDatabases.ps1    # Entry point
+-- config.json                       # Configuration
+-- run.bat                           # Launcher (normal)
+-- RunAsAdmin.bat                    # Launcher (admin)
|
+-- Modules/
|   +-- RestoreConfiguration.psm1    # No dependencies
|   +-- Logger.psm1                   # No dependencies
|   +-- PostgresVersionInfo.psm1     # Depends on: Logger
|   +-- InteractiveDatabaseSelector.psm1  # Depends on: Logger
|   +-- DependencyManager.psm1       # Depends on: Logger
|   +-- ConfigurationManager.psm1    # Depends on: Logger, RestoreConfiguration
|   +-- PostgresConnectionManager.psm1   # Depends on: Logger, RestoreConfiguration
|   +-- FileOperationsManager.psm1   # Depends on: Logger, RestoreConfiguration
|   +-- DatabaseRestoreManager.psm1  # Depends on: Logger, RestoreConfiguration,
|   |                                 #             PostgresConnectionManager,
|   |                                 #             FileOperationsManager
|   +-- DatabaseBackupManager.psm1   # Depends on: Logger, RestoreConfiguration,
|   |                                 #             PostgresConnectionManager
|   +-- RestoreOrchestrator.psm1     # Depends on: all of the above
|   +-- BackupOrchestrator.psm1      # Depends on: all of the above
|
+-- BackupsDestination/              # Default backup storage
+-- Logs/                            # CSV log files
```

---

## Module System

### Why .psm1 Instead of .ps1

v2.2 used dot-sourced `.ps1` files loaded in a specific order by the main script. This worked at runtime but had a fundamental problem: PowerShell class definitions are parsed at compile time, not runtime. A class defined in file A could not reference a class defined in file B at parse time, even if B was dot-sourced before A was loaded, because dot-sourcing happens at runtime.

v2.3 uses `.psm1` files with `using module` declarations. `using module` is processed at parse time, which means all class type references are resolved before any code executes. This is the correct PowerShell mechanism for sharing class types across files.

### using module Rules

**Must appear before all other code:** `using module` statements must be the first non-comment lines in a file. They cannot appear inside functions, conditions, or after any executable code.

**Relative paths resolve from the module's own directory:** A `using module .\Logger.psm1` inside `Modules\ConfigurationManager.psm1` correctly resolves to `Modules\Logger.psm1`.

**No circular dependencies:** If A depends on B, B cannot depend on A.

**Each module declares its own dependencies:** The main script's `using module` statements do not make classes visible inside other modules. Every `.psm1` that references a class from another module must declare `using module` for that dependency itself.

### Example Module Header

```powershell
# ConfigurationManager.psm1
using module .\Logger.psm1
using module .\RestoreConfiguration.psm1

class ConfigurationManager {
    # ...
}
```

### Main Script Header

```powershell
# Restore-PostgresDatabases.ps1
#Requires -Version 5.1

using module .\Modules\RestoreConfiguration.psm1
using module .\Modules\Logger.psm1
using module .\Modules\InteractiveDatabaseSelector.psm1
using module .\Modules\DependencyManager.psm1
using module .\Modules\ConfigurationManager.psm1
using module .\Modules\PostgresConnectionManager.psm1
using module .\Modules\FileOperationsManager.psm1
using module .\Modules\DatabaseRestoreManager.psm1
using module .\Modules\DatabaseBackupManager.psm1
using module .\Modules\RestoreOrchestrator.psm1
using module .\Modules\BackupOrchestrator.psm1
using module .\Modules\PostgresVersionInfo.psm1
```

### ASCII-Only Constraint

PowerShell 5.1's class parser misinterprets non-ASCII characters (em dashes, curly quotes, Unicode arrows, bullets) that appear inside string literals within class bodies. Even a single non-ASCII character can cause the entire module file to fail with misleading parse errors ("Missing type name after '['", "Unexpected token"). All `.psm1` files in v2.3 are pure ASCII.

---

## Core Components

### Entry Point: Restore-PostgresDatabases.ps1

Sequence of operations:

1. `using module` declarations (parsed at compile time)
2. `DependencyManager::EnsurePostgreSQLTools()` - verify/install `pg_dump`, `pg_restore`, `psql`
3. `DependencyManager::DetectPostgreSQLTools()` - build the `$tools` hashtable of resolved paths
4. `ConfigurationManager::LoadConfiguration()` - read `config.json`, return typed config object
5. `Logger::SetLogsPath()` - configure log output directory
6. `DependencyManager::CheckPostgreSQLVersion()` - validate version range
7. `DependencyManager::TestPostgreSQLConnection()` - verify server is reachable
8. Display main menu, instantiate and call the appropriate orchestrator
9. `Logger::SaveLog()` - write CSV log

### Logger

Static class. All log entries are accumulated in a static `ArrayList` and flushed to a CSV file at the end of each operation. All console output goes through `Logger` so message types (Info/Success/Warning/Error/Prompt) are consistently colour-coded.

```powershell
[Logger]::Info("message")     # Cyan
[Logger]::Success("message")  # Green
[Logger]::Warning("message")  # Yellow
[Logger]::Error("message")    # Red
[Logger]::Prompt("message")   # White
[Logger]::SaveLog($ScriptPath, "backup")  # writes Logs\backup-YYYYMMDD-HHMMSS.csv
```

### DependencyManager

Renamed from `ModuleManager` in v2.3. Handles everything related to PostgreSQL binary dependencies:

- `DetectPostgreSQLTools()` - scans PATH and standard install directories, returns a hashtable of resolved paths and the detected major version
- `EnsurePostgreSQLTools()` - interactive flow: if tools not found, offers auto-install via package manager (winget/chocolatey/scoop), manual download links, or PATH configuration help
- `TestPostgreSQLConnection()` - runs `SELECT version();` via psql and returns whether the connection succeeded

### FileOperationsManager

Handles all path resolution and file I/O decisions. The key design choice in v2.3 is the `UseStagingTemp()` method:

```powershell
[bool] UseStagingTemp() {
    return (-not [string]::IsNullOrWhiteSpace($this.Config.TempRestorePath))
}
```

When this returns `$false` (empty `TempRestorePath`):
- `ResolveRestoreWorkingPath()` returns the source path unchanged
- `ResolveBackupWritePath()` returns the destination path directly
- `BackupNeedsMove()` returns `$false`
- No file copying or moving occurs

When this returns `$true`:
- Restore: the backup is copied to the staging path before `pg_restore` reads it
- Backup: `pg_dump` writes to the staging path, then the file is moved to `BackupDestinationPath`

---

## Dependency Chain

```
No dependencies:
  RestoreConfiguration
  Logger

Depends on Logger:
  PostgresVersionInfo
  InteractiveDatabaseSelector
  DependencyManager

Depends on Logger + RestoreConfiguration:
  ConfigurationManager
  PostgresConnectionManager
  FileOperationsManager

Depends on Logger + RestoreConfiguration + PostgresConnectionManager + FileOperationsManager:
  DatabaseRestoreManager

Depends on Logger + RestoreConfiguration + PostgresConnectionManager:
  DatabaseBackupManager

Depends on all of the above:
  RestoreOrchestrator
  BackupOrchestrator
```

---

## Data Flow

### Backup

```
Main script
  -> BackupOrchestrator.Execute()
      -> PostgresConnectionManager.ListDatabases()       // get database list
      -> InteractiveDatabaseSelector.SelectDatabases()   // user picks databases
      -> FileOperationsManager.CheckDiskSpace()          // pre-flight
      -> For each selected database:
          -> DatabaseBackupManager.GetBackupMetadata()   // size, tables, owner
          -> FileOperationsManager.ResolveBackupWritePath()
             // TempRestorePath empty  -> returns BackupDestinationPath\filename
             // TempRestorePath set    -> returns TempRestorePath\filename
          -> DatabaseBackupManager.BackupDatabaseWithRetry()
             // pg_dump writes to the resolved write path
          -> DatabaseBackupManager.SaveBackupMetadata()  // .metadata.json sidecar
          -> if FileOperationsManager.BackupNeedsMove():
              -> FileOperationsManager.MoveBackupToDestination()
  -> Logger.SaveLog()
```

### Restore

```
Main script
  -> RestoreOrchestrator.Execute()
      -> FileOperationsManager.GetBackupFiles()          // scan BackupPath
      -> InteractiveDatabaseSelector.SelectDatabases()   // user picks backups
      -> For each selected database:
          -> FileOperationsManager.DetectBackupFormat()  // read PGDMP header
          -> DatabaseRestoreManager.ValidateBackup()     // file exists, pg_restore -l
          -> FileOperationsManager.CheckDiskSpace()
          -> FileOperationsManager.ResolveRestoreWorkingPath()
             // TempRestorePath empty  -> returns source path unchanged
             // TempRestorePath set    -> copies file, returns staging path
          -> PostgresConnectionManager.DropDatabase()    // if it exists
          -> DatabaseRestoreManager.RestoreDatabaseWithRetry()
             // pg_restore reads from the resolved working path
          -> if workingPath != sourcePath:
              -> FileOperationsManager.CleanupStagedFile()
  -> Logger.SaveLog()
```

---

## Module Reference

### RestoreConfiguration.psm1

**Class**: `PostgresRestoreConfiguration`

Strongly-typed configuration object with a property for every supported `config.json` key. Default values for all properties are set in the constructor so the object is always in a valid state even if some keys are absent from the JSON file.

---

### Logger.psm1

**Class**: `Logger`

Static class. All methods and the log buffer are static, so a single shared instance is implied across the entire process.

Key methods:
```powershell
[Logger]::Info($message)
[Logger]::Success($message)
[Logger]::Warning($message)
[Logger]::Error($message)
[Logger]::Prompt($message)
[Logger]::SetLogsPath($path)
[Logger]::SaveLog($scriptPath, $type)   # returns the path of the saved CSV
```

---

### DependencyManager.psm1

**Class**: `DependencyManager`

Static class. No instance required.

Key methods:
```powershell
[DependencyManager]::EnsurePostgreSQLTools()                    # interactive flow
[DependencyManager]::DetectPostgreSQLTools()                    # returns hashtable
[DependencyManager]::DetectPackageManager()                     # returns "winget"|"chocolatey"|"scoop"|"none"
[DependencyManager]::CheckPostgreSQLVersion($tools, $min, $max)
[DependencyManager]::TestPostgreSQLConnection($psql, $host, $port, $user, $pass, $db)
```

The `$tools` hashtable returned by `DetectPostgreSQLTools()` has keys: `psql`, `pg_dump`, `pg_restore`, `pg_dumpall`, `version`, `majorVersion`.

---

### ConfigurationManager.psm1

**Class**: `ConfigurationManager`

Static class.

```powershell
[ConfigurationManager]::LoadConfiguration($configPath)   # returns PostgresRestoreConfiguration
[ConfigurationManager]::CreateDefaultConfiguration($path)
[ConfigurationManager]::DisplayConfiguration($config)
```

`TempRestorePath` is handled specially during loading: the JSON property is read via `PSObject.Properties` so that an explicit empty string (`""`) is preserved rather than treated as absent.

---

### PostgresConnectionManager.psm1

**Class**: `PostgresConnectionManager`

Instance class. Constructor receives a `PostgresRestoreConfiguration` and the `$tools` hashtable.

Key methods:
```powershell
ExecuteQuery($query, $database)          # returns string[]
ExecuteCommand($command, $database)
ListDatabases()                          # returns ArrayList of hashtables
DatabaseExists($name)                    # returns bool
DropDatabase($name)                      # terminates connections first
CreateDatabase($name, $owner, $encoding)
AnalyzeDatabase($name)
VacuumDatabase($name)
ReindexDatabase($name)
GetDatabaseInfo($name)                   # returns hashtable {Size, TableCount, Owner, Encoding}
GetServerVersion()                       # returns string
```

---

### FileOperationsManager.psm1

**Class**: `FileOperationsManager`

Instance class. Constructor receives a `PostgresRestoreConfiguration` and `$ScriptPath`.

Key methods:
```powershell
UseStagingTemp()                          # bool - true when TempRestorePath is set
ResolveRestoreWorkingPath($sourcePath)    # direct or staged path for pg_restore input
ResolveBackupWritePath($fileName)         # direct or staged path for pg_dump output
BackupNeedsMove($writePath)               # bool - true when staging + paths differ
GetBackupDestinationPath($fileName)       # always returns the final destination path
GenerateBackupFileName($dbName, $format)  # filename with optional timestamp
MoveBackupToDestination($src, $dst)
CleanupStagedFile($filePath)
CheckDiskSpace($path, $requiredBytes)     # bool
GetBackupFiles()                          # ArrayList of FileInfo
DetectBackupFormat($filePath)             # reads PGDMP header; returns "custom"|"tar"|"plain"
EnsureDirectoryExists($path)
GetAbsolutePath($path)
```

---

### DatabaseBackupManager.psm1

**Class**: `DatabaseBackupManager`

Instance class. Constructor receives a `PostgresConnectionManager` and `PostgresRestoreConfiguration`.

Key methods:
```powershell
BuildBackupArgs($databaseName, $outputPath)        # returns string[]
BackupDatabase($databaseName, $outputPath)
BackupDatabaseWithRetry($databaseName, $outputPath)
GetBackupMetadata($databaseName)                    # returns hashtable
SaveBackupMetadata($metadata, $backupPath)          # writes .metadata.json sidecar
```

---

### DatabaseRestoreManager.psm1

**Class**: `DatabaseRestoreManager`

Instance class. Constructor receives a `PostgresConnectionManager` and `PostgresRestoreConfiguration`.

Key methods:
```powershell
BuildRestoreArgs($backupPath, $databaseName)        # returns string[]
RestoreDatabase($backupPath, $databaseName, $format)
RestoreCustomFormat($backupPath, $databaseName)     # uses pg_restore
RestorePlainSQL($backupPath, $databaseName)         # uses psql; creates DB if absent
RestoreDatabaseWithRetry($backupPath, $databaseName, $format)
PerformPostRestoreOperations($databaseName)         # ANALYZE / VACUUM / REINDEX
ValidateBackup($backupPath)                         # file exists, non-zero size, pg_restore -l
```

---

### BackupOrchestrator.psm1 and RestoreOrchestrator.psm1

These coordinate the end-to-end workflows. They instantiate the lower-level managers in their constructors and call them in sequence inside `Execute()` and `BackupSingleDatabase()` / `RestoreSingleDatabase()`.

---

## Extension Guide

### Adding a Configuration Option

1. Add a property with a default value to `PostgresRestoreConfiguration` in `RestoreConfiguration.psm1`.
2. Add a loading block in `ConfigurationManager.LoadConfiguration()`.
3. Add the key to `config.json` with a comment key explaining its purpose.
4. Use `$this.Config.NewProperty` wherever needed.

### Adding a Post-Restore Operation

1. Add a bool property to `RestoreConfiguration` (e.g., `ClusterAfterRestore`).
2. In `DatabaseRestoreManager.PerformPostRestoreOperations()`:
   ```powershell
   if ($this.Config.ClusterAfterRestore) {
       [Logger]::Info("Running CLUSTER...")
       $this.Connection.ExecuteQuery("CLUSTER;", $DatabaseName) | Out-Null
       [Logger]::Success("CLUSTER completed")
   }
   ```

### Adding a New Orchestrator

1. Create `Modules\MyOrchestrator.psm1` with `using module` declarations for all dependencies.
2. Import it in `Restore-PostgresDatabases.ps1` with a `using module` statement.
3. Add a menu option in the main script's switch block:
   ```powershell
   '4' {
       $orchestrator = [MyOrchestrator]::new($config, $ScriptPath, $tools)
       $orchestrator.Execute()
       [Logger]::SaveLog($ScriptPath, 'my-operation') | Out-Null
   }
   ```

### Coding Standards

- **PascalCase** for class names and method names
- **camelCase** for local variables
- All string literals must be ASCII only (no em dashes, curly quotes, arrows, or bullets)
- All error paths must go through `[Logger]::Error()` before re-throwing
- Wrap all calls that invoke external processes in try/catch with `finally` blocks that clean up `$env:PGPASSWORD`

---

## Testing

### Manual Checklist

**Backup:**
- [ ] Single database, custom format
- [ ] Multiple databases, range selection
- [ ] All databases
- [ ] Directory format with parallel jobs
- [ ] Plain SQL format
- [ ] With timestamps in filenames
- [ ] Without timestamps
- [ ] With schema filtering

**Restore:**
- [ ] Single database, custom format
- [ ] Restore with rename
- [ ] Restore to existing database (Clean + IfExists)
- [ ] Restore to non-existent database (CreateDatabase)
- [ ] Plain SQL backup restored via psql
- [ ] Parallel restore (Jobs > 1)
- [ ] Post-restore ANALYZE/VACUUM/REINDEX

**TempRestorePath:**
- [ ] Empty: verify no temp files created
- [ ] Set: verify staging copy created and cleaned up after restore
- [ ] Set with `DeleteTempFilesAfterRestore: false`: verify file is retained

**Module system:**
- [ ] Fresh install: all modules load correctly
- [ ] Missing one `.psm1`: error is clear and specific
- [ ] Non-ASCII character in a `.psm1`: fails at parse time with a clear message

**DependencyManager:**
- [ ] Tools found in PATH: proceeds without prompting
- [ ] Tools not in PATH but installed: PATH-help flow works
- [ ] Tools not installed: guided install flow presented

### Debugging

Enable verbose mode for full `pg_dump`/`pg_restore` output:
```json
{ "Verbose": true }
```

Add debug logging anywhere in a module:
```powershell
[Logger]::Info("DEBUG: value = $myVariable")
```

Set a breakpoint:
```powershell
Set-PSBreakpoint -Script "Modules\BackupOrchestrator.psm1" -Line 50
```

Check variable types during a run:
```powershell
$config.GetType()
$config.TempRestorePath.GetType()
```

---

<div align="center">

**Ready to contribute?** Check the [README](README.md) for project overview.

[Back to Top](#architecture-guide)

</div>
