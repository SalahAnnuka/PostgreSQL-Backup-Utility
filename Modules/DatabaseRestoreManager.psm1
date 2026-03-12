using module .\Logger.psm1
using module .\RestoreConfiguration.psm1
using module .\PostgresConnectionManager.psm1
using module .\FileOperationsManager.psm1

class DatabaseRestoreManager {
    [PostgresConnectionManager]$Connection
    [PostgresRestoreConfiguration]$Config
    [string]$PgRestorePath
    [string]$PsqlPath

    DatabaseRestoreManager([PostgresConnectionManager]$Connection, [PostgresRestoreConfiguration]$Config) {
        $this.Connection    = $Connection
        $this.Config        = $Config
        $this.PgRestorePath = $Connection.PgRestorePath
        $this.PsqlPath      = $Connection.PsqlPath
    }

    [string[]] BuildRestoreArgs([string]$BackupPath, [string]$DatabaseName) {
        $args = [System.Collections.ArrayList]::new()

        [void]$args.Add('-h'); [void]$args.Add($this.Config.Host)
        [void]$args.Add('-p'); [void]$args.Add($this.Config.Port.ToString())
        [void]$args.Add('-U'); [void]$args.Add($this.Config.Username)
        [void]$args.Add('-d')
        # When --create is used pg_restore connects to the maintenance DB to create the target.
        [void]$args.Add($(if ($this.Config.CreateDatabase) { $this.Config.Database } else { $DatabaseName }))

        if ($this.Config.Jobs -gt 1)         { [void]$args.Add('-j'); [void]$args.Add($this.Config.Jobs.ToString()) }
        if ($this.Config.DataOnly)           { [void]$args.Add('--data-only') }
        if ($this.Config.SchemaOnly)         { [void]$args.Add('--schema-only') }
        if ($this.Config.CreateDatabase)     { [void]$args.Add('--create') }
        if ($this.Config.Clean)              { [void]$args.Add('--clean') }
        if ($this.Config.IfExists)           { [void]$args.Add('--if-exists') }
        if ($this.Config.NoOwner)            { [void]$args.Add('--no-owner') }
        if ($this.Config.NoPrivileges)       { [void]$args.Add('--no-privileges') }
        if ($this.Config.SingleTransaction)  { [void]$args.Add('--single-transaction') }
        if ($this.Config.OnErrorStop)        { [void]$args.Add('--exit-on-error') }
        if ($this.Config.NoTablespaces)      { [void]$args.Add('--no-tablespaces') }
        if ($this.Config.DisableTriggers)    { [void]$args.Add('--disable-triggers') }
        if ($this.Config.Verbose)            { [void]$args.Add('-v') }

        [void]$args.Add($BackupPath)
        return $args.ToArray()
    }

    [void] RestoreDatabase([string]$BackupPath, [string]$DatabaseName, [string]$BackupFormat) {
        [Logger]::Info("`n=== Restoring Database: $DatabaseName ===")
        [Logger]::Info("Backup file: $BackupPath")
        [Logger]::Info("Format:      $BackupFormat")

        if ($this.Config.Password -and -not $this.Config.UsePgPass) {
            $env:PGPASSWORD = $this.Config.Password
        }

        try {
            if ($BackupFormat -eq 'plain') {
                $this.RestorePlainSQL($BackupPath, $DatabaseName)
            } else {
                $this.RestoreCustomFormat($BackupPath, $DatabaseName)
            }
            $this.PerformPostRestoreOperations($DatabaseName)
        } catch {
            [Logger]::Error("Restore failed: $($_.Exception.Message)")
            throw
        } finally {
            Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
        }
    }

    [void] RestoreCustomFormat([string]$BackupPath, [string]$DatabaseName) {
        $args      = $this.BuildRestoreArgs($BackupPath, $DatabaseName)
        $startTime = Get-Date

        [Logger]::Info("Restore command: $($this.PgRestorePath) $($args -join ' ')")
        if ($this.Config.Jobs -gt 1) { [Logger]::Info("Parallel jobs: $($this.Config.Jobs)") }

        $output   = & $this.PgRestorePath $args 2>&1
        $exitCode = $LASTEXITCODE
        $duration = (Get-Date) - $startTime

        if ($exitCode -ne 0) {
            $hasErrors = $output | Where-Object { $_ -match 'error|ERROR' }
            if ($hasErrors -and $this.Config.OnErrorStop) {
                [Logger]::Error('Restore failed with errors')
                if ($output) { [Logger]::Error($output -join "`n") }
                throw 'pg_restore failed'
            } elseif ($hasErrors) {
                [Logger]::Warning('Restore completed with warnings')
            }
        }

        [Logger]::Success('Restore completed')
        [Logger]::Info("Duration: $($duration.ToString('hh\:mm\:ss'))")

        if ($this.Config.Verbose -and $output) {
            [Logger]::Info('pg_restore output:')
            [Logger]::Info($output -join "`n")
        }
    }

