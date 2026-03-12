# Troubleshooting Guide
## PostgreSQL Backup & Restore Tool v2.3

---

## Table of Contents

1. [Quick Diagnosis](#quick-diagnosis)
2. [Module and Startup Issues](#module-and-startup-issues)
3. [Installation Issues](#installation-issues)
4. [Connection Issues](#connection-issues)
5. [Backup Issues](#backup-issues)
6. [Restore Issues](#restore-issues)
7. [Configuration Issues](#configuration-issues)
8. [Performance Issues](#performance-issues)
9. [Disk Space Issues](#disk-space-issues)
10. [Permission Issues](#permission-issues)
11. [Advanced Troubleshooting](#advanced-troubleshooting)

---

## Quick Diagnosis

When something goes wrong:

1. **Read the full error message.** v2.3 batch files keep the window open on failure - scroll up to see the complete output above the exit code line.
2. **Check the log file** in `Logs\` - the CSV log contains a full timestamped trace of what happened.
3. **Verify `config.json`** syntax and values.
4. **Test connection manually**: `psql -h localhost -p 5432 -U postgres -d postgres`
5. **Find your error below** and follow the solution.

---

## Module and Startup Issues

### Issue: "Unable to find type [ClassName]"

**Error Message:**
```
Unable to find type [Logger].
Unable to find type [PostgresRestoreConfiguration].
```

**Cause:** A `.psm1` module file is missing from the `Modules\` folder. In v2.3 each module declares its own `using module` dependencies. If any `.psm1` file is absent, every module that depends on it fails to parse with this error.

**Solution 1:** Verify all 12 module files are present:
```powershell
Get-ChildItem Modules\ -Filter *.psm1 | Select-Object Name
```

You should see all of these:
```
RestoreConfiguration.psm1
Logger.psm1
InteractiveDatabaseSelector.psm1
DependencyManager.psm1
ConfigurationManager.psm1
PostgresConnectionManager.psm1
FileOperationsManager.psm1
DatabaseRestoreManager.psm1
DatabaseBackupManager.psm1
RestoreOrchestrator.psm1
BackupOrchestrator.psm1
PostgresVersionInfo.psm1
```

**Solution 2:** If you are upgrading from v2.2, note that all module files now use the `.psm1` extension. Old `.ps1` files in `Modules\` are not compatible with v2.3.

**Solution 3:** Re-extract the full v2.3 package over the tool directory.

---

### Issue: "Missing type name after '['" or "Unexpected token"

**Error Message:**
```
At Modules\SomeModule.psm1:N char:N
Missing type name after '['.
```

**Cause:** Non-ASCII characters in a `.psm1` file. PowerShell's class parser is sensitive to Unicode characters (em dashes, curly quotes, arrows, bullets) embedded in strings within class bodies. A single non-ASCII character can cause cascading parse errors across an entire file.

**Solution:** Verify the affected file contains only ASCII characters:
```powershell
python -c "
data = open('Modules\SomeModule.psm1','rb').read()
bad = [(i, data[:i].count(b'\n')+1, b) for i, b in enumerate(data) if b > 127]
for _, line, byte in bad: print(f'Line {line}: byte 0x{byte:02x}')
"
```

If any non-ASCII bytes are found, replace the file with the clean version from the v2.3 package.

---

### Issue: Window closes immediately with no output

**Cause:** The main script failed before writing any output to the console. This is usually a `using module` resolution failure.

**Solution 1:** Run from inside a PowerShell window so the output stays visible:
```powershell
cd C:\PostgresBackupTool
PowerShell.exe -NoProfile -ExecutionPolicy Bypass -File "Restore-PostgresDatabases.ps1"
```

**Solution 2:** v2.3 batch files pause on non-zero exit codes. If your `run.bat` does not show:
```
----------------------------------------
PowerShell exited with error code: 1
----------------------------------------
```
...you may be running an old v2.2 batch file. Replace it with the v2.3 version.

---

### Issue: Script runs but modules from v2.2 are still dot-sourced

**Symptom:** Tool appears to load but behaviour is inconsistent; classes are not found at runtime.

**Cause:** You are running the v2.3 main script (`Restore-PostgresDatabases.ps1`) against the v2.2 Modules folder, or vice versa.

**Solution:** Ensure both the main script and all files in `Modules\` are from the same v2.3 release. Do not mix files between versions.

---

## Installation Issues

### Issue: "PowerShell script is not digitally signed"

**Error:**
```
File cannot be loaded because running scripts is disabled on this system
```

**Solution:** The provided `run.bat` already includes `-ExecutionPolicy Bypass`. If you are launching the `.ps1` directly, add it:
```powershell
PowerShell.exe -NoProfile -ExecutionPolicy Bypass -File "Restore-PostgresDatabases.ps1"
```

Or unblock the downloaded files:
```powershell
Get-ChildItem -Recurse | Unblock-File
```

---

### Issue: "PostgreSQL tools not found"

**Cause:** `pg_dump`, `pg_restore`, and `psql` are not on the system PATH.

The `DependencyManager` will detect this and guide you through your options interactively. If you prefer to resolve it manually:

**Find an existing installation:**
```powershell
Get-ChildItem "C:\Program Files\PostgreSQL" -Recurse -Filter "pg_dump.exe" -ErrorAction SilentlyContinue
```

**Add to PATH for the current session:**
```powershell
$env:Path += ";C:\Program Files\PostgreSQL\16\bin"
```

**Add to PATH permanently:**
1. Press `Win + R`, type `sysdm.cpl`
2. Advanced tab -> Environment Variables
3. Under User variables, select Path -> Edit -> New
4. Add the bin path (e.g., `C:\Program Files\PostgreSQL\16\bin`)
5. Click OK and restart PowerShell

---

## Connection Issues

### Issue: "Connection refused"

**Error:**
```
could not connect to server: Connection refused
Is the server running on host "localhost" and accepting TCP/IP connections on port 5432?
```

**Solution 1:** Check if PostgreSQL is running:
```powershell
Get-Service -Name "postgresql*"
```

**Solution 2:** Start the service:
```powershell
Start-Service -Name "postgresql-x64-16"
```

**Solution 3:** Verify the host and port in `config.json` match your server.

**Solution 4:** Test manually to confirm whether the issue is with the tool or with PostgreSQL itself:
```powershell
psql -h localhost -p 5432 -U postgres -d postgres
```

---

### Issue: "Authentication failed"

**Error:**
```
FATAL: password authentication failed for user "postgres"
```

**Solution 1:** Check credentials in `config.json`. Remove any extra spaces around the password value.

**Solution 2:** Test manually:
```powershell
psql -h localhost -p 5432 -U postgres
```

**Solution 3:** Use a `.pgpass` file instead:

Create `%APPDATA%\postgresql\pgpass.conf`:
```
localhost:5432:*:postgres:YourPassword
```

Update `config.json`:
```json
{
  "UsePgPass": true,
  "Password":  ""
}
```

---

### Issue: "SSL connection failed"

**Solution 1:** Disable SSL for local connections:
```json
{ "UseSSL": false, "SSLMode": "disable" }
```

**Solution 2:** Use a less strict SSL mode:
```json
{ "UseSSL": true, "SSLMode": "require" }
```

---

## Backup Issues

### Issue: "Backup failed with exit code 1"

Check the verbose output by setting `"Verbose": true` in `config.json`. This prints the full `pg_dump` command and output. Common sub-causes:

- **Permission denied**: The PostgreSQL user lacks read access to the database. Grant `CONNECT` and `SELECT` on all tables.
- **Database does not exist**: The database was deleted between the listing and the backup. Refresh by restarting the tool.
- **Disk full**: The backup destination ran out of space. See [Disk Space Issues](#disk-space-issues).

---

### Issue: Backup file is corrupt or unreadable

**Solution 1:** Verify the file:
```powershell
& "C:\Program Files\PostgreSQL\16\bin\pg_restore" -l "BackupsDestination\mydb.backup"
```

If this fails, the backup was not written cleanly.

**Solution 2:** Delete the corrupt file, ensure enough disk space, and run the backup again.

---

### Issue: Backup takes too long

```json
{
  "CompressionLevel": 0,
  "Jobs":             4,
  "BackupFormat":     "custom"
}
```

For very large databases (100 GB+), switch to directory format which supports parallel backup more efficiently:
```json
{
  "BackupFormat":     "directory",
  "CompressionLevel": 3,
  "Jobs":             8
}
```

---

## Restore Issues

### Issue: "Database does not exist" during restore

**Error:**
```
pg_restore: error: could not execute query: ERROR: database "MyDB" does not exist
```

**Cause:** `Clean: true` without `IfExists: true`. The `--clean` flag tries to `DROP DATABASE MyDB;` before recreating it. If the database does not exist yet, the DROP fails.

**Solution:**
```json
{
  "CreateDatabase": true,
  "Clean":          true,
  "IfExists":       true
}
```

This is the recommended configuration. `IfExists: true` causes the DROP to use `IF EXISTS`, which is a no-op when the database does not yet exist.

---

### Issue: "Cannot DROP database - other users connected"

**Error:**
```
ERROR: database "MyDB" is being accessed by other users
```

**Solution 1:** The tool already attempts to terminate active connections before dropping. If it fails, terminate them manually:
```sql
SELECT pg_terminate_backend(pid)
FROM pg_stat_activity
WHERE datname = 'MyDB'
  AND pid <> pg_backend_pid();
```

**Solution 2:** Use the Rename option to restore into a different database name, avoiding the conflict entirely.

---

### Issue: "Relation already exists" errors during restore

**Error:**
```
pg_restore: error: could not execute query: ERROR: relation "table_name" already exists
```

**Cause:** Restoring into an existing non-empty database without `Clean: true`.

**Solution:**
```json
{
  "Clean":    true,
  "IfExists": true
}
```

---

### Issue: Restore succeeds but application cannot connect

**Check extensions:**
```sql
\dx
```

Reinstall missing ones:
```sql
CREATE EXTENSION IF NOT EXISTS postgis;
```

**Check ownership:**
```sql
REASSIGN OWNED BY old_owner TO new_owner;
```

**Check privileges:**
```sql
GRANT ALL PRIVILEGES ON DATABASE mydb TO app_user;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO app_user;
```

**Run ANALYZE:**
If `AnalyzeAfterRestore` was not enabled, run it now:
```sql
ANALYZE;
```

---

### Issue: TempRestorePath - unexpected staging behaviour

**Symptom in v2.2:** Leaving `TempRestorePath` empty caused the tool to silently use `%TEMP%` as a staging area, which was slow and used extra disk space.

**v2.3 behaviour:** An empty `TempRestorePath` means no staging at all. The backup file is read and written directly. If you see staging activity you did not expect, check whether `TempRestorePath` has been set to a path in `config.json`.

**If you want the staging behaviour:** Set `TempRestorePath` explicitly:
```json
{ "TempRestorePath": "D:\\PostgresTemp" }
```

**If you do not want staging:** Leave it empty (the default):
```json
{ "TempRestorePath": "" }
```

---

## Configuration Issues

### Issue: "Invalid JSON" or config fails to load

**Solution 1:** Validate the file at https://jsonlint.com

**Common mistakes:**

Trailing comma (last item in object cannot have a comma):
```json
// Wrong
{ "Host": "localhost", "Port": 5432, }

// Correct
{ "Host": "localhost", "Port": 5432 }
```

Missing comma between items:
```json
// Wrong
{ "Host": "localhost"  "Port": 5432 }

// Correct
{ "Host": "localhost", "Port": 5432 }
```

**Solution 2:** Delete `config.json`. The tool will create a fresh default copy on next launch.

---

### Issue: Incompatible configuration options

| Combination | Error | Fix |
|-------------|-------|-----|
| `CreateDatabase: true` + `SingleTransaction: true` | These are mutually exclusive | Set `SingleTransaction: false` |
| `Jobs > 1` + `SingleTransaction: true` | Cannot parallelize a single transaction | Set `SingleTransaction: false` or `Jobs: 1` |
| `DataOnly: true` + `SchemaOnly: true` | Produces an empty backup | Choose one or neither |

---

## Performance Issues

### High CPU during backup/restore

This is normal when `CompressionLevel` is high or `Jobs` is greater than 1. To reduce CPU impact:
```json
{ "CompressionLevel": 3, "Jobs": 2 }
```

Schedule operations during off-hours.

### High disk I/O

Move the backup destination to a faster drive. If `TempRestorePath` is configured, move it to SSD:
```json
{
  "BackupDestinationPath": "D:\\Backups",
  "TempRestorePath":       "D:\\Temp"
}
```

If `TempRestorePath` is empty, no extra I/O happens for staging, so only the destination path matters.

---

## Disk Space Issues

### Issue: "Insufficient disk space"

**Error:**
```
Insufficient disk space! Need: 15.50 GB | Available: 5.20 GB
```

**Solution 1:** Change the backup destination to a drive with more space:
```json
{ "BackupDestinationPath": "E:\\Backups" }
```

**Solution 2:** Reduce the safety buffer:
```json
{ "MinimumFreeSpaceGB": 5 }
```

**Solution 3:** Delete old backup files from `BackupsDestination`.

**Note on temp space in v2.3:** When `TempRestorePath` is empty (the default), no staging copy is created, so the space check only needs to account for the final backup file rather than the file plus a staging copy. This halves the disk space requirement compared to a configuration that uses staging.

---

## Permission Issues

### Issue: "Access denied" writing backup files

**Solution 1:** Run as administrator via `RunAsAdmin.bat`.

**Solution 2:** Change the destination to a path your user owns:
```json
{ "BackupDestinationPath": "C:\\Users\\YourUsername\\Documents\\Backups" }
```

**Solution 3:** Grant permissions to the current folder:
```powershell
$path = "C:\PostgresBackupTool\BackupsDestination"
$acl  = Get-Acl $path
$rule = New-Object System.Security.AccessControl.FileSystemAccessRule("$env:USERNAME","FullControl","Allow")
$acl.SetAccessRule($rule)
Set-Acl $path $acl
```

---

## Advanced Troubleshooting

### Enable Verbose Mode

```json
{ "Verbose": true }
```

This prints every `pg_dump` and `pg_restore` argument and the complete tool output to both the console and the log file.

### Check PostgreSQL Server Logs

```powershell
Get-ChildItem "C:\Program Files\PostgreSQL\16\data\log" -Filter "*.log" |
    Sort-Object LastWriteTime -Descending |
    Select-Object -First 1 |
    Get-Content -Tail 50
```

### Test Tools Directly

```powershell
# Test version detection
psql --version
pg_dump --version
pg_restore --version

# Test a manual backup
pg_dump -h localhost -p 5432 -U postgres -F custom -f test.backup mydb

# Test a manual restore
pg_restore -h localhost -p 5432 -U postgres -d postgres --create --clean --if-exists test.backup
```

If manual commands fail, the issue is with PostgreSQL or your credentials, not the tool.

### Collect Diagnostic Information

When reporting an issue, include:

1. **Exact error message** (full text, not paraphrased)
2. **Log file** from `Logs\` (redact the password field)
3. **PostgreSQL version**: `psql --version`
4. **PowerShell version**: `$PSVersionTable.PSVersion`
5. **Windows version**: `[System.Environment]::OSVersion.Version`
6. **config.json** with `"Password": "***REDACTED***"`

---

## Common Error Reference

| Error | Cause | Solution |
|-------|-------|----------|
| "Unable to find type [X]" | Missing `.psm1` module file | Verify all 12 `.psm1` files exist in Modules\ |
| "Missing type name after '['" | Non-ASCII characters in a `.psm1` file | Replace the file with the clean v2.3 version |
| "Connection refused" | PostgreSQL not running | Start the PostgreSQL service |
| "Authentication failed" | Wrong credentials | Check username/password in config.json |
| "database does not exist" on restore | `IfExists: false` with `Clean: true` | Set `IfExists: true` |
| "Cannot DROP - other users" | Active connections | Terminate connections first |
| "Insufficient disk space" | Backup destination full | Free space or change destination |
| "Invalid JSON" | config.json syntax error | Validate JSON; fix trailing/missing commas |
| "Access denied" writing files | Windows file permissions | Run as administrator |
| Window closes immediately | Module load failure | Run from a PowerShell window to see the error |

---

<div align="center">

**Still stuck?** Review the [Configuration Guide](CONFIGURATION_GUIDE.md) or [Architecture Guide](ARCHITECTURE.md).

[Back to Top](#troubleshooting-guide)

</div>
