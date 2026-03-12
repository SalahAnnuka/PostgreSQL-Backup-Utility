# Configuration Guide
## PostgreSQL Backup & Restore Tool v2.3

---

## How Configuration Works

All settings live in a single `config.json` file in the tool's root directory. When the tool starts it reads the file, applies recognised values, and silently ignores everything else, including keys whose names begin with `_`. That convention is how inline comments work: any key whose name starts with `_` is treated as a human-readable annotation and is never validated or applied.

```json
"_restore": "---------- RESTORE BEHAVIOUR ----------",
"_restore1": "CreateDatabase: true  = pg_restore creates the DB itself",
"CreateDatabase": true
```

You can add as many `_whatever` keys as you like. Numbering them keeps them unique - duplicate keys in JSON are technically invalid and some editors will warn about them.

If `config.json` is missing entirely the tool creates a clean default copy on first run.

---

## Complete Reference

### Server Connection

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `Host` | string | `"localhost"` | Hostname or IP of the PostgreSQL server |
| `Port` | int | `5432` | TCP port |
| `Username` | string | `"postgres"` | Login role |
| `Password` | string | `""` | Plaintext password. Leave empty when using `UsePgPass` or environment variables |
| `Database` | string | `"postgres"` | Maintenance database used for admin connections. Do not set this to a database you intend to restore |
| `UseSSL` | bool | `false` | Enable SSL on the connection |
| `SSLMode` | string | `"prefer"` | One of: `disable` `allow` `prefer` `require` `verify-ca` `verify-full` |

**SSL quick guide:**

| `SSLMode` | When to use |
|-----------|-------------|
| `disable` | Local trusted network, maximum speed |
| `prefer` | Try SSL, fall back to plain (default) |
| `require` | SSL mandatory, certificate not verified |
| `verify-ca` | SSL + verify server cert was signed by a known CA |
| `verify-full` | SSL + verify CA + verify hostname matches cert |

---

### Authentication

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `UsePgPass` | bool | `false` | Read credentials from `%APPDATA%\postgresql\pgpass.conf` instead of the `Password` field |
| `PgPassPath` | string | `""` | Custom path to a `.pgpass` file. Empty = OS default location |
| `UseEnvironmentVariables` | bool | `false` | Read `PGHOST`, `PGPORT`, `PGUSER`, `PGPASSWORD` from the current environment |

Precedence: Environment variables -> `.pgpass` -> `Password` in config.

---

### Paths

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `BackupPath` | string | `"BackupsDestination"` | Folder scanned when looking for files to **restore** |
| `BackupDestinationPath` | string | `"BackupsDestination"` | Folder where **backup** files are written |
| `TempRestorePath` | string | `""` | Optional staging folder. See details below |
| `DeleteTempFilesAfterRestore` | bool | `true` | Remove staged copies after a successful restore (only relevant when `TempRestorePath` is set) |

