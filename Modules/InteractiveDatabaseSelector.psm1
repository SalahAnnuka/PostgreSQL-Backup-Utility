using module .\Logger.psm1

class DatabaseItem {
    [int]$Index
    [string]$OriginalName
    [string]$DisplayName
    [string]$TargetDatabaseName
    [string]$FilePath
    [long]$SizeBytes
    [bool]$IsRenamed
    [bool]$IsSelected
    [string]$Owner
    [string]$Encoding

    DatabaseItem([int]$Index, [string]$Name, [string]$Path, [long]$Size) {
        $this.Index              = $Index
        $this.OriginalName       = $Name
        $this.DisplayName        = $Name
        $this.TargetDatabaseName = [DatabaseItem]::StripTimestampFromName($Name)
        $this.FilePath           = $Path
        $this.SizeBytes          = $Size
        $this.IsRenamed          = $false
        $this.IsSelected         = $false
        $this.Owner              = ''
        $this.Encoding           = ''
    }

    DatabaseItem([int]$Index, [string]$Name, [string]$Path, [long]$Size, [string]$Owner, [string]$Encoding) {
        $this.Index              = $Index
        $this.OriginalName       = $Name
        $this.DisplayName        = $Name
        $this.TargetDatabaseName = [DatabaseItem]::StripTimestampFromName($Name)
        $this.FilePath           = $Path
        $this.SizeBytes          = $Size
        $this.IsRenamed          = $false
        $this.IsSelected         = $false
        $this.Owner              = $Owner
        $this.Encoding           = $Encoding
    }

    static [string] StripTimestampFromName([string]$Name) {
        if ([string]::IsNullOrEmpty($Name)) { return $Name }
        $pattern = '-\d{8}-\d{6}$'
        if ($Name -match $pattern) {
            return $Name -replace $pattern, ''
        }
        return $Name
    }
}

class InteractiveDatabaseSelector {
    [System.Collections.ArrayList]$DatabaseItems

    InteractiveDatabaseSelector() {
        $this.DatabaseItems = [System.Collections.ArrayList]::new()
    }

    [void] AddDatabase([string]$Name, [string]$Path, [long]$Size) {
        $index = $this.DatabaseItems.Count + 1
        [void]$this.DatabaseItems.Add([DatabaseItem]::new($index, $Name, $Path, $Size))
    }

    [void] AddDatabase([string]$Name, [string]$Path, [long]$Size, [string]$Owner, [string]$Encoding) {
        $index = $this.DatabaseItems.Count + 1
        [void]$this.DatabaseItems.Add([DatabaseItem]::new($index, $Name, $Path, $Size, $Owner, $Encoding))
    }

    [void] DisplayDatabaseList([string]$Title) {
        Write-Host "`n========================================" -ForegroundColor Cyan
        Write-Host $Title -ForegroundColor Cyan
        Write-Host "========================================" -ForegroundColor Cyan

        foreach ($item in $this.DatabaseItems) {
            $sizeStr  = '{0:N2} MB' -f ($item.SizeBytes / 1MB)
            $selected = if ($item.IsSelected) { '[X]' } else { '[ ]' }
            $renamed  = if ($item.IsRenamed)  { ' (renamed)' } else { '' }

            $extras = @()
            if ($item.Owner)    { $extras += "Owner: $($item.Owner)" }
            if ($item.Encoding) { $extras += "Encoding: $($item.Encoding)" }
            $extraStr = if ($extras.Count -gt 0) { " [$($extras -join ', ')]" } else { '' }

            $line = "$selected {0,2}. {1,-35} {2,12}{3}{4}" -f $item.Index, $item.DisplayName, $sizeStr, $renamed, $extraStr

            if ($item.IsSelected)     { Write-Host $line -ForegroundColor Green }
            elseif ($item.IsRenamed)  { Write-Host $line -ForegroundColor Yellow }
            else                      { Write-Host $line -ForegroundColor White }
        }
        Write-Host ''
    }

    [bool] RenameDatabase() {
        $this.DisplayDatabaseList('Available Databases')

        Write-Host "Enter database number to rename (or 'C' to cancel): " -NoNewline -ForegroundColor Magenta
        $input = Read-Host

        if ($input.ToUpper() -eq 'C') { return $false }

        $dbNum = 0
        if (-not [int]::TryParse($input, [ref]$dbNum) -or $dbNum -lt 1 -or $dbNum -gt $this.DatabaseItems.Count) {
            [Logger]::Warning('Invalid database number')
            return $false
        }

        $item = $this.DatabaseItems[$dbNum - 1]

        Write-Host "`nCurrent name: " -NoNewline -ForegroundColor Cyan
        Write-Host $item.OriginalName -ForegroundColor White

        if ($item.OriginalName -ne $item.TargetDatabaseName) {
            Write-Host 'Target database name (without timestamp): ' -NoNewline -ForegroundColor Cyan
            Write-Host $item.TargetDatabaseName -ForegroundColor Yellow
        }

        Write-Host 'Enter new name (or press Enter to keep current): ' -NoNewline -ForegroundColor Magenta
        $newName = Read-Host

        if ([string]::IsNullOrWhiteSpace($newName)) {
            [Logger]::Info('Keeping original name')
            return $true
        }

        if ($newName -match '[\\/:*?"<>|]') {
            [Logger]::Error('Invalid database name. Cannot contain: \ / : * ? " < > |')
            return $false
        }

        $item.DisplayName        = $newName
        $item.TargetDatabaseName = $newName
        $item.IsRenamed          = $true

        [Logger]::Success("Database will be restored as: $newName")
        return $true
    }

