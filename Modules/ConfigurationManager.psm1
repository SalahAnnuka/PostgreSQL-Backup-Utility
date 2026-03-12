using module .\Logger.psm1
using module .\RestoreConfiguration.psm1

class ConfigurationManager {
    static [PostgresRestoreConfiguration] LoadConfiguration([string]$ConfigPath) {
        [Logger]::Info("`n=== Loading Configuration ===")

        if (-not (Test-Path $ConfigPath)) {
            [Logger]::Warning("Configuration file not found: $ConfigPath")
            [Logger]::Info('Creating default configuration file...')
            [ConfigurationManager]::CreateDefaultConfiguration($ConfigPath)
        }

        try {
            $json   = Get-Content $ConfigPath -Raw | ConvertFrom-Json
            $config = [PostgresRestoreConfiguration]::new()

            # Helper: apply only if the JSON property is not null
            # Boolean and int properties need null checks via PSObject.Properties

            # Connection
            if ($json.Host)                          { $config.Host     = $json.Host }
            if ($json.Port)                          { $config.Port     = $json.Port }
            if ($json.Username)                      { $config.Username = $json.Username }
            if ($json.Password)                      { $config.Password = $json.Password }
            if ($json.Database)                      { $config.Database = $json.Database }
            if ($null -ne $json.UseSSL)              { $config.UseSSL   = $json.UseSSL }
            if ($json.SSLMode)                       { $config.SSLMode  = $json.SSLMode }

            # Authentication
            if ($null -ne $json.UsePgPass)               { $config.UsePgPass               = $json.UsePgPass }
            if ($json.PgPassPath)                         { $config.PgPassPath              = $json.PgPassPath }
            if ($null -ne $json.UseEnvironmentVariables)  { $config.UseEnvironmentVariables = $json.UseEnvironmentVariables }

            # Paths
            if ($json.BackupPath)                              { $config.BackupPath                  = $json.BackupPath }
            if ($json.BackupDestinationPath)                   { $config.BackupDestinationPath       = $json.BackupDestinationPath }
            # TempRestorePath: explicitly read so empty string is preserved
            $tempProp = $json.PSObject.Properties['TempRestorePath']
            if ($null -ne $tempProp)                           { $config.TempRestorePath             = $json.TempRestorePath }
            if ($null -ne $json.DeleteTempFilesAfterRestore)   { $config.DeleteTempFilesAfterRestore = $json.DeleteTempFilesAfterRestore }

            # Format
            if ($json.BackupFormat)                { $config.BackupFormat     = $json.BackupFormat }
            if ($null -ne $json.CompressionLevel)  { $config.CompressionLevel = $json.CompressionLevel }
            if ($json.Jobs)                        { $config.Jobs             = $json.Jobs }

            # Naming
            if ($null -ne $json.IncludeTimestampInBackup) { $config.IncludeTimestampInBackup = $json.IncludeTimestampInBackup }
            $extProp = $json.PSObject.Properties['BackupFileExtension']
            if ($null -ne $extProp)                        { $config.BackupFileExtension      = $json.BackupFileExtension }

            # Content / Restore behaviour
            if ($null -ne $json.DataOnly)        { $config.DataOnly       = $json.DataOnly }
            if ($null -ne $json.SchemaOnly)      { $config.SchemaOnly     = $json.SchemaOnly }
            if ($null -ne $json.CreateDatabase)  { $config.CreateDatabase = $json.CreateDatabase }
            if ($null -ne $json.Clean)           { $config.Clean          = $json.Clean }
            if ($null -ne $json.IfExists)        { $config.IfExists       = $json.IfExists }
            if ($null -ne $json.NoOwner)         { $config.NoOwner        = $json.NoOwner }
            if ($null -ne $json.NoPrivileges)    { $config.NoPrivileges   = $json.NoPrivileges }

            # Objects
            if ($null -ne $json.IncludeExtensions)   { $config.IncludeExtensions   = $json.IncludeExtensions }
            if ($null -ne $json.IncludeLargeObjects)  { $config.IncludeLargeObjects = $json.IncludeLargeObjects }
            if ($null -ne $json.ExcludeTableData)     { $config.ExcludeTableData    = $json.ExcludeTableData }
            if ($json.ExcludeTables)                  { $config.ExcludeTables       = $json.ExcludeTables }
            if ($json.ExcludeSchemas)                 { $config.ExcludeSchemas      = $json.ExcludeSchemas }
            if ($json.IncludeSchemas)                 { $config.IncludeSchemas      = $json.IncludeSchemas }

            # Performance
            if ($null -ne $json.StatementTimeout)   { $config.StatementTimeout  = $json.StatementTimeout }
            if ($null -ne $json.SingleTransaction)  { $config.SingleTransaction = $json.SingleTransaction }
            if ($null -ne $json.NoTablespaces)      { $config.NoTablespaces     = $json.NoTablespaces }
            if ($null -ne $json.Verbose)            { $config.Verbose           = $json.Verbose }

            # Post-restore
            if ($null -ne $json.AnalyzeAfterRestore) { $config.AnalyzeAfterRestore = $json.AnalyzeAfterRestore }
            if ($null -ne $json.VacuumAfterRestore)  { $config.VacuumAfterRestore  = $json.VacuumAfterRestore }
            if ($null -ne $json.ReindexAfterRestore) { $config.ReindexAfterRestore = $json.ReindexAfterRestore }

            # Version
            if ($json.PostgresVersion)      { $config.PostgresVersion     = $json.PostgresVersion }
            if ($json.MinSupportedVersion)  { $config.MinSupportedVersion = $json.MinSupportedVersion }
            if ($json.MaxSupportedVersion)  { $config.MaxSupportedVersion = $json.MaxSupportedVersion }

            # Logging
            if ($json.LogsPath)             { $config.LogsPath           = $json.LogsPath }
            if ($json.MinimumFreeSpaceGB)   { $config.MinimumFreeSpaceGB = $json.MinimumFreeSpaceGB }

            # Advanced
            if ($null -ne $json.DisableTriggers) { $config.DisableTriggers   = $json.DisableTriggers }
            if ($null -ne $json.OnErrorStop)     { $config.OnErrorStop       = $json.OnErrorStop }
            if ($json.MaxRetries)                { $config.MaxRetries        = $json.MaxRetries }
            if ($json.RetryDelaySeconds)         { $config.RetryDelaySeconds = $json.RetryDelaySeconds }

            [Logger]::Success('Configuration loaded successfully')
            [ConfigurationManager]::DisplayConfiguration($config)
            return $config

        } catch {
            [Logger]::Error("Failed to load configuration: $($_.Exception.Message)")
            throw
        }
    }

