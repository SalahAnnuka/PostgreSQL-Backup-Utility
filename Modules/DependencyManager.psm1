using module .\Logger.psm1

class DependencyManager {
    # =========================================================================
    # ENTRYPOINT - ensure all required PostgreSQL tools are present
    # =========================================================================
    static [bool] EnsurePostgreSQLTools() {
        [Logger]::Info("`n=== Checking PostgreSQL Tools ===")

        $tools = [DependencyManager]::DetectPostgreSQLTools()

        if ($tools.psql -and $tools.pg_dump -and $tools.pg_restore) {
            [Logger]::Success('All PostgreSQL tools found')
            if ($tools.version) { [Logger]::Info("PostgreSQL Client Version: $($tools.version)") }
            return $true
        }

        [Logger]::Warning("`nPostgreSQL command-line tools not found!")
        [Logger]::Info('Required tools: psql, pg_dump, pg_restore')
        Write-Host ''
        Write-Host 'These tools are required for backup and restore operations:' -ForegroundColor Yellow
        Write-Host '  - psql:       Connect to PostgreSQL databases'  -ForegroundColor White
        Write-Host '  - pg_dump:    Backup individual databases'       -ForegroundColor White
        Write-Host '  - pg_restore: Restore databases from backups'    -ForegroundColor White
        Write-Host ''
        Write-Host 'NOTE: All three tools come together in the PostgreSQL package.' -ForegroundColor Cyan
        Write-Host ''

        $packageManager = [DependencyManager]::DetectPackageManager()

        if ($packageManager -ne 'none') {
            Write-Host "Good news! Found package manager: " -NoNewline -ForegroundColor Green
            Write-Host $packageManager -ForegroundColor Cyan
            Write-Host ''
            Write-Host 'Installation Options:' -ForegroundColor Cyan
            Write-Host "  1. Auto-install via $packageManager (Recommended)" -ForegroundColor White
            Write-Host '  2. Manual download and install'                     -ForegroundColor White
            Write-Host '  3. Tools are installed, just add to PATH'           -ForegroundColor White
            Write-Host '  4. Exit and install manually later'                 -ForegroundColor White
            Write-Host ''
            Write-Host 'Your choice (1/2/3/4): ' -NoNewline -ForegroundColor Magenta
        } else {
            Write-Host 'No package manager detected (winget/chocolatey/scoop)' -ForegroundColor Yellow
            Write-Host ''
            Write-Host 'Installation Options:' -ForegroundColor Cyan
            Write-Host '  1. Manual download and install'           -ForegroundColor White
            Write-Host '  2. Tools are installed, just add to PATH' -ForegroundColor White
            Write-Host '  3. Exit and install manually later'       -ForegroundColor White
            Write-Host ''
            Write-Host 'Your choice (1/2/3): ' -NoNewline -ForegroundColor Magenta
        }

        $choice = Read-Host

        if ($packageManager -ne 'none') {
            switch ($choice.Trim()) {
                '1' {
                    if ([DependencyManager]::AutoInstallPostgreSQL($packageManager)) {
                        [Logger]::Success("`nInstallation completed successfully!")
                        return [DependencyManager]::EnsurePostgreSQLTools()
                    } else {
                        [Logger]::Error("`nAutomatic installation failed.")
                        Write-Host ''
                        Write-Host 'Would you like to try manual installation instead? (Y/N): ' -NoNewline -ForegroundColor Magenta
                        $retry = Read-Host
                        if ($retry.ToUpper() -eq 'Y') {
                            [DependencyManager]::ShowManualInstallationMenu()
                            return [DependencyManager]::EnsurePostgreSQLTools()
                        }
                        return $false
                    }
                }
                '2' { [DependencyManager]::ShowManualInstallationMenu(); return [DependencyManager]::EnsurePostgreSQLTools() }
                '3' { return [DependencyManager]::HelpAddToPath() }
                '4' { [Logger]::Info("`nPlease install PostgreSQL tools and run this script again."); [DependencyManager]::ShowInstallationGuide(); return $false }
                default { [Logger]::Error('Invalid choice'); return $false }
            }
        } else {
            switch ($choice.Trim()) {
                '1' { [DependencyManager]::ShowManualInstallationMenu(); return [DependencyManager]::EnsurePostgreSQLTools() }
                '2' { return [DependencyManager]::HelpAddToPath() }
                '3' { [Logger]::Info("`nPlease install PostgreSQL tools and run this script again."); [DependencyManager]::ShowInstallationGuide(); return $false }
                default { [Logger]::Error('Invalid choice'); return $false }
            }
        }

        return $false
    }

