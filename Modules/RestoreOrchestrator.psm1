using module .\Logger.psm1
using module .\RestoreConfiguration.psm1
using module .\InteractiveDatabaseSelector.psm1
using module .\PostgresConnectionManager.psm1
using module .\FileOperationsManager.psm1
using module .\DatabaseRestoreManager.psm1

class RestoreOrchestrator {
    [PostgresRestoreConfiguration]$Config
    [string]$ScriptPath
    [PostgresConnectionManager]$Connection
    [FileOperationsManager]$FileOps
    [DatabaseRestoreManager]$RestoreManager
    [InteractiveDatabaseSelector]$Selector

    RestoreOrchestrator([PostgresRestoreConfiguration]$Config, [string]$ScriptPath, [hashtable]$Tools) {
        $this.Config         = $Config
        $this.ScriptPath     = $ScriptPath
        $this.Connection     = [PostgresConnectionManager]::new($Config, $Tools)
        $this.FileOps        = [FileOperationsManager]::new($Config, $ScriptPath)
        $this.RestoreManager = [DatabaseRestoreManager]::new($this.Connection, $Config)
        $this.Selector       = [InteractiveDatabaseSelector]::new()
    }

    [void] Execute() {
        try {
            $backupFiles = $this.FileOps.GetBackupFiles()

            if ($backupFiles.Count -eq 0) {
                [Logger]::Error('No backup files found. Please place backup files in the configured directory.')
                throw 'No backup files available'
            }

            foreach ($file in $backupFiles) {
                $this.Selector.AddDatabase($file.BaseName, $file.FullName, $file.Length)
            }

            if (-not $this.Selector.SelectDatabases('restore')) {
                [Logger]::Warning('Operation cancelled by user')
                return
            }

            $selectedDatabases = $this.Selector.GetSelectedDatabases()

            if (-not $this.Selector.ShowFinalConfirmation('restore')) {
                [Logger]::Warning('Operation cancelled by user')
                return
            }

            $successCount = 0
            $failCount    = 0

            foreach ($dbItem in $selectedDatabases) {
                try {
                    $this.RestoreSingleDatabase($dbItem)
                    $successCount++
                } catch {
                    [Logger]::Error("Failed to restore $($dbItem.DisplayName): $($_.Exception.Message)")
                    $failCount++
                }
            }

            [Logger]::Prompt("`n========================================")
            [Logger]::Prompt('         RESTORE SUMMARY                ')
            [Logger]::Prompt('========================================')
            [Logger]::Success("Successful: $successCount")
            if ($failCount -gt 0) { [Logger]::Error("Failed: $failCount") }
            [Logger]::Prompt('========================================')

        } catch {
            [Logger]::Error("Restore orchestration failed: $($_.Exception.Message)")
            throw
        }
    }

    [void] RestoreSingleDatabase([DatabaseItem]$DbItem) {
        $backupPath   = $DbItem.FilePath
        $databaseName = $DbItem.TargetDatabaseName
        $displayName  = $DbItem.DisplayName

        [Logger]::Prompt("`n========================================")
        [Logger]::Prompt("Restoring: $displayName")
        if ($displayName -ne $databaseName) { [Logger]::Info("Target database: $databaseName") }
        [Logger]::Prompt('========================================')

        $workingPath = $null

        try {
            # Detect format from file header
            $backupFormat = $this.FileOps.DetectBackupFormat($backupPath)
            [Logger]::Info("Detected backup format: $backupFormat")

            # Validate the backup file
            $this.RestoreManager.ValidateBackup($backupPath)

            # Disk space check against the script drive
            $targetDrive = Split-Path -Qualifier $this.ScriptPath
            if (-not $targetDrive) { $targetDrive = $env:SystemDrive }
            $fileSize = (Get-Item $backupPath).Length
            if (-not $this.FileOps.CheckDiskSpace($targetDrive, $fileSize * 3)) {
                throw 'Insufficient disk space for restore operation'
            }

            # Resolve working path: direct source OR staged copy
            $workingPath = $this.FileOps.ResolveRestoreWorkingPath($backupPath)

            # Handle existing database before restore
            if ($this.Connection.DatabaseExists($databaseName)) {
                [Logger]::Warning("Database '$databaseName' already exists")

                if ($this.Config.CreateDatabase -and $this.Config.Clean) {
                    [Logger]::Info('Dropping existing database (pg_restore --create will recreate it)')
                    $this.Connection.DropDatabase($databaseName)
                } elseif ($this.Config.Clean -and -not $this.Config.CreateDatabase) {
                    $this.Connection.DropDatabase($databaseName)
                } else {
                    [Logger]::Info('Clean disabled  -  restore will merge into existing database')
                }
            }

            # When not using --create, ensure target DB exists
            if (-not $this.Config.CreateDatabase -and -not $this.Connection.DatabaseExists($databaseName)) {
                [Logger]::Info('Creating target database before restore...')
                $this.Connection.CreateDatabase($databaseName, '', 'UTF8')
            }

            # Execute restore
            $this.RestoreManager.RestoreDatabaseWithRetry($workingPath, $databaseName, $backupFormat)

            # Post-restore info
            $dbInfo = $this.Connection.GetDatabaseInfo($databaseName)
            if ($dbInfo) {
                $sizeMB = [math]::Round($dbInfo.Size / 1MB, 2)
                [Logger]::Info("`nRestored database info:")
                [Logger]::Info("  Size:     $sizeMB MB")
                [Logger]::Info("  Tables:   $($dbInfo.TableCount)")
                [Logger]::Info("  Owner:    $($dbInfo.Owner)")
                [Logger]::Info("  Encoding: $($dbInfo.Encoding)")
            }

            # Remove staged file if applicable
            if ($null -ne $workingPath -and $workingPath -ne $backupPath) {
                $this.FileOps.CleanupStagedFile($workingPath)
            }

            [Logger]::Success("`nDatabase '$displayName' restored successfully as '$databaseName'!")

        } catch {
            # Best-effort cleanup of staged file on failure
            if ($null -ne $workingPath -and $workingPath -ne $backupPath) {
                try { $this.FileOps.CleanupStagedFile($workingPath) } catch {}
            }
            [Logger]::Error("Restore failed for '$displayName': $($_.Exception.Message)")
            throw
        }
    }
}