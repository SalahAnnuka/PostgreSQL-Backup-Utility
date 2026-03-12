using module .\Logger.psm1
using module .\RestoreConfiguration.psm1

class PostgresConnectionManager {
    [string]$PsqlPath
    [string]$PgDumpPath
    [string]$PgRestorePath
    [PostgresRestoreConfiguration]$Config
    [hashtable]$Tools

    PostgresConnectionManager([PostgresRestoreConfiguration]$Config, [hashtable]$Tools) {
        $this.Config        = $Config
        $this.Tools         = $Tools
        $this.PsqlPath      = $Tools.psql
        $this.PgDumpPath    = $Tools.pg_dump
        $this.PgRestorePath = $Tools.pg_restore
    }

    [object] ExecuteQuery([string]$Query, [string]$Database) {
        if (-not $Database) { $Database = $this.Config.Database }

        if ($this.Config.Password -and -not $this.Config.UsePgPass) {
            $env:PGPASSWORD = $this.Config.Password
        }

        try {
            $tempFile = [System.IO.Path]::GetTempFileName()
            $Query | Out-File $tempFile -Encoding UTF8

            $result = & $this.PsqlPath -h $this.Config.Host -p $this.Config.Port `
                -U $this.Config.Username -d $Database -f $tempFile -t -A 2>&1

            Remove-Item $tempFile -Force -ErrorAction SilentlyContinue

            if ($LASTEXITCODE -ne 0) {
                throw "Query execution failed: $($result -join "`n")"
            }

            return $result
        } catch {
            throw "Failed to execute query: $($_.Exception.Message)"
        } finally {
            Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
        }
    }

    [void] ExecuteCommand([string]$Command, [string]$Database) {
        if (-not $Database) { $Database = $this.Config.Database }

        if ($this.Config.Password -and -not $this.Config.UsePgPass) {
            $env:PGPASSWORD = $this.Config.Password
        }

        try {
            $result = & $this.PsqlPath -h $this.Config.Host -p $this.Config.Port `
                -U $this.Config.Username -d $Database -c $Command 2>&1

            if ($LASTEXITCODE -ne 0) {
                throw "Command execution failed: $($result -join "`n")"
            }
        } catch {
            throw "Failed to execute command: $($_.Exception.Message)"
        } finally {
            Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
        }
    }

    [System.Collections.ArrayList] ListDatabases() {
        [Logger]::Info("`n=== Scanning PostgreSQL Databases ===")

        $query = @"
SELECT
    datname,
    pg_database_size(datname) as size_bytes,
    pg_catalog.pg_get_userbyid(datdba) as owner,
    pg_encoding_to_char(encoding) as encoding
FROM pg_database
WHERE datistemplate = false
    AND datname NOT IN ('postgres', 'template0', 'template1')
ORDER BY datname;
"@

        try {
            $result    = $this.ExecuteQuery($query, $this.Config.Database)
            $databases = [System.Collections.ArrayList]::new()

            foreach ($line in $result) {
                if ([string]::IsNullOrWhiteSpace($line)) { continue }
                $parts = $line -split '\|'
                if ($parts.Count -ge 2) {
                    [void]$databases.Add(@{
                        Name     = $parts[0].Trim()
                        Size     = [long]$parts[1].Trim()
                        Owner    = if ($parts.Count -ge 3) { $parts[2].Trim() } else { '' }
                        Encoding = if ($parts.Count -ge 4) { $parts[3].Trim() } else { '' }
                    })
                }
            }

            [Logger]::Success("Found $($databases.Count) user database(s)")
            return $databases
        } catch {
            [Logger]::Error("Failed to list databases: $($_.Exception.Message)")
            throw
        }
    }

    [bool] DatabaseExists([string]$DatabaseName) {
        $escaped = $DatabaseName.Replace("'", "''")
        try {
            $result = $this.ExecuteQuery("SELECT 1 FROM pg_database WHERE datname = '$escaped';", $this.Config.Database)
            return ($result -and $result.Count -gt 0)
        } catch { return $false }
    }

    [void] DropDatabase([string]$DatabaseName) {
        [Logger]::Info("Dropping database: $DatabaseName")

        $escaped = $DatabaseName.Replace("'", "''")

        # Step 1: Revoke new connections so the application cannot reconnect in the window
        # between terminating existing connections and issuing DROP DATABASE.
        # Uses ExecuteCommand (-c flag) rather than ExecuteQuery (-f tempfile) to avoid
        # the PowerShell 5.1 UTF-8 BOM that Out-File -Encoding UTF8 prepends to temp files,
        # which causes psql to produce an ArgumentOutOfRangeException on empty result sets.
        try {
            $this.ExecuteCommand("REVOKE CONNECT ON DATABASE `"$DatabaseName`" FROM PUBLIC;", $this.Config.Database)
            [Logger]::Info("Revoked new connections to database")
        } catch {
            [Logger]::Warning("Could not revoke connections (non-fatal): $($_.Exception.Message)")
        }

        # Step 2: Terminate existing sessions - also uses ExecuteCommand (-c) for same reason.
        $terminateSQL = "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = '$escaped' AND pid <> pg_backend_pid();"
        try {
            $this.ExecuteCommand($terminateSQL, $this.Config.Database)
            [Logger]::Info("Terminated active connections to database")
        } catch {
            [Logger]::Warning("Could not terminate connections: $($_.Exception.Message)")
        }

        # Step 3: Drop.
        try {
            $this.ExecuteQuery("DROP DATABASE IF EXISTS `"$DatabaseName`";", $this.Config.Database) | Out-Null
            [Logger]::Success("Database dropped: $DatabaseName")
        } catch {
            [Logger]::Error("Failed to drop database ${DatabaseName}: $($_.Exception.Message)")
            throw
        }
    }

    [void] CreateDatabase([string]$DatabaseName, [string]$Owner, [string]$Encoding) {
        [Logger]::Info("Creating database: $DatabaseName")

        $sql = "CREATE DATABASE `"$DatabaseName`""
        if ($Owner -and -not $this.Config.NoOwner) { $sql += " OWNER = `"$Owner`"" }
        if ($Encoding) { $sql += " ENCODING = '$Encoding'" }
        $sql += ";"

        try {
            $this.ExecuteQuery($sql, $this.Config.Database) | Out-Null
            [Logger]::Success("Database created: $DatabaseName")
        } catch {
            [Logger]::Error("Failed to create database ${DatabaseName}: $($_.Exception.Message)")
            throw
        }
    }

    [void] AnalyzeDatabase([string]$DatabaseName) {
        [Logger]::Info("Running ANALYZE on: $DatabaseName")
        try { $this.ExecuteCommand('ANALYZE;', $DatabaseName); [Logger]::Success('ANALYZE completed') }
        catch { [Logger]::Warning("ANALYZE failed: $($_.Exception.Message)") }
    }

    [void] VacuumDatabase([string]$DatabaseName) {
        [Logger]::Info("Running VACUUM on: $DatabaseName")
        try { $this.ExecuteCommand('VACUUM;', $DatabaseName); [Logger]::Success('VACUUM completed') }
        catch { [Logger]::Warning("VACUUM failed: $($_.Exception.Message)") }
    }

    [void] ReindexDatabase([string]$DatabaseName) {
        [Logger]::Info("Running REINDEX on: $DatabaseName")
        try { $this.ExecuteQuery("REINDEX DATABASE `"$DatabaseName`";", $this.Config.Database) | Out-Null; [Logger]::Success('REINDEX completed') }
        catch { [Logger]::Warning("REINDEX failed: $($_.Exception.Message)") }
    }

    [hashtable] GetDatabaseInfo([string]$DatabaseName) {
        $escaped = $DatabaseName.Replace("'", "''")
        $query = @"
SELECT
    pg_database_size('$escaped') as size_bytes,
    (SELECT count(*) FROM pg_stat_user_tables WHERE schemaname NOT IN ('pg_catalog', 'information_schema')) as table_count,
    pg_catalog.pg_get_userbyid(datdba) as owner,
    pg_encoding_to_char(encoding) as encoding
FROM pg_database
WHERE datname = '$escaped';
"@
        try {
            $result = $this.ExecuteQuery($query, $this.Config.Database)
            if ($result -and $result.Count -gt 0 -and -not [string]::IsNullOrWhiteSpace($result[0])) {
                $parts = $result[0] -split '\|'
                if ($parts.Count -ge 4) {
                    return @{
                        Size       = [long]$parts[0].Trim()
                        TableCount = [int]$parts[1].Trim()
                        Owner      = $parts[2].Trim()
                        Encoding   = $parts[3].Trim()
                    }
                }
            }
            return $null
        } catch {
            [Logger]::Warning("Could not retrieve database info: $($_.Exception.Message)")
            return $null
        }
    }

    [string] GetServerVersion() {
        try {
            $result = $this.ExecuteQuery('SHOW server_version;', $this.Config.Database)
            if ($result -and $result.Count -gt 0) { return $result[0].Trim() }
            return 'Unknown'
        } catch { return 'Unknown' }
    }
}