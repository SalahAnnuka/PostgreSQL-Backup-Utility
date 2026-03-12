# Migration Guide: v2.2 to v2.3

This document covers what changed between v2.2 and v2.3 and what you need to do when upgrading.

---

## Breaking Changes

### Module files renamed: .ps1 -> .psm1

All files in the `Modules\` folder now use the `.psm1` extension. You cannot mix v2.2 `.ps1` modules with the v2.3 main script, or vice versa.

**Action required**: Replace the entire `Modules\` folder with the v2.3 version. Do not copy individual files between versions.

### ModuleManager renamed to DependencyManager

The class and file previously called `ModuleManager` / `ModuleManager.ps1` is now `DependencyManager` / `DependencyManager.psm1`. Any external scripts or documentation referring to `[ModuleManager]` or `ModuleManager.ps1` need to be updated.

---

## Behaviour Changes

### TempRestorePath: empty now means no staging

**v2.2 behaviour**: An empty `TempRestorePath` silently fell back to the system `%TEMP%` folder. Every backup and restore created an intermediate copy of the file in `%TEMP%` even when this was unnecessary.

**v2.3 behaviour**: An empty `TempRestorePath` means no staging at all. `pg_dump` writes directly to `BackupDestinationPath`; `pg_restore` reads directly from the source file.

**Action required**: If you relied on the implicit `%TEMP%` staging, set `TempRestorePath` explicitly:
```json
{ "TempRestorePath": "C:\\Temp\\PostgresStaging" }
```
If you never needed staging (which is most users), leave it empty and enjoy the improved performance.

---

## Bug Fixes Included in v2.3

### IfExists now defaults to true

In v2.2, the default `config.json` shipped with `"IfExists": false`, which caused restores to fail with:
```
pg_restore: error: could not execute query: ERROR: database "MyDB" does not exist
```

This happened because `Clean: true` emits `DROP DATABASE MyDB;` before creating it. Without `IF EXISTS`, the DROP fails if the database does not yet exist.

In v2.3, the default is `"IfExists": true`. The recommended restore configuration is:
```json
{
  "CreateDatabase": true,
  "Clean":          true,
  "IfExists":       true
}
```

**Action required**: If your v2.2 `config.json` has `"IfExists": false` and you were working around restore failures, change it to `true`.

### Non-ASCII characters removed from all modules

v2.2 module files contained Unicode characters (em dashes `—`, arrows `->`, bullets `•`) inside PowerShell class bodies. PowerShell 5.1's class parser misreads these as type-name syntax, producing misleading errors like `Missing type name after '['`. All v2.3 modules are pure ASCII.

### Terminal window stays open on error

v2.2 batch files could close the terminal before the error message was readable. v2.3 batch files detect a non-zero PowerShell exit code and pause so the full error is visible.

---

## Configuration File Compatibility

Your existing `config.json` from v2.2 is compatible with v2.3 - no keys were removed or renamed. The only change you may want to make is:

```json
"IfExists": true      <- change from false to true if you had restore failures
"TempRestorePath": "" <- leave empty unless you specifically need staging
```

---

## Upgrade Steps

1. **Back up your current `config.json`** before replacing any files.
2. **Replace the entire tool folder** with the v2.3 package, or at minimum:
   - Replace `Restore-PostgresDatabases.ps1`
   - Replace `run.bat` and `RunAsAdmin.bat`
   - Replace the entire `Modules\` folder (all files, not just changed ones)
3. **Copy your backed-up `config.json`** back into the new folder.
4. **Edit `config.json`** to set `"IfExists": true` if it was `false`.
5. **Test** with `run.bat`.