    static [void] CreateDefaultConfiguration([string]$ConfigPath) {
        $default = [ordered]@{
            '_'  = '=========================================================================='
            '__' = '  PostgreSQL Backup & Restore Tool  -  config.json'
            '___' = '  Keys starting with _ are comments and are ignored by the loader.'

            '_connection' = '---------- SERVER CONNECTION ----------'
            Host     = 'localhost'
            Port     = 5432
            Username = 'postgres'
            Password = ''
            Database = 'postgres'
            UseSSL   = $false
            SSLMode  = 'prefer'

            '_auth'                   = '---------- AUTHENTICATION ----------'
            UsePgPass               = $false
            PgPassPath              = ''
            UseEnvironmentVariables = $false

            '_paths'                       = '---------- PATHS ----------'
            '_paths1'                      = 'BackupPath = folder scanned for restore. BackupDestinationPath = folder backups are written to.'
            BackupPath                  = 'BackupsDestination'
            BackupDestinationPath       = 'BackupsDestination'
            '_paths2'                      = 'TempRestorePath: leave empty to read/write backup files directly without a staging copy.'
            TempRestorePath             = ''
            DeleteTempFilesAfterRestore = $true

            '_format'     = '---------- BACKUP FORMAT ----------'
            BackupFormat     = 'custom'
            CompressionLevel = 0
            Jobs             = 1

            '_naming'                  = '---------- BACKUP FILE NAMING ----------'
            IncludeTimestampInBackup = $true
            BackupFileExtension      = ''

            '_restore'       = '---------- RESTORE BEHAVIOUR ----------'
            CreateDatabase = $true
            Clean          = $true
            IfExists       = $true
            NoOwner        = $false
            NoPrivileges   = $false

            '_content'  = '---------- CONTENT OPTIONS ----------'
            DataOnly   = $false
            SchemaOnly = $false

            '_objects'          = '---------- OBJECT FILTERING ----------'
            IncludeExtensions   = $true
            IncludeLargeObjects = $true
            ExcludeTableData    = $false
            ExcludeTables       = @()
            ExcludeSchemas      = @('information_schema')
            IncludeSchemas      = @()

            '_perf'            = '---------- PERFORMANCE & SAFETY ----------'
            StatementTimeout  = 0
            SingleTransaction = $false
            NoTablespaces     = $false
            Verbose           = $false

            '_postRestore'       = '---------- POST-RESTORE MAINTENANCE ----------'
            AnalyzeAfterRestore = $true
            VacuumAfterRestore  = $false
            ReindexAfterRestore = $false

            '_version'          = '---------- VERSION COMPATIBILITY ----------'
            PostgresVersion     = ''
            MinSupportedVersion = 9
            MaxSupportedVersion = 99

            '_logging'         = '---------- LOGGING & DISK ----------'
            LogsPath           = 'Logs'
            MinimumFreeSpaceGB = 10

            '_advanced'      = '---------- ADVANCED ----------'
            DisableTriggers   = $false
            OnErrorStop       = $true
            MaxRetries        = 3
            RetryDelaySeconds = 5
        }

        $default | ConvertTo-Json -Depth 10 | Set-Content $ConfigPath -Encoding UTF8
        [Logger]::Success("Default configuration file created: $ConfigPath")
        [Logger]::Info('Please review and update the configuration with your settings.')
    }

    static [void] DisplayConfiguration([PostgresRestoreConfiguration]$Config) {
        [Logger]::Info("`n--- Connection ---")
        [Logger]::Info("Host: $($Config.Host):$($Config.Port)  User: $($Config.Username)  DB: $($Config.Database)  SSL: $($Config.UseSSL) ($($Config.SSLMode))")

        [Logger]::Info("`n--- Backup ---")
        [Logger]::Info("Format: $($Config.BackupFormat)  Compression: $($Config.CompressionLevel)  Jobs: $($Config.Jobs)")
        $extDisplay = if ($Config.BackupFileExtension) { $Config.BackupFileExtension } else { '(format default)' }
        [Logger]::Info("Extension: $extDisplay  Timestamp: $($Config.IncludeTimestampInBackup)")

        $tempDisplay = if ($Config.TempRestorePath) { $Config.TempRestorePath } else { '(none - direct I/O)' }
        [Logger]::Info("Temp path: $tempDisplay")

        [Logger]::Info("`n--- Restore ---")
        [Logger]::Info("CreateDB: $($Config.CreateDatabase)  Clean: $($Config.Clean)  IfExists: $($Config.IfExists)  SingleTx: $($Config.SingleTransaction)")
    }
}