Paths can be relative (resolved from the script's own directory) or absolute.

#### TempRestorePath - v2.3 Behaviour

**Empty (default and recommended)**: No staging copy is made.

- **Backup**: `pg_dump` writes the file directly to `BackupDestinationPath`. No temporary file is created and no move is needed when the backup completes.
- **Restore**: `pg_restore` reads the backup file directly from its source location in `BackupPath`. No copy is made to an intermediate location before the restore begins.

This is the correct behaviour for PostgreSQL operations. Unlike some other tools, `pg_dump` and `pg_restore` communicate with the server over the network protocol; they do not need a local staging copy of the file to work efficiently.

**Set to a path**: The staging behaviour from v2.2 is preserved for cases where it is genuinely needed, for example when the source is a slow or unreliable network share and you want to copy the file to fast local storage before starting the restore.

- **Backup**: `pg_dump` writes to the staging path first, then the file is moved to `BackupDestinationPath`.
- **Restore**: The backup file is copied to the staging path first, then `pg_restore` reads from there.

`DeleteTempFilesAfterRestore` only has any effect when `TempRestorePath` is set.

---

### Backup Format

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `BackupFormat` | string | `"custom"` | Output format for `pg_dump`. See table below |
| `CompressionLevel` | int | `0` | Compression 0-9. 0 = none / fastest, 9 = smallest / slowest. Applies to `custom` and `directory` formats only |
| `Jobs` | int | `1` | Parallel workers for backup and restore. Requires PostgreSQL 9.3+. Only effective with `custom` and `directory` formats |

**Format comparison:**

| `BackupFormat` | File type | Compressible | Parallel | Notes |
|----------------|-----------|:---:|:---:|-------|
| `custom` | Single binary | Yes | Yes | Recommended for most use cases |
| `tar` | Single `.tar` | No | No | Portable but slower to restore |
| `directory` | Folder of files | Yes | Yes | Best for databases over 100 GB |
| `plain` | `.sql` text | No | No | Human-readable; restored with `psql`, not `pg_restore` |

---

### Backup File Naming

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `IncludeTimestampInBackup` | bool | `true` | Append a `YYYYMMDD-HHmmss` timestamp to backup filenames |
| `BackupFileExtension` | string | `""` | Override the file extension written to disk. Empty = use the format default |

**Timestamp behaviour:**

```
IncludeTimestampInBackup: true   ->  MyDB-20260301-140000.backup
IncludeTimestampInBackup: false  ->  MyDB.backup   (overwrites previous backup!)
```

**Extension override:**

| `BackupFileExtension` | Written as | Uses format default? |
|-----------------------|------------|:---:|
| `""` (empty) | Format decides: custom -> `.backup`, plain -> `.sql`, tar -> `.tar` | Yes |
| `".backup"` | Always `.backup` regardless of format | No |
| `".dump"` | Always `.dump` | No |
| `".sql"` | Always `.sql` | No |

The restore side always detects the real format by reading the first bytes of the file (the `PGDMP` binary header), not by looking at the extension. A file named `.sql` that is actually a custom-format dump restores correctly with `pg_restore`. This makes the extension purely cosmetic.

---

### Restore Behaviour

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `CreateDatabase` | bool | `true` | Let `pg_restore` create the target database (`--create`). The tool connects to the maintenance `Database` and the backup recreates the target |
| `Clean` | bool | `true` | Drop objects before recreating them (`--clean`) |
| `IfExists` | bool | `true` | Use `DROP ... IF EXISTS` so restore does not fail when the object is absent. Always keep `true` when `Clean` is `true` |
| `NoOwner` | bool | `false` | Skip ownership restoration. Useful when restoring to a server where the original role names do not exist |
| `NoPrivileges` | bool | `false` | Skip `GRANT`/`REVOKE` statements |

**Common combinations:**

| Goal | `CreateDatabase` | `Clean` | `IfExists` |
|------|:---:|:---:|:---:|
| Full clean restore (recommended) | `true` | `true` | `true` |
| Restore into pre-existing empty DB | `false` | `false` | `true` |
| Merge data into existing DB | `false` | `false` | `false` |
| Cross-server (different owners) | `true` | `true` | `true` + `NoOwner: true` |

---

### Content Options

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `DataOnly` | bool | `false` | Backup/restore data rows only, no schema DDL |
| `SchemaOnly` | bool | `false` | Backup/restore schema DDL only, no data |

`DataOnly` and `SchemaOnly` are mutually exclusive.

---

### Object Filtering

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `IncludeExtensions` | bool | `true` | Include PostgreSQL extensions |
| `IncludeLargeObjects` | bool | `true` | Include large objects / BLOBs |
| `ExcludeTableData` | bool | `false` | Include table schemas but skip their row data |
| `ExcludeTables` | string[] | `[]` | Tables to skip. Accepts `schema.table` or bare `table` names |
| `ExcludeSchemas` | string[] | `["information_schema"]` | Schemas to skip |
| `IncludeSchemas` | string[] | `[]` | Whitelist. When non-empty only listed schemas are processed |

---

### Performance & Safety

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `StatementTimeout` | int | `0` | Maximum seconds for any single SQL statement. `0` = unlimited |
| `SingleTransaction` | bool | `false` | Wrap the entire restore in one transaction. Cannot be combined with `CreateDatabase: true` or `Jobs > 1` |
| `NoTablespaces` | bool | `false` | Ignore tablespace directives. Useful when restoring to a server with different tablespace paths |
| `Verbose` | bool | `false` | Log every command `pg_dump`/`pg_restore` executes |

---

### Post-Restore Maintenance

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `AnalyzeAfterRestore` | bool | `true` | Run `ANALYZE` to update query-planner statistics. Recommended; usually takes seconds |
| `VacuumAfterRestore` | bool | `false` | Run `VACUUM` to reclaim dead-tuple storage. Rarely needed after a clean restore |
| `ReindexAfterRestore` | bool | `false` | Rebuild all indexes. Only needed after a major-version upgrade or index corruption |

---

### Version Compatibility

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `PostgresVersion` | string | `""` | Expected server version string. Leave empty for auto-detection |
| `MinSupportedVersion` | int | `9` | Refuse to run against a server older than this major version |
| `MaxSupportedVersion` | int | `99` | Refuse to run against a server newer than this major version |

---

### Logging & Disk

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `LogsPath` | string | `"Logs"` | Where `.csv` log files are written. Relative to the script or absolute |
| `MinimumFreeSpaceGB` | int | `10` | The operation refuses to start if free space on the destination drive is below this value |

---

### Advanced

| Key | Type | Default | Description |
|-----|------|---------|-------------|
| `DisableTriggers` | bool | `false` | Suppress trigger execution during restore. Use with care - may silently break referential integrity |
| `OnErrorStop` | bool | `true` | Abort the entire restore on the first error. Recommended |
| `MaxRetries` | int | `3` | How many times to retry a failed operation |
| `RetryDelaySeconds` | int | `5` | Seconds to wait between retry attempts |

---

## Recipes

### Recommended production backup

```json
{
  "BackupFormat":            "custom",
  "CompressionLevel":        6,
  "IncludeTimestampInBackup": true,
  "BackupFileExtension":     "",
  "TempRestorePath":         "",
  "CreateDatabase":          true,
  "Clean":                   true,
  "IfExists":                true,
  "AnalyzeAfterRestore":     true
}
```

### Restore to a different server (no owner/privilege conflicts)

```json
{
  "CreateDatabase": true,
  "Clean":          true,
  "IfExists":       true,
  "NoOwner":        true,
  "NoPrivileges":   true
}
```

### Schema-only backup for version-controlled DDL

```json
{
  "BackupFormat":            "plain",
  "SchemaOnly":              true,
  "BackupFileExtension":     ".sql",
  "IncludeTimestampInBackup": false
}
```

### Large database with parallel workers

```json
{
  "BackupFormat":     "directory",
  "CompressionLevel": 3,
  "Jobs":             4
}
```

### Staging via TempRestorePath (network source scenario)

```json
{
  "BackupPath":       "\\\\nas-server\\pgbackups",
  "TempRestorePath":  "D:\\LocalStaging",
  "DeleteTempFilesAfterRestore": true
}
```

In this example the backup file lives on a network share. Setting `TempRestorePath` causes the tool to copy the file to `D:\LocalStaging` before running `pg_restore`, avoiding network I/O during the restore itself.

---

## Troubleshooting

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| `database does not exist` on restore | `IfExists: false` with `Clean: true` | Set `IfExists: true` |
| `already exists` errors on restore | `Clean: false` with leftover objects | Set `Clean: true` and `IfExists: true` |
| `role X does not exist` on restore | Original owner absent on target server | Set `NoOwner: true` and `NoPrivileges: true` |
| Restore slower than expected | `Jobs: 1` on a large DB | Increase `Jobs` (use `directory` or `custom` format) |
| `SingleTransaction` conflict error | `CreateDatabase: true` + `SingleTransaction: true` | These are incompatible; set `SingleTransaction: false` |
| No temp file created | Expected - `TempRestorePath` is empty by default | Set `TempRestorePath` only if you need staging |
