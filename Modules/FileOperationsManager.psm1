using module .\Logger.psm1
using module .\RestoreConfiguration.psm1

class FileOperationsManager {
    [PostgresRestoreConfiguration]$Config
    [string]$ScriptPath

    FileOperationsManager([PostgresRestoreConfiguration]$Config, [string]$ScriptPath) {
        $this.Config     = $Config
        $this.ScriptPath = $ScriptPath
    }

    [string] GetAbsolutePath([string]$Path) {
        if ([System.IO.Path]::IsPathRooted($Path)) { return $Path }
        return Join-Path $this.ScriptPath $Path
    }

    # Returns true when TempRestorePath is configured (staging is active).
    # When empty, all I/O goes directly to the final source/destination.
    [bool] UseStagingTemp() {
        return (-not [string]::IsNullOrWhiteSpace($this.Config.TempRestorePath))
    }

    [System.Collections.ArrayList] GetBackupFiles() {
        $backupPath = $this.GetAbsolutePath($this.Config.BackupPath)

        [Logger]::Info("`n=== Scanning for Backup Files ===")
        [Logger]::Info("Backup path: $backupPath")

        if (-not (Test-Path $backupPath)) {
            [Logger]::Error("Backup path not found: $backupPath")
            throw 'Backup directory does not exist'
        }

        $extensions = @('*.backup', '*.dump', '*.sql', '*.tar', '*.custom')
        $files      = [System.Collections.ArrayList]::new()

        foreach ($ext in $extensions) {
            Get-ChildItem -Path $backupPath -Filter $ext -File -ErrorAction SilentlyContinue |
                ForEach-Object { [void]$files.Add($_) }
        }

        if ($files.Count -eq 0) {
            [Logger]::Warning("No backup files found in: $backupPath")
            [Logger]::Info('Supported extensions: .backup .dump .sql .tar .custom')
        } else {
            [Logger]::Success("Found $($files.Count) backup file(s)")
        }

        return $files
    }

    [long] GetAvailableDiskSpace([string]$Path) {
        try { return (Get-Item $Path).PSDrive.Free }
        catch { [Logger]::Warning("Could not determine disk space for: $Path"); return 0 }
    }

    [bool] CheckDiskSpace([string]$Path, [long]$RequiredBytes) {
        $available = $this.GetAvailableDiskSpace($Path)
        $required  = $RequiredBytes + ($this.Config.MinimumFreeSpaceGB * 1GB)

        $availGB = [math]::Round($available / 1GB, 2)
        $reqGB   = [math]::Round($required  / 1GB, 2)

        [Logger]::Info("Available space: $availGB GB")
        [Logger]::Info("Required space:  $reqGB GB (includes $($this.Config.MinimumFreeSpaceGB) GB safety buffer)")

        if ($available -lt $required) {
            [Logger]::Error("Insufficient disk space! Need: $reqGB GB | Available: $availGB GB")
            return $false
        }

        [Logger]::Success('Disk space check passed')
        return $true
    }

    # -------------------------------------------------------------------------
    # RESTORE PATH RESOLUTION
    # When TempRestorePath is empty the source file is used directly  -  no copy.
    # When TempRestorePath is set, the file is staged there before the restore.
    # -------------------------------------------------------------------------
    [string] ResolveRestoreWorkingPath([string]$SourcePath) {
        if (-not $this.UseStagingTemp()) {
            [Logger]::Info("TempRestorePath not set  -  restoring directly from: $SourcePath")
            return $SourcePath
        }

        $stagingDir = $this.GetAbsolutePath($this.Config.TempRestorePath)
        $fileName   = [System.IO.Path]::GetFileName($SourcePath)
        $staged     = Join-Path $stagingDir $fileName

        if (-not (Test-Path $stagingDir)) {
            New-Item -ItemType Directory -Path $stagingDir -Force | Out-Null
        }

        if (Test-Path $staged) {
            [Logger]::Info("Using existing staged file: $staged")
            return $staged
        }

        [Logger]::Info("Staging backup file for restore...")
        [Logger]::Info("Source:      $SourcePath")
        [Logger]::Info("Destination: $staged")

        try {
            Copy-Item -Path $SourcePath -Destination $staged -Force
            [Logger]::Success('File staged successfully')
            return $staged
        } catch {
            [Logger]::Error("Failed to stage file: $($_.Exception.Message)")
            throw
        }
    }

    [void] CleanupStagedFile([string]$FilePath) {
        if (-not $this.UseStagingTemp() -or -not $this.Config.DeleteTempFilesAfterRestore) {
            if ($this.UseStagingTemp() -and -not $this.Config.DeleteTempFilesAfterRestore) {
                [Logger]::Info("Staged file retained (DeleteTempFilesAfterRestore=false): $FilePath")
            }
            return
        }

        [Logger]::Info("Removing staged file: $FilePath")
        try {
            if (Test-Path $FilePath) { Remove-Item $FilePath -Force; [Logger]::Success('Staged file removed') }
        } catch {
            [Logger]::Warning("Could not remove staged file: $($_.Exception.Message)")
        }
    }

