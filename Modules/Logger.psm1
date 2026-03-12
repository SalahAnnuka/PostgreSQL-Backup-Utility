# ============================================================================
# LOGGER CLASS
# ============================================================================
class Logger {
    static [System.Collections.ArrayList]$LogEntries = [System.Collections.ArrayList]::new()
    static [string]$LogsPath = "Logs"
    
    static [void] SetLogsPath([string]$Path) {
        [Logger]::LogsPath = $Path
    }
    
    static [void] Log([string]$Type, [string]$Message) {
        $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
        $entry = [PSCustomObject]@{
            Timestamp = $timestamp
            Type = $Type
            Message = $Message
        }
        [void][Logger]::LogEntries.Add($entry)
    }
    
    static [void] Info([string]$Message) {
        [Logger]::Log("Info", $Message)
        Write-Host $Message -ForegroundColor Cyan
    }
    
    static [void] Success([string]$Message) {
        [Logger]::Log("Success", $Message)
        Write-Host $Message -ForegroundColor Green
    }
    
    static [void] Warning([string]$Message) {
        [Logger]::Log("Warning", $Message)
        Write-Host $Message -ForegroundColor Yellow
    }
    
    static [void] Error([string]$Message) {
        [Logger]::Log("Error", $Message)
        Write-Host $Message -ForegroundColor Red
    }
    
    static [void] Prompt([string]$Message) {
        [Logger]::Log("Prompt", $Message)
        Write-Host $Message -ForegroundColor White
    }
    
    static [string] SaveLog([string]$ScriptPath, [string]$Type) {
        $timestamp = Get-Date -Format "yyyyMMdd-HHmmss"
        $filename = "$Type-log-$timestamp.csv"
        
        # Use configured logs path
        $logsDir = [Logger]::LogsPath
        if (-not [System.IO.Path]::IsPathRooted($logsDir)) {
            $logsDir = Join-Path $ScriptPath $logsDir
        }
        
        if (-not (Test-Path $logsDir)) {
            New-Item -ItemType Directory -Path $logsDir -Force | Out-Null
        }
        
        $logPath = Join-Path $logsDir $filename
        [Logger]::LogEntries | Export-Csv -Path $logPath -NoTypeInformation -Encoding UTF8
        
        [Logger]::Success("`nLog saved: $logPath")
        return $logPath
    }
}
