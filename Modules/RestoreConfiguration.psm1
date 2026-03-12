class PostgresRestoreConfiguration {
    # Connection Settings
    [string]$Host
    [int]$Port
    [string]$Username
    [string]$Password
    [string]$Database
    [bool]$UseSSL
    [string]$SSLMode

    # Authentication Settings
    [bool]$UsePgPass
    [string]$PgPassPath
    [bool]$UseEnvironmentVariables

    # Backup/Restore Paths
    [string]$BackupPath
    [string]$BackupDestinationPath
    [string]$TempRestorePath
    [bool]$DeleteTempFilesAfterRestore

    # Backup Format Settings
    [string]$BackupFormat
    [int]$CompressionLevel
    [int]$Jobs

    # Backup Content Options
    [bool]$DataOnly
    [bool]$SchemaOnly
    [bool]$CreateDatabase
    [bool]$Clean
    [bool]$IfExists
    [bool]$NoOwner
    [bool]$NoPrivileges

    # Extension and Object Handling
    [bool]$IncludeExtensions
    [bool]$IncludeLargeObjects
    [bool]$ExcludeTableData
    [string[]]$ExcludeTables
    [string[]]$ExcludeSchemas
    [string[]]$IncludeSchemas

    # Performance and Behavior
    [int]$StatementTimeout
    [bool]$SingleTransaction
    [bool]$NoTablespaces
    [bool]$Verbose

    # Backup File Naming
    [bool]$IncludeTimestampInBackup
    [string]$BackupFileExtension

    # Post-Restore Operations
    [bool]$AnalyzeAfterRestore
    [bool]$VacuumAfterRestore
    [bool]$ReindexAfterRestore

    # Version Compatibility
    [string]$PostgresVersion
    [int]$MinSupportedVersion
    [int]$MaxSupportedVersion

    # Logging
    [string]$LogsPath
    [int]$MinimumFreeSpaceGB

    # Advanced Options
    [bool]$DisableTriggers
    [bool]$OnErrorStop
    [int]$MaxRetries
    [int]$RetryDelaySeconds

    PostgresRestoreConfiguration() {
        $this.Host     = 'localhost'
        $this.Port     = 5432
        $this.Username = 'postgres'
        $this.Password = ''
        $this.Database = 'postgres'
        $this.UseSSL   = $false
        $this.SSLMode  = 'prefer'

        $this.UsePgPass               = $false
        $this.PgPassPath              = ''
        $this.UseEnvironmentVariables = $false

        $this.BackupPath                  = 'BackupsDestination'
        $this.BackupDestinationPath       = 'BackupsDestination'
        $this.TempRestorePath             = ''
        $this.DeleteTempFilesAfterRestore = $true

        $this.BackupFormat     = 'custom'
        $this.CompressionLevel = 0
        $this.Jobs             = 1

        $this.DataOnly       = $false
        $this.SchemaOnly     = $false
        $this.CreateDatabase = $true
        $this.Clean          = $true
        $this.IfExists       = $true
        $this.NoOwner        = $false
        $this.NoPrivileges   = $false

        $this.IncludeExtensions   = $true
        $this.IncludeLargeObjects = $true
        $this.ExcludeTableData    = $false
        $this.ExcludeTables       = @()
        $this.ExcludeSchemas      = @()
        $this.IncludeSchemas      = @()

        $this.StatementTimeout  = 0
        $this.SingleTransaction = $false
        $this.NoTablespaces     = $false
        $this.Verbose           = $false

        $this.IncludeTimestampInBackup = $true
        $this.BackupFileExtension      = ''

        $this.AnalyzeAfterRestore = $true
        $this.VacuumAfterRestore  = $false
        $this.ReindexAfterRestore = $false

        $this.PostgresVersion     = ''
        $this.MinSupportedVersion = 9
        $this.MaxSupportedVersion = 99

        $this.LogsPath           = 'Logs'
        $this.MinimumFreeSpaceGB = 10

        $this.DisableTriggers   = $false
        $this.OnErrorStop       = $true
        $this.MaxRetries        = 3
        $this.RetryDelaySeconds = 5
    }

    [string] GetConnectionString() {
        return "host=$($this.Host) port=$($this.Port) user=$($this.Username) dbname=$($this.Database)"
    }

    [hashtable] GetEnvironmentVariables() {
        $env = @{}
        if ($this.UseEnvironmentVariables) {
            if ($this.Password) { $env['PGPASSWORD'] = $this.Password }
            $env['PGHOST']     = $this.Host
            $env['PGPORT']     = $this.Port.ToString()
            $env['PGUSER']     = $this.Username
            $env['PGDATABASE'] = $this.Database
        }
        return $env
    }
}