    # =========================================================================
    # PACKAGE MANAGER DETECTION & AUTO-INSTALL
    # =========================================================================
    static [string] DetectPackageManager() {
        [Logger]::Info('Detecting available package managers...')

        foreach ($cmd in @('winget', 'choco', 'scoop')) {
            try {
                if (Get-Command $cmd -ErrorAction SilentlyContinue) {
                    $label = switch ($cmd) { 'choco' { 'chocolatey' } default { $cmd } }
                    [Logger]::Success("  [OK] $label detected")
                    return $label
                }
            } catch {}
        }

        [Logger]::Warning('  No package manager found')
        return 'none'
    }

    static [bool] AutoInstallPostgreSQL([string]$PackageManager) {
        [Logger]::Info("`n=== Starting Automatic Installation ===")
        [Logger]::Info("Package Manager: $PackageManager")
        Write-Host ''

        $isAdmin = [DependencyManager]::IsRunningAsAdmin()

        if (-not $isAdmin -and $PackageManager -eq 'winget') {
            [Logger]::Warning('IMPORTANT: Winget typically requires Administrator privileges')
            Write-Host ''
            Write-Host 'Would you like to:' -ForegroundColor Cyan
            Write-Host '  1. Restart as Administrator (Strongly Recommended)' -ForegroundColor White
            Write-Host '  2. Try installation anyway (may fail)'              -ForegroundColor White
            Write-Host '  3. Cancel and use manual installation'              -ForegroundColor White
            Write-Host ''
            Write-Host 'Your choice (1/2/3): ' -NoNewline -ForegroundColor Magenta
            $choice = Read-Host

            switch ($choice.Trim()) {
                '1' { [DependencyManager]::RestartAsAdmin(); return $false }
                '3' { return $false }
                default { [Logger]::Info('Proceeding with installation (may fail)...') }
            }
        }

        switch ($PackageManager) {
            'winget'      { return [DependencyManager]::InstallViaWinget() }
            'chocolatey'  { return [DependencyManager]::InstallViaChocolatey() }
            'scoop'       { return [DependencyManager]::InstallViaScoop() }
            default       { [Logger]::Error("Unknown package manager: $PackageManager"); return $false }
        }
        return $false
    }

    static [bool] IsRunningAsAdmin() {
        $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal   = New-Object Security.Principal.WindowsPrincipal($currentUser)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    }

    static [void] RestartAsAdmin() {
        [Logger]::Info('Restarting script as Administrator...')
        Start-Sleep -Seconds 2

        $scriptPath = $MyInvocation.PSCommandPath
        if (-not $scriptPath) { $scriptPath = $PSCommandPath }

        if ($scriptPath) {
            Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`"" -Verb RunAs
            exit 0
        } else {
            [Logger]::Error('Could not determine script path for restart')
            [Logger]::Info('Please manually restart PowerShell as Administrator and run the script again')
            Read-Host 'Press Enter to exit'
            exit 0
        }
    }

    static [bool] InstallViaWinget() {
        [Logger]::Info('Installing PostgreSQL via winget...')
        Write-Host ''
        try {
            Write-Host 'Running: winget install --id PostgreSQL.PostgreSQL --silent --accept-source-agreements --accept-package-agreements' -ForegroundColor Cyan
            $output = winget install --id PostgreSQL.PostgreSQL --silent --accept-source-agreements --accept-package-agreements 2>&1
            if ($LASTEXITCODE -eq 0 -or $LASTEXITCODE -eq -1978335212) {
                [Logger]::Success('PostgreSQL installation completed!')
                Start-Sleep -Seconds 5
                return $true
            }
            [Logger]::Error("Installation failed with exit code: $LASTEXITCODE")
            [Logger]::Error($output -join "`n")
            return $false
        } catch {
            [Logger]::Error("Installation failed: $($_.Exception.Message)")
            return $false
        }
    }

    static [bool] InstallViaChocolatey() {
        [Logger]::Info('Installing PostgreSQL via Chocolatey...')
        Write-Host ''
        try {
            $output = choco install postgresql --yes 2>&1
            if ($LASTEXITCODE -eq 0) { [Logger]::Success('PostgreSQL installation completed!'); Start-Sleep -Seconds 3; return $true }
            [Logger]::Error("Installation failed with exit code: $LASTEXITCODE"); [Logger]::Error($output -join "`n"); return $false
        } catch { [Logger]::Error("Installation failed: $($_.Exception.Message)"); return $false }
    }

