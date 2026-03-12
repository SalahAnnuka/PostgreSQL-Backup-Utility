using module .\Logger.psm1
using module .\RestoreConfiguration.psm1
using module .\PostgresConnectionManager.psm1

class DatabaseBackupManager {
    [PostgresConnectionManager]$Connection
    [PostgresRestoreConfiguration]$Config
    [string]$PgDumpPath

    DatabaseBackupManager([PostgresConnectionManager]$Connection, [PostgresRestoreConfiguration]$Config) {
        $this.Connection = $Connection
        $this.Config     = $Config
        $this.PgDumpPath = $Connection.PgDumpPath
    }

    [string[]] BuildBackupArgs([string]$DatabaseName, [string]$OutputPath) {
        $args = [System.Collections.ArrayList]::new()

        [void]$args.Add('-h'); [void]$args.Add($this.Config.Host)
        [void]$args.Add('-p'); [void]$args.Add($this.Config.Port.ToString())
        [void]$args.Add('-U'); [void]$args.Add($this.Config.Username)
        [void]$args.Add('-d'); [void]$args.Add($DatabaseName)
        [void]$args.Add('-f'); [void]$args.Add($OutputPath)

        $formatCode = switch ($this.Config.BackupFormat) {
            'custom'    { 'c' }
            'tar'       { 't' }
            'directory' { 'd' }
            'plain'     { 'p' }
            default     { 'c' }
        }
        [void]$args.Add('-F'); [void]$args.Add($formatCode)

        if ($this.Config.BackupFormat -in @('custom', 'directory') -and $this.Config.CompressionLevel -ge 0) {
            [void]$args.Add('-Z'); [void]$args.Add($this.Config.CompressionLevel.ToString())
        }

        if ($this.Config.BackupFormat -eq 'directory' -and $this.Config.Jobs -gt 1) {
            [void]$args.Add('-j'); [void]$args.Add($this.Config.Jobs.ToString())
        }

        if ($this.Config.DataOnly)            { [void]$args.Add('--data-only') }
        if ($this.Config.SchemaOnly)          { [void]$args.Add('--schema-only') }
        if ($this.Config.CreateDatabase)      { [void]$args.Add('--create') }
        if ($this.Config.Clean)               { [void]$args.Add('--clean') }
        if ($this.Config.IfExists)            { [void]$args.Add('--if-exists') }
        if ($this.Config.NoOwner)             { [void]$args.Add('--no-owner') }
        if ($this.Config.NoPrivileges)        { [void]$args.Add('--no-privileges') }
        if (-not $this.Config.IncludeExtensions)   { [void]$args.Add('--no-extensions') }
        if (-not $this.Config.IncludeLargeObjects)  { [void]$args.Add('--no-blobs') }

        foreach ($table  in $this.Config.ExcludeTables)  { [void]$args.Add("--exclude-table=$table") }
        foreach ($schema in $this.Config.ExcludeSchemas) { [void]$args.Add("--exclude-schema=$schema") }
        foreach ($schema in $this.Config.IncludeSchemas) { [void]$args.Add("--schema=$schema") }

        if ($this.Config.Verbose) { [void]$args.Add('-v') }

        return $args.ToArray()
    }

    [void] BackupDatabase([string]$DatabaseName, [string]$OutputPath) {
        [Logger]::Info("`n=== Backing Up Database: $DatabaseName ===")

        if ($this.Config.Password -and -not $this.Config.UsePgPass) {
            $env:PGPASSWORD = $this.Config.Password
        }

        try {
            $args      = $this.BuildBackupArgs($DatabaseName, $OutputPath)
            $startTime = Get-Date

            [Logger]::Info("Command: $($this.PgDumpPath) $($args -join ' ')")
            [Logger]::Info("Output:  $OutputPath")
            [Logger]::Info("Format:  $($this.Config.BackupFormat)  Compression: $($this.Config.CompressionLevel)")

            $output   = & $this.PgDumpPath $args 2>&1
            $exitCode = $LASTEXITCODE
            $duration = (Get-Date) - $startTime

            if ($exitCode -ne 0) {
                [Logger]::Error("Backup failed with exit code: $exitCode")
                if ($output) { [Logger]::Error($output -join "`n") }
                throw 'pg_dump failed'
            }

            if (-not (Test-Path $OutputPath)) {
                throw "Backup file was not created: $OutputPath"
            }

            $fileSizeMB = [math]::Round((Get-Item $OutputPath).Length / 1MB, 2)
            [Logger]::Success('Backup completed successfully')
            [Logger]::Info("Duration: $($duration.ToString('hh\:mm\:ss'))")
            [Logger]::Info("File size: $fileSizeMB MB")

            if ($this.Config.Verbose -and $output) {
                [Logger]::Info('pg_dump output:')
                [Logger]::Info($output -join "`n")
            }
        } catch {
            [Logger]::Error("Backup failed: $($_.Exception.Message)")
            throw
        } finally {
            Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
        }
    }

    [void] BackupDatabaseWithRetry([string]$DatabaseName, [string]$OutputPath) {
        $attempt     = 1
        $maxAttempts = $this.Config.MaxRetries

        while ($attempt -le $maxAttempts) {
            try {
                if ($attempt -gt 1) {
                    [Logger]::Info("Retry attempt $attempt of $maxAttempts...")
                    Start-Sleep -Seconds $this.Config.RetryDelaySeconds
                }
                $this.BackupDatabase($DatabaseName, $OutputPath)
                return
            } catch {
                [Logger]::Warning("Attempt $attempt failed: $($_.Exception.Message)")
                if ($attempt -eq $maxAttempts) { [Logger]::Error('All retry attempts exhausted'); throw }
                $attempt++
            }
        }
    }

    [hashtable] GetBackupMetadata([string]$DatabaseName) {
        $dbInfo = $this.Connection.GetDatabaseInfo($DatabaseName)
        return @{
            DatabaseName     = $DatabaseName
            BackupDate       = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
            DatabaseSize     = if ($dbInfo) { $dbInfo.Size }       else { 0 }
            TableCount       = if ($dbInfo) { $dbInfo.TableCount }  else { 0 }
            Owner            = if ($dbInfo) { $dbInfo.Owner }       else { '' }
            Encoding         = if ($dbInfo) { $dbInfo.Encoding }    else { '' }
            ServerVersion    = $this.Connection.GetServerVersion()
            BackupFormat     = $this.Config.BackupFormat
            CompressionLevel = $this.Config.CompressionLevel
        }
    }

    [void] SaveBackupMetadata([hashtable]$Metadata, [string]$BackupPath) {
        $metadataPath = "$BackupPath.metadata.json"
        try {
            $Metadata | ConvertTo-Json -Depth 10 | Set-Content $metadataPath -Encoding UTF8
            [Logger]::Info("Metadata saved: $metadataPath")
        } catch {
            [Logger]::Warning("Could not save metadata: $($_.Exception.Message)")
        }
    }
}