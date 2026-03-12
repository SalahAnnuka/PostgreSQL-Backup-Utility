#Requires -Version 5.1

using module .\Modules\RestoreConfiguration.psm1
using module .\Modules\Logger.psm1
using module .\Modules\InteractiveDatabaseSelector.psm1
using module .\Modules\DependencyManager.psm1
using module .\Modules\ConfigurationManager.psm1
using module .\Modules\PostgresConnectionManager.psm1
using module .\Modules\FileOperationsManager.psm1
using module .\Modules\DatabaseRestoreManager.psm1
using module .\Modules\DatabaseBackupManager.psm1
using module .\Modules\RestoreOrchestrator.psm1
using module .\Modules\BackupOrchestrator.psm1
using module .\Modules\PostgresVersionInfo.psm1

[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ScriptPath = $PSScriptRoot

# ============================================================================
# MAIN
# ============================================================================
try {
    [Logger]::Prompt('')
    [Logger]::Prompt('==========================================================================')
    [Logger]::Prompt('   PostgreSQL Backup & Restore Tool  v2.0                                ')
    [Logger]::Prompt('==========================================================================')

    # Ensure all required PostgreSQL binaries are available
    if (-not [DependencyManager]::EnsurePostgreSQLTools()) {
        throw 'PostgreSQL client tools are required but not available. Cannot proceed.'
    }

    $tools = [DependencyManager]::DetectPostgreSQLTools()

    # Load configuration
    $configPath = Join-Path $ScriptPath 'config.json'
    $config     = [ConfigurationManager]::LoadConfiguration($configPath)

    [Logger]::SetLogsPath($config.LogsPath)

    # Version guard
    if (-not [DependencyManager]::CheckPostgreSQLVersion($tools, $config.MinSupportedVersion, $config.MaxSupportedVersion)) {
        [Logger]::Warning('Version check failed, but continuing anyway...')
    }

    # Connection test
    $connected = [DependencyManager]::TestPostgreSQLConnection(
        $tools.psql,
        $config.Host,
        $config.Port,
        $config.Username,
        $config.Password,
        $config.Database
    )

    if (-not $connected) {
        [Logger]::Error('Could not connect to PostgreSQL server.')
        [Logger]::Info('Please check: server is running, config.json credentials, pg_hba.conf permissions.')
        throw 'Connection test failed'
    }

    # Main menu
    Write-Host "`n========================================" -ForegroundColor Cyan
    Write-Host 'Main Menu'                                 -ForegroundColor Cyan
    Write-Host "========================================`n" -ForegroundColor Cyan
    Write-Host '  1. Restore Databases (from backup files)' -ForegroundColor White
    Write-Host '  2. Backup Databases  (to backup files)'   -ForegroundColor White
    Write-Host '  3. Exit'                                   -ForegroundColor White
    Write-Host ''
    Write-Host 'Your choice (1/2/3): ' -NoNewline -ForegroundColor Magenta

    $choice = Read-Host

    switch ($choice.Trim()) {
        '1' {
            [Logger]::Info("`nStarting Restore Operation...")
            $orchestrator = [RestoreOrchestrator]::new($config, $ScriptPath, $tools)
            $orchestrator.Execute()
            [Logger]::SaveLog($ScriptPath, 'restore') | Out-Null
        }
        '2' {
            [Logger]::Info("`nStarting Backup Operation...")
            $orchestrator = [BackupOrchestrator]::new($config, $ScriptPath, $tools)
            $orchestrator.Execute()
            [Logger]::SaveLog($ScriptPath, 'backup') | Out-Null
        }
        '3' {
            [Logger]::Info("`nExiting...")
            throw 'User exited'
        }
        default {
            [Logger]::Error("`nInvalid choice. Please enter 1, 2, or 3.")
            throw 'Invalid menu selection'
        }
    }

} catch {
    if ($_.Exception.Message -ne 'User exited') {
        [Logger]::Prompt("`n==========================================================================")
        [Logger]::Prompt('                           FATAL ERROR                                    ')
        [Logger]::Prompt('==========================================================================')
        [Logger]::Error("`n$($_.Exception.Message)")

        if ($_.ScriptStackTrace) {
            Write-Host "`nStack Trace:" -ForegroundColor Red
            Write-Host $_.ScriptStackTrace -ForegroundColor DarkRed
        }

        $errorType = if ($choice -eq '1') { 'restore-error' } elseif ($choice -eq '2') { 'backup-error' } else { 'general-error' }
        try { [Logger]::SaveLog($ScriptPath, $errorType) | Out-Null }
        catch { Write-Host "Could not save error log: $($_.Exception.Message)" -ForegroundColor Red }
    }

} finally {
    [Logger]::Prompt("`n==========================================================================")
    Read-Host 'Press Enter to exit'
}