    static [bool] InstallViaScoop() {
        [Logger]::Info('Installing PostgreSQL via Scoop...')
        Write-Host ''
        try {
            scoop bucket add main 2>&1 | Out-Null
            $output = scoop install postgresql 2>&1
            if ($LASTEXITCODE -eq 0) { [Logger]::Success('PostgreSQL installation completed!'); Start-Sleep -Seconds 3; return $true }
            [Logger]::Error("Installation failed with exit code: $LASTEXITCODE"); [Logger]::Error($output -join "`n"); return $false
        } catch { [Logger]::Error("Installation failed: $($_.Exception.Message)"); return $false }
    }

    # =========================================================================
    # MANUAL INSTALLATION
    # =========================================================================
    static [void] ShowManualInstallationMenu() {
        Clear-Host
        Write-Host ''
        Write-Host '========================================'   -ForegroundColor Cyan
        Write-Host 'Manual Installation Options'               -ForegroundColor Cyan
        Write-Host "========================================`n" -ForegroundColor Cyan
        Write-Host '1. Official PostgreSQL Installer (Recommended)' -ForegroundColor White
        Write-Host '   https://www.postgresql.org/download/windows/' -ForegroundColor Gray
        Write-Host ''
        Write-Host '2. pgAdmin (GUI tool with client utilities)'     -ForegroundColor White
        Write-Host '   https://www.pgadmin.org/download/'           -ForegroundColor Gray
        Write-Host ''
        Write-Host '3. Command Line Tools Only'                                           -ForegroundColor White
        Write-Host '   https://www.enterprisedb.com/download-postgresql-binaries'        -ForegroundColor Gray
        Write-Host ''
        Write-Host "4. I'll install it myself later" -ForegroundColor White
        Write-Host ''
        Write-Host 'Your choice (1/2/3/4): ' -NoNewline -ForegroundColor Magenta

        $choice = Read-Host
        $urls = @{
            '1' = 'https://www.postgresql.org/download/windows/'
            '2' = 'https://www.pgadmin.org/download/'
            '3' = 'https://www.enterprisedb.com/download-postgresql-binaries'
        }

        if ($urls.ContainsKey($choice.Trim())) {
            [DependencyManager]::OpenURL($urls[$choice.Trim()])
            [Logger]::Info('Opening download page in your browser...')
        }

        Write-Host ''
        Write-Host 'After installation, run this script again to continue.' -ForegroundColor Yellow
        Read-Host 'Press Enter to exit'
        exit 0
    }

    static [void] OpenURL([string]$URL) {
        try { Start-Process $URL }
        catch { [Logger]::Warning("Could not open browser. Please manually navigate to: $URL") }
    }

    # =========================================================================
    # PATH CONFIGURATION
    # =========================================================================
    static [bool] HelpAddToPath() {
        Write-Host ''
        Write-Host '=== Adding PostgreSQL to PATH ===' -ForegroundColor Cyan
        Write-Host ''
        Write-Host 'Searching for PostgreSQL installations...' -ForegroundColor Yellow
        Write-Host ''

        $pgBasePaths = @(
            'C:\Program Files\PostgreSQL',
            'C:\Program Files (x86)\PostgreSQL',
            "$env:LOCALAPPDATA\Programs\PostgreSQL"
        )

        $foundPaths = @()
        foreach ($basePath in $pgBasePaths) {
            if (Test-Path $basePath) {
                try {
                    Get-ChildItem -Path $basePath -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                        $binPath = Join-Path $_.FullName 'bin'
                        if (Test-Path (Join-Path $binPath 'psql.exe')) {
                            $foundPaths += $binPath
                            try {
                                $ver = & (Join-Path $binPath 'psql.exe') --version 2>&1
                                Write-Host "  [OK] Found: $binPath" -ForegroundColor Green
                                if ($ver -match '[\d.]+') { Write-Host "       Version: $($matches[0])" -ForegroundColor Gray }
                            } catch { Write-Host "  [OK] Found: $binPath" -ForegroundColor Green }
                        }
                    }
                } catch {}
            }
        }

        Write-Host ''