    [void] RestorePlainSQL([string]$BackupPath, [string]$DatabaseName) {
        [Logger]::Info('Using psql for plain SQL restore...')

        # Plain SQL restore requires the target DB to exist beforehand.
        if (-not $this.Connection.DatabaseExists($DatabaseName)) {
            [Logger]::Info("Target database '$DatabaseName' does not exist  -  creating it...")
            try {
                $this.Connection.CreateDatabase($DatabaseName, '', 'UTF8')
                [Logger]::Success("Database '$DatabaseName' created")
            } catch {
                throw "Failed to create database '$DatabaseName' before plain SQL restore: $($_.Exception.Message)"
            }
        }

        $startTime = Get-Date
        $output    = & $this.PsqlPath -h $this.Config.Host -p $this.Config.Port `
            -U $this.Config.Username -d $DatabaseName -f $BackupPath 2>&1
        $exitCode  = $LASTEXITCODE
        $duration  = (Get-Date) - $startTime

        if ($exitCode -ne 0) {
            if ($output) { [Logger]::Error($output -join "`n") }
            if ($this.Config.OnErrorStop) {
                throw "psql restore failed with exit code $exitCode"
            } else {
                [Logger]::Warning("psql finished with warnings (exit code $exitCode)")
            }
        }

        [Logger]::Success('Restore completed')
        [Logger]::Info("Duration: $($duration.ToString('hh\:mm\:ss'))")

        if ($this.Config.Verbose -and $output) {
            [Logger]::Info('psql output:')
            [Logger]::Info($output -join "`n")
        }
    }

    [void] PerformPostRestoreOperations([string]$DatabaseName) {
        [Logger]::Info("`n=== Post-Restore Operations ===")

        if ($this.Config.AnalyzeAfterRestore) { $this.Connection.AnalyzeDatabase($DatabaseName) }
        if ($this.Config.VacuumAfterRestore)  { $this.Connection.VacuumDatabase($DatabaseName) }
        if ($this.Config.ReindexAfterRestore) { $this.Connection.ReindexDatabase($DatabaseName) }

        if (-not ($this.Config.AnalyzeAfterRestore -or $this.Config.VacuumAfterRestore -or $this.Config.ReindexAfterRestore)) {
            [Logger]::Info('No post-restore operations configured')
        }
    }

    [void] RestoreDatabaseWithRetry([string]$BackupPath, [string]$DatabaseName, [string]$BackupFormat) {
        $attempt     = 1
        $maxAttempts = $this.Config.MaxRetries

        while ($attempt -le $maxAttempts) {
            try {
                if ($attempt -gt 1) {
                    [Logger]::Info("Retry attempt $attempt of $maxAttempts...")
                    Start-Sleep -Seconds $this.Config.RetryDelaySeconds

                    if (-not $this.Config.CreateDatabase -and $this.Connection.DatabaseExists($DatabaseName)) {
                        [Logger]::Info('Dropping database before retry...')
                        $this.Connection.DropDatabase($DatabaseName)
                    }
                }
                $this.RestoreDatabase($BackupPath, $DatabaseName, $BackupFormat)
                return
            } catch {
                [Logger]::Warning("Attempt $attempt failed: $($_.Exception.Message)")
                if ($attempt -eq $maxAttempts) { [Logger]::Error('All retry attempts exhausted'); throw }
                $attempt++
            }
        }
    }

    [void] ValidateBackup([string]$BackupPath) {
        [Logger]::Info("`n=== Validating Backup File ===")

        if (-not (Test-Path $BackupPath)) { throw "Backup file not found: $BackupPath" }

        $size   = (Get-Item $BackupPath).Length
        if ($size -eq 0) { throw 'Backup file is empty' }

        [Logger]::Success("Backup file exists ($([math]::Round($size / 1MB, 2)) MB)")

        # Validate binary formats by listing their contents
        $format = (New-Object FileOperationsManager($this.Config, '')).DetectBackupFormat($BackupPath)
        if ($format -in @('custom', 'tar')) {
            try {
                if ($this.Config.Password -and -not $this.Config.UsePgPass) {
                    $env:PGPASSWORD = $this.Config.Password
                }
                $output = & $this.PgRestorePath -l $BackupPath 2>&1
                if ($LASTEXITCODE -eq 0) {
                    [Logger]::Success('Backup format verified (pg_restore -l passed)')
                } else {
                    [Logger]::Warning("Could not validate backup format: $($output -join "`n")")
                }
            } catch {
                [Logger]::Warning("Could not validate backup: $($_.Exception.Message)")
            } finally {
                Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
            }
        }
    }
}