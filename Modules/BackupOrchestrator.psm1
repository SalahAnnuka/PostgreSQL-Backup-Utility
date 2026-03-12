using module .\Logger.psm1
using module .\RestoreConfiguration.psm1
using module .\InteractiveDatabaseSelector.psm1
using module .\PostgresConnectionManager.psm1
using module .\FileOperationsManager.psm1
using module .\DatabaseBackupManager.psm1

class BackupOrchestrator {
    [PostgresRestoreConfiguration]$Config
    [string]$ScriptPath
    [PostgresConnectionManager]$Connection
    [FileOperationsManager]$FileOps
    [DatabaseBackupManager]$BackupManager
    [InteractiveDatabaseSelector]$Selector

    BackupOrchestrator([PostgresRestoreConfiguration]$Config, [string]$ScriptPath, [hashtable]$Tools) {
        $this.Config         = $Config
        $this.ScriptPath     = $ScriptPath
        $this.Connection     = [PostgresConnectionManager]::new($Config, $Tools)
        $this.FileOps        = [FileOperationsManager]::new($Config, $ScriptPath)
        $this.BackupManager  = [DatabaseBackupManager]::new($this.Connection, $Config)
        $this.Selector       = [InteractiveDatabaseSelector]::new()
    }

    [void] Execute() {
        try {
            $databases = $this.Connection.ListDatabases()

            if ($databases.Count -eq 0) {
                [Logger]::Error('No user databases found on the server.')
                throw 'No databases available for backup'
            }

            foreach ($db in $databases) {
                $this.Selector.AddDatabase($db.Name, '', $db.Size, $db.Owner, $db.Encoding)
            }

            if (-not $this.Selector.SelectDatabases('backup')) {
                [Logger]::Warning('Operation cancelled by user')
                return
            }

            $selectedDatabases = $this.Selector.GetSelectedDatabases()

            if (-not $this.Selector.ShowFinalConfirmation('backup')) {
                [Logger]::Warning('Operation cancelled by user')
                return
            }

            # Disk space check
            $totalSize         = ($selectedDatabases | Measure-Object -Property SizeBytes -Sum).Sum
            $estimatedSize     = $totalSize * 1.2

            $destPath  = $this.FileOps.GetAbsolutePath($this.Config.BackupDestinationPath)
            $destDrive = Split-Path -Qualifier $destPath
            if (-not $destDrive) { $destDrive = $env:SystemDrive }

            [Logger]::Info("`n=== Disk Space Check ===")
            if (-not $this.FileOps.CheckDiskSpace($destDrive, $estimatedSize)) {
                throw 'Insufficient disk space for backup operation'
            }

            $successCount  = 0
            $failCount     = 0
            $totalStart    = Get-Date

            foreach ($dbItem in $selectedDatabases) {
                try {
                    $this.BackupSingleDatabase($dbItem)
                    $successCount++
                } catch {
                    [Logger]::Error("Failed to backup $($dbItem.DisplayName): $($_.Exception.Message)")
                    $failCount++
                }
            }

            $totalDuration = (Get-Date) - $totalStart

            [Logger]::Prompt("`n========================================")
            [Logger]::Prompt('         BACKUP SUMMARY                 ')
            [Logger]::Prompt('========================================')
            [Logger]::Success("Successful: $successCount")
            if ($failCount -gt 0) { [Logger]::Error("Failed: $failCount") }
            [Logger]::Info("Total duration: $($totalDuration.ToString('hh\:mm\:ss'))")
            [Logger]::Info("Backups saved to: $destPath")
            [Logger]::Prompt('========================================')

        } catch {
            [Logger]::Error("Backup orchestration failed: $($_.Exception.Message)")
            throw
        }
    }

    [void] BackupSingleDatabase([DatabaseItem]$DbItem) {
        $databaseName = $DbItem.DisplayName

        [Logger]::Prompt("`n========================================")
        [Logger]::Prompt("Backing Up: $databaseName")
        [Logger]::Prompt('========================================')

        $writePath = $null

        try {
            # Collect metadata before backup
            $metadata   = $this.BackupManager.GetBackupMetadata($databaseName)
            $sizeMB     = [math]::Round($metadata.DatabaseSize / 1MB, 2)
            [Logger]::Info("Database size: $sizeMB MB  Tables: $($metadata.TableCount)  Owner: $($metadata.Owner)  Encoding: $($metadata.Encoding)")

            # Generate filename and resolve where to write
            $fileName  = $this.FileOps.GenerateBackupFileName($databaseName, $this.Config.BackupFormat)

            # For directory format the output path is a folder named after the database
            if ($this.Config.BackupFormat -eq 'directory') {
                $baseDir   = $this.FileOps.GetAbsolutePath(
                    $(if ($this.FileOps.UseStagingTemp()) { $this.Config.TempRestorePath } else { $this.Config.BackupDestinationPath })
                )
                $writePath = Join-Path $baseDir $databaseName
            } else {
                $writePath = $this.FileOps.ResolveBackupWritePath($fileName)
            }

            [Logger]::Info("Write path: $writePath")

            # Run backup
            $this.BackupManager.BackupDatabaseWithRetry($databaseName, $writePath)

            # Save sidecar metadata file
            $this.BackupManager.SaveBackupMetadata($metadata, $writePath)

            # Move from staging to destination if needed
            if ($this.FileOps.BackupNeedsMove($writePath)) {
                $finalPath = if ($this.Config.BackupFormat -eq 'directory') {
                    $destBase = $this.FileOps.GetAbsolutePath($this.Config.BackupDestinationPath)
                    Join-Path $destBase $databaseName
                } else {
                    $this.FileOps.GetBackupDestinationPath($fileName)
                }

                if ($this.Config.BackupFormat -eq 'directory' -and (Test-Path $finalPath)) {
                    [Logger]::Warning('Destination directory exists, removing...')
                    Remove-Item $finalPath -Recurse -Force
                }

                $this.FileOps.MoveBackupToDestination($writePath, $finalPath)
                $writePath = $finalPath
            }

            # Report final file size
            $finalSize = if ($this.Config.BackupFormat -eq 'directory') {
                (Get-ChildItem $writePath -Recurse | Measure-Object -Property Length -Sum).Sum
            } else {
                (Get-Item $writePath).Length
            }

            $finalSizeMB       = [math]::Round($finalSize / 1MB, 2)
            $compressionRatio  = if ($metadata.DatabaseSize -gt 0) {
                [math]::Round(($finalSize / $metadata.DatabaseSize) * 100, 1)
            } else { 0 }

            [Logger]::Info("`nBackup file info:")
            [Logger]::Info("  Location:         $writePath")
            [Logger]::Info("  Size:             $finalSizeMB MB")
            [Logger]::Info("  Compression ratio: $compressionRatio%")

            [Logger]::Success("`nDatabase '$databaseName' backed up successfully!")

        } catch {
            [Logger]::Error("Backup failed for '$databaseName': $($_.Exception.Message)")
            throw
        }
    }
}