        if ($foundPaths.Count -eq 0) {
            Write-Host 'Could not find PostgreSQL tools in standard locations.' -ForegroundColor Yellow
            Write-Host ''
            Write-Host 'Please enter the full path to your PostgreSQL bin folder:' -ForegroundColor Cyan
            Write-Host '(e.g., C:\Program Files\PostgreSQL\17\bin)' -ForegroundColor Gray
            Write-Host ''
            Write-Host 'Path (or press Enter to skip): ' -NoNewline -ForegroundColor Magenta
            $customPath = (Read-Host).Trim().Trim('"')

            if ($customPath -and (Test-Path (Join-Path $customPath 'psql.exe'))) {
                $foundPaths += $customPath
                Write-Host ''
                Write-Host '[OK] Verified: PostgreSQL tools found at this location' -ForegroundColor Green
            } else {
                Write-Host ''
                Write-Host "[X] psql.exe not found in: $customPath" -ForegroundColor Red
                return $false
            }
        }

        $selectedPath = if ($foundPaths.Count -eq 1) {
            $foundPaths[0]
        } else {
            Write-Host 'Multiple PostgreSQL installations found. Which one would you like to use?' -ForegroundColor Cyan
            Write-Host ''
            for ($i = 0; $i -lt $foundPaths.Count; $i++) {
                Write-Host "  $($i + 1). $($foundPaths[$i])" -ForegroundColor White
            }
            Write-Host ''
            Write-Host "Your choice (1-$($foundPaths.Count)): " -NoNewline -ForegroundColor Magenta
            $n = 0
            $choice = Read-Host
            if ([int]::TryParse($choice, [ref]$n) -and $n -ge 1 -and $n -le $foundPaths.Count) {
                $foundPaths[$n - 1]
            } else {
                [Logger]::Error('Invalid choice'); return $false
            }
        }

        $env:Path = "$selectedPath;$env:Path"

