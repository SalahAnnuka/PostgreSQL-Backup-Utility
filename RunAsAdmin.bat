@echo off
REM PostgreSQL Backup & Restore Tool - Run as Administrator
echo.
echo ========================================
echo PostgreSQL Backup ^& Restore Tool
echo Administrator Mode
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

net session >nul 2>&1
if %errorlevel% neq 0 (
    echo Requesting Administrator privileges...
    echo A UAC prompt will appear - click Yes to continue.
    echo.
    PowerShell.exe -NoProfile -Command "Start-Process PowerShell.exe -ArgumentList '-NoProfile -ExecutionPolicy Bypass -File \"\"%PS_SCRIPT%\"\"' -Verb RunAs"
    exit /b
)

echo Running with Administrator privileges...
echo.
PowerShell.exe -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%"

REM Keep window open if PowerShell exits before the script's own prompt (e.g. module load failure)
if %errorlevel% neq 0 (
    echo.
    echo ----------------------------------------
    echo PowerShell exited with error code: %errorlevel%
    echo ----------------------------------------
    pause
)