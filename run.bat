@echo off
REM PostgreSQL Backup & Restore Tool - Normal Execution
echo.
echo ========================================
echo PostgreSQL Backup ^& Restore Tool
echo ========================================
echo.

set "SCRIPT_DIR=%~dp0"
set "PS_SCRIPT=%SCRIPT_DIR%Restore-PostgresDatabases.ps1"

if not exist "%PS_SCRIPT%" (
    echo ERROR: PowerShell script not found!
    echo Expected: %PS_SCRIPT%
    echo.
    pause
    exit /b 1
)

PowerShell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%"

REM Keep window open if PowerShell exits before the script's own prompt (e.g. module load failure)
if %errorlevel% neq 0 (
    echo.
    echo ----------------------------------------
    echo PowerShell exited with error code: %errorlevel%
    echo ----------------------------------------
    pause
)