        if ((Get-Command psql -ErrorAction SilentlyContinue) -and
            (Get-Command pg_dump -ErrorAction SilentlyContinue) -and
            (Get-Command pg_restore -ErrorAction SilentlyContinue)) {

            [Logger]::Success('Tools are now available in this session!')
            Write-Host ''
            Write-Host 'Add this to your user PATH permanently? (Y/N): ' -NoNewline -ForegroundColor Magenta
            if ((Read-Host).ToUpper() -eq 'Y') {
                try {
                    $currentPath = [Environment]::GetEnvironmentVariable('Path', 'User')
                    if ($currentPath -notlike "*$selectedPath*") {
                        [Environment]::SetEnvironmentVariable('Path', "$currentPath;$selectedPath", 'User')
                        [Logger]::Success('Added to user PATH permanently!')
                    } else {
                        [Logger]::Info('Path was already in user PATH')
                    }
                } catch {
                    [Logger]::Warning("Could not add to PATH permanently: $($_.Exception.Message)")
                    [DependencyManager]::ShowManualPathInstructions($selectedPath)
                }
            }

            Read-Host 'Press Enter to continue'
            return $true
        } else {
            [Logger]::Error('Could not access tools even after adding to PATH')
            [DependencyManager]::ShowManualPathInstructions($selectedPath)
            Read-Host 'Press Enter to continue'
            return $false
        }
    }

    static [void] ShowManualPathInstructions([string]$Path) {
        Write-Host ''
        Write-Host '=== Manual PATH Setup ===' -ForegroundColor Cyan
        Write-Host '1. Press Windows Key + R, type: sysdm.cpl' -ForegroundColor White
        Write-Host '2. Advanced tab -> Environment Variables' -ForegroundColor White
        Write-Host '3. Under User variables, select Path -> Edit -> New' -ForegroundColor White
        Write-Host "4. Paste: $Path" -ForegroundColor Yellow
        Write-Host '5. Click OK on all windows and restart PowerShell' -ForegroundColor White
        Write-Host ''
    }

    # =========================================================================
    # TOOL DETECTION
    # =========================================================================
    static [hashtable] DetectPostgreSQLTools() {
        $tools = @{
            psql       = $null
            pg_dump    = $null
            pg_restore = $null
            pg_dumpall = $null
            version    = $null
            majorVersion = 0
        }

        # Check PATH first
        try {
            $psqlCmd = Get-Command psql -ErrorAction SilentlyContinue
            if ($psqlCmd) {
                $tools.psql = $psqlCmd.Source
                $binDir = Split-Path $tools.psql -Parent
                foreach ($tool in @('pg_dump', 'pg_restore', 'pg_dumpall')) {
                    $p = Join-Path $binDir "$tool.exe"
                    if (Test-Path $p) { $tools[$tool] = $p }
                }
            }
        } catch {}

        # Fallback: scan standard installation directories
        if (-not $tools.psql) {
            $pgBasePaths = @(
                'C:\Program Files\PostgreSQL',
                'C:\Program Files (x86)\PostgreSQL',
                "$env:LOCALAPPDATA\Programs\PostgreSQL"
            )

            $found = $false
            foreach ($basePath in $pgBasePaths) {
                if ($found) { break }
                if (Test-Path $basePath) {
                    try {
                        Get-ChildItem -Path $basePath -Directory -ErrorAction SilentlyContinue |
                            Sort-Object Name -Descending | ForEach-Object {
                                if ($found) { return }
                                $binPath = Join-Path $_.FullName 'bin'
                                $psqlExe = Join-Path $binPath 'psql.exe'
                                if (Test-Path $psqlExe) {
                                    $tools.psql = $psqlExe
                                    foreach ($t in @('pg_dump', 'pg_restore', 'pg_dumpall')) {
                                        $p = Join-Path $binPath "$t.exe"
                                        if (Test-Path $p) { $tools[$t] = $p }
                                    }
                                    $found = $true
                                }
                            }
                    } catch {}
                }
            }
        }

        # Resolve version
        if ($tools.psql) {
            try {
                $ver = & $tools.psql --version 2>&1
                if ($ver -match 'psql \(PostgreSQL\) ([\d.]+)') {
                    $tools.version = $matches[1]
                    if ($tools.version -match '^(\d+)') {
                        $tools.majorVersion = [int]$matches[1]
                    }
                }
            } catch { [Logger]::Warning('Could not determine PostgreSQL version') }
        }

        return $tools
    }

    static [bool] CheckPostgreSQLVersion([hashtable]$Tools, [int]$MinVersion, [int]$MaxVersion) {
        if ($Tools.majorVersion -eq 0) {
            [Logger]::Warning('Could not determine PostgreSQL version. Proceeding anyway...')
            return $true
        }
        if ($Tools.majorVersion -lt $MinVersion) {
            [Logger]::Error("PostgreSQL version $($Tools.majorVersion) is below minimum supported version $MinVersion")
            return $false
        }
        if ($Tools.majorVersion -gt $MaxVersion) {
            [Logger]::Warning("PostgreSQL version $($Tools.majorVersion) is newer than tested version $MaxVersion")
        }
        return $true
    }

    # =========================================================================
    # CONNECTION TEST
    # =========================================================================
    static [bool] TestPostgreSQLConnection([string]$PsqlPath, [string]$HostName, [int]$Port, [string]$User, [string]$Password, [string]$Database) {
        [Logger]::Info("`n=== Testing PostgreSQL Connection ===")
        $env:PGPASSWORD = $Password
        try {
            $result = & $PsqlPath -h $HostName -p $Port -U $User -d $Database -c 'SELECT version();' -t 2>&1
            if ($LASTEXITCODE -eq 0) {
                [Logger]::Success('[OK] Successfully connected to PostgreSQL')
                if ($result) { [Logger]::Info("Server: $(($result | Select-Object -First 1).Trim())") }
                return $true
            }
            [Logger]::Error('[X] Connection failed')
            [Logger]::Error($result -join "`n")
            return $false
        } catch {
            [Logger]::Error("[X] Connection test failed: $($_.Exception.Message)")
            return $false
        } finally {
            Remove-Item Env:\PGPASSWORD -ErrorAction SilentlyContinue
        }
    }

    # =========================================================================
    # INSTALLATION GUIDE
    # =========================================================================
    static [void] ShowInstallationGuide() {
        [Logger]::Prompt("`n========================================")
        [Logger]::Prompt('PostgreSQL Installation Guide')
        [Logger]::Prompt('========================================')
        [Logger]::Prompt('')
        [Logger]::Prompt('Option 1: Full Server (includes all client tools)')
        [Logger]::Prompt('  https://www.postgresql.org/download/windows/')
        [Logger]::Prompt('')
        [Logger]::Prompt('Option 2: pgAdmin (includes client utilities)')
        [Logger]::Prompt('  https://www.pgadmin.org/download/')
        [Logger]::Prompt('')
        [Logger]::Prompt('Option 3: Standalone Client Tools Only')
        [Logger]::Prompt('  https://www.enterprisedb.com/download-postgresql-binaries')
        [Logger]::Prompt('')
        [Logger]::Prompt('After installation, restart PowerShell and run this script again.')
        [Logger]::Prompt('========================================')
    }
}