    # -------------------------------------------------------------------------
    # BACKUP PATH RESOLUTION
    # When TempRestorePath is empty the backup is written directly to
    # BackupDestinationPath  -  no staging, no move needed.
    # When TempRestorePath is set the backup is written there first, then
    # moved to BackupDestinationPath.
    # -------------------------------------------------------------------------
    [string] ResolveBackupWritePath([string]$FileName) {
        if (-not $this.UseStagingTemp()) {
            # Write directly to the final destination
            return $this.GetBackupDestinationPath($FileName)
        }

        # Write to staging area first
        $stagingDir = $this.GetAbsolutePath($this.Config.TempRestorePath)
        $this.EnsureDirectoryExists($stagingDir)
        return Join-Path $stagingDir $FileName
    }

    # True when a backup was written to staging and needs to be moved to dest.
    [bool] BackupNeedsMove([string]$WritePath) {
        if (-not $this.UseStagingTemp()) { return $false }
        $destPath = $this.GetBackupDestinationPath([System.IO.Path]::GetFileName($WritePath))
        return ($WritePath -ne $destPath)
    }

    [string] GenerateBackupFileName([string]$DatabaseName, [string]$Format) {
        $extension = if ($this.Config.BackupFileExtension) {
            $ext = $this.Config.BackupFileExtension.Trim()
            if ($ext -ne '' -and -not $ext.StartsWith('.')) { ".$ext" } else { $ext }
        } else {
            switch ($Format) {
                'custom'    { '.backup' }
                'tar'       { '.tar' }
                'directory' { '' }
                'plain'     { '.sql' }
                default     { '.backup' }
            }
        }

        if ($this.Config.IncludeTimestampInBackup) {
            $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
            return "$DatabaseName-$timestamp$extension"
        }
        return "$DatabaseName$extension"
    }

    [string] GetBackupDestinationPath([string]$FileName) {
        $destPath = $this.GetAbsolutePath($this.Config.BackupDestinationPath)
        $this.EnsureDirectoryExists($destPath)
        return Join-Path $destPath $FileName
    }

    [void] MoveBackupToDestination([string]$SourcePath, [string]$DestinationPath) {
        [Logger]::Info('Moving backup to destination...')
        [Logger]::Info("From: $SourcePath")
        [Logger]::Info("To:   $DestinationPath")

        try {
            if (Test-Path $DestinationPath) {
                [Logger]::Warning('Destination file exists, overwriting...')
                Remove-Item $DestinationPath -Force
            }
            Move-Item -Path $SourcePath -Destination $DestinationPath -Force
            [Logger]::Success('Backup moved successfully')
        } catch {
            # Fallback: copy + delete
            try {
                Copy-Item -Path $SourcePath -Destination $DestinationPath -Force
                Remove-Item $SourcePath -Force
                [Logger]::Success('Backup copied to destination (fallback)')
            } catch {
                throw 'Failed to move or copy backup file to destination'
            }
        }
    }

    [void] EnsureDirectoryExists([string]$Path) {
        if (-not (Test-Path $Path)) {
            [Logger]::Info("Creating directory: $Path")
            New-Item -ItemType Directory -Path $Path -Force | Out-Null
        }
    }

    [string] DetectBackupFormat([string]$FilePath) {
        # Read the first 6 bytes to detect the PostgreSQL binary magic header (PGDMP).
        # byte 5 carries the format code: 1=custom, 2=tar. Anything else is plain SQL.
        if (Test-Path $FilePath -PathType Leaf) {
            try {
                $fs     = [System.IO.File]::OpenRead($FilePath)
                $header = New-Object byte[] 6
                $read   = $fs.Read($header, 0, 6)
                $fs.Close()

                if ($read -ge 5) {
                    $magic = [System.Text.Encoding]::ASCII.GetString($header, 0, 5)

                    if ($magic -eq 'PGDMP') {
                        $fmtByte = if ($read -ge 6) { $header[5] } else { 1 }
                        $detected = switch ($fmtByte) { 2 { 'tar' } default { 'custom' } }

                        $ext = [System.IO.Path]::GetExtension($FilePath).ToLower()
                        if ($ext -eq '.sql') {
                            [Logger]::Warning("File has .sql extension but is a PostgreSQL $detected-format dump  -  using $detected.")
                        }
                        return $detected
                    }
                    return 'plain'
                }
            } catch {
                [Logger]::Warning("Could not read file header, falling back to extension heuristic: $($_.Exception.Message)")
            }
        }

        # Fallback: extension heuristic
        $ext = [System.IO.Path]::GetExtension($FilePath).ToLower()
        $format = switch ($ext) {
            '.backup' { 'custom' }
            '.dump'   { 'custom' }
            '.custom' { 'custom' }
            '.tar'    { 'tar' }
            '.sql'    { 'plain' }
            default   { 'custom' }
        }
        return $format
    }
}