    [void] ParseSelection([string]$Input) {
        $parts = $Input -split ','
        foreach ($part in $parts) {
            $part = $part.Trim()
            if ($part -match '^(\d+)-(\d+)$') {
                $start = [int]$Matches[1]
                $end   = [int]$Matches[2]
                for ($i = $start; $i -le $end; $i++) {
                    if ($i -ge 1 -and $i -le $this.DatabaseItems.Count) {
                        $this.DatabaseItems[$i - 1].IsSelected = $true
                    }
                }
            } elseif ($part -match '^\d+$') {
                $num = [int]$part
                if ($num -ge 1 -and $num -le $this.DatabaseItems.Count) {
                    $this.DatabaseItems[$num - 1].IsSelected = $true
                }
            }
        }
    }

    [void] ClearSelection() {
        foreach ($item in $this.DatabaseItems) { $item.IsSelected = $false }
    }

    [void] SelectAll() {
        foreach ($item in $this.DatabaseItems) { $item.IsSelected = $true }
    }

    [int] GetSelectedCount() {
        $count = 0
        foreach ($item in $this.DatabaseItems) { if ($item.IsSelected) { $count++ } }
        return $count
    }

    [System.Collections.ArrayList] GetSelectedDatabases() {
        $selected = [System.Collections.ArrayList]::new()
        foreach ($item in $this.DatabaseItems) {
            if ($item.IsSelected) { [void]$selected.Add($item) }
        }
        return $selected
    }

    [bool] SelectDatabases([string]$Mode) {
        $title = if ($Mode -eq 'backup') { 'Select Databases to Backup' } else { 'Select Databases to Restore' }

        while ($true) {
            $this.DisplayDatabaseList($title)

            Write-Host 'Options:' -ForegroundColor Cyan
            Write-Host '  Enter numbers (e.g., 1,2,5 or 1-5 or 1-3,7,10-12): Select specific databases' -ForegroundColor Gray
            Write-Host '  A: Select all databases' -ForegroundColor Gray
            Write-Host '  N: Select none (clear selection)' -ForegroundColor Gray
            if ($Mode -eq 'restore') {
                Write-Host '  R: Rename a database' -ForegroundColor Gray
            }
            Write-Host '  C: Continue with selection' -ForegroundColor Gray
            Write-Host ''
            Write-Host 'Your choice: ' -NoNewline -ForegroundColor Magenta

            $input = (Read-Host).Trim().ToUpper()

            switch ($input) {
                'A' {
                    $this.SelectAll()
                    [Logger]::Success('All databases selected')
                }
                'N' {
                    $this.ClearSelection()
                    [Logger]::Info('Selection cleared')
                }
                'R' {
                    if ($Mode -eq 'restore') { $this.RenameDatabase() }
                    else { [Logger]::Warning('Rename option only available in restore mode') }
                }
                'C' {
                    if ($this.GetSelectedCount() -eq 0) {
                        [Logger]::Warning('No databases selected')
                        continue
                    }
                    return $true
                }
                default {
                    if ($input -match '^[\d,\-\s]+$') {
                        $this.ParseSelection($input)
                        [Logger]::Success("Selected $($this.GetSelectedCount()) database(s)")
                    } else {
                        [Logger]::Warning('Invalid input. Please try again.')
                    }
                }
            }
        }
        return $false
    }

    [bool] ShowFinalConfirmation([string]$Mode) {
        Write-Host "`n========================================" -ForegroundColor Cyan
        Write-Host 'FINAL CONFIRMATION' -ForegroundColor Cyan
        Write-Host "========================================`n" -ForegroundColor Cyan

        $action = if ($Mode -eq 'backup') { 'backed up' } else { 'restored' }
        Write-Host "The following databases will be ${action}:" -ForegroundColor Yellow
        Write-Host ''

        $selected = $this.GetSelectedDatabases()
        foreach ($item in $selected) {
            $sizeStr = '{0:N2} MB' -f ($item.SizeBytes / 1MB)
            Write-Host '  * ' -NoNewline -ForegroundColor Cyan
            Write-Host "$($item.DisplayName) " -NoNewline -ForegroundColor White
            Write-Host "($sizeStr)" -ForegroundColor Gray

            if ($Mode -eq 'restore' -and $item.DisplayName -eq $item.OriginalName -and $item.OriginalName -ne $item.TargetDatabaseName) {
                Write-Host '    -> Will be restored as: ' -NoNewline -ForegroundColor DarkGray
                Write-Host $item.TargetDatabaseName -ForegroundColor Yellow
            } elseif ($Mode -eq 'restore' -and $item.IsRenamed) {
                Write-Host '    -> Will be restored as: ' -NoNewline -ForegroundColor DarkGray
                Write-Host $item.TargetDatabaseName -ForegroundColor Green
            }
        }

        Write-Host ''
        Write-Host "Total: $($selected.Count) database(s)" -ForegroundColor Cyan
        Write-Host ''

        if ($Mode -eq 'restore') {
            Write-Host 'WARNING: Existing databases with the same names will be DROPPED!' -ForegroundColor Red
            Write-Host ''
        }

        Write-Host "Proceed with ${Mode}? (Y/N): " -NoNewline -ForegroundColor Magenta
        $response = Read-Host
        return ($response.Trim().ToUpper() -eq 'Y')
    }
}