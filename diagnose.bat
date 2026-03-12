@echo off
REM Diagnostic Tool - Troubleshooting Helper
echo.
echo ========================================
echo PostgreSQL Tool - Diagnostic Check
echo ========================================
echo.

REM Get script directory
set "SCRIPT_DIR=%~dp0"
echo Tool Directory: %SCRIPT_DIR%
echo.

echo === Checking Files ===
echo.

if exist "%SCRIPT_DIR%Restore-PostgresDatabases.ps1" (
    echo [OK] Main script found
) else (
    echo [ERROR] Main script NOT FOUND: Restore-PostgresDatabases.ps1
)

if exist "%SCRIPT_DIR%config.json" (
    echo [OK] Configuration file found
) else (
    echo [ERROR] Configuration file NOT FOUND: config.json
)

if exist "%SCRIPT_DIR%Modules\" (
    echo [OK] Modules directory found
    dir /b "%SCRIPT_DIR%Modules\*.ps1" 2>nul | find /c ".ps1" > temp.txt
    set /p MODULE_COUNT=<temp.txt
    del temp.txt
    echo     Modules found: %MODULE_COUNT%
) else (
    echo [ERROR] Modules directory NOT FOUND
)

echo.
echo === Checking PowerShell ===
echo.

where powershell.exe >nul 2>&1
if %errorlevel% == 0 (
    echo [OK] PowerShell found
    powershell -Command "$PSVersionTable.PSVersion.Major" > temp.txt 2>&1
    set /p PS_VERSION=<temp.txt
    del temp.txt
    echo     Version: %PS_VERSION%
) else (
    echo [ERROR] PowerShell NOT FOUND in PATH
)

echo.
echo === Checking PostgreSQL Tools ===
echo.

where psql.exe >nul 2>&1
if %errorlevel% == 0 (
    echo [OK] psql found
    for /f "tokens=*" %%i in ('psql --version 2^>^&1') do set PSQL_VERSION=%%i
    echo     %PSQL_VERSION%
) else (
    echo [WARN] psql NOT FOUND in PATH
    echo     This is required for the tool to work
)

where pg_dump.exe >nul 2>&1
if %errorlevel% == 0 (
    echo [OK] pg_dump found
) else (
    echo [WARN] pg_dump NOT FOUND in PATH
)

where pg_restore.exe >nul 2>&1
if %errorlevel% == 0 (
    echo [OK] pg_restore found
) else (
    echo [WARN] pg_restore NOT FOUND in PATH
)

echo.
echo === Testing PowerShell Execution ===
echo.

PowerShell.exe -NoProfile -ExecutionPolicy Bypass -Command "Write-Host '[OK] PowerShell can execute commands'" 2>nul
if %errorlevel% == 0 (
    echo PowerShell execution test passed
) else (
    echo [ERROR] PowerShell execution test FAILED
)

echo.
echo === Summary ===
echo.
echo If you see errors above, please:
echo 1. Ensure all files were extracted properly
echo 2. Install PostgreSQL tools from https://www.postgresql.org/download/
echo 3. Try running: RunAsAdmin.bat
echo.
echo If everything shows [OK], try running: run.bat
echo.
echo ========================================
echo.
pause
