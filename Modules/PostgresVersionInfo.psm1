using module .\Logger.psm1

class PostgresVersionInfo {
    [int]$Major
    [int]$Minor
    [string]$FullVersion

    [bool]$SupportsParallelJobs
    [bool]$SupportsIfExists
    [bool]$SupportsNoSyncOption
    [bool]$UsesPidInStatActivity
    [bool]$SupportsCreateSlot
    [bool]$SupportsLargeObjectsFlag
    [bool]$UsesModernLargeObjectsFlag
    [bool]$SupportsVerboseErrors
    [bool]$SupportsStrictNames
    [bool]$SupportsNoComments
    [bool]$SupportsCreateExtension
    [bool]$SupportsOnConflict

    PostgresVersionInfo([string]$VersionString) {
        $this.FullVersion = $VersionString
        $this.ParseVersion($VersionString)
        $this.SetFeatureFlags()
    }

    [void] ParseVersion([string]$VersionString) {
        if ($VersionString -match '(\d+)\.(\d+)') {
            $this.Major = [int]$matches[1]
            $this.Minor = [int]$matches[2]
        } elseif ($VersionString -match '(\d+)') {
            $this.Major = [int]$matches[1]
            $this.Minor = 0
        } else {
            [Logger]::Warning("Could not parse PostgreSQL version: $VersionString  -  defaulting to conservative settings")
            $this.Major = 9
            $this.Minor = 0
        }
    }

    [void] SetFeatureFlags() {
        $this.SupportsParallelJobs        = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 3)
        $this.SupportsIfExists            = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 4)
        $this.SupportsNoSyncOption        = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 2)
        $this.UsesPidInStatActivity       = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 2)
        $this.SupportsCreateSlot          = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 4)
        $this.SupportsLargeObjectsFlag    = $true
        $this.UsesModernLargeObjectsFlag  = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 5)
        $this.SupportsVerboseErrors       = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 3)
        $this.SupportsStrictNames         = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 5)
        $this.SupportsNoComments          = $true
        $this.SupportsCreateExtension     = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 1)
        $this.SupportsOnConflict          = ($this.Major -gt 9) -or ($this.Major -eq 9 -and $this.Minor -ge 5)
    }

    [string] ToString() {
        return "$($this.Major).$($this.Minor)"
    }

    [string] GetFeatureSummary() {
        $features = @()
        if ($this.SupportsParallelJobs)    { $features += 'Parallel Jobs' }
        if ($this.SupportsIfExists)        { $features += 'IF EXISTS' }
        if ($this.SupportsCreateExtension) { $features += 'Extensions' }
        if ($features.Count -eq 0) { return 'Limited features (older version)' }
        return $features -join ', '
    }
}