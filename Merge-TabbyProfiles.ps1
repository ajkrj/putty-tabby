<#
.SYNOPSIS
    Merges new Tabby SSH profiles into an existing Tabby configuration file.

.DESCRIPTION
    This script reads an existing Tabby config YAML file and a new profiles YAML file,
    then merges them together, skipping duplicates based on host/user/port combination.
    The existing profiles take precedence (are preserved) when duplicates are found.

.PARAMETER ExistingConfig
    Path to the existing Tabby config YAML file (default: tabby-old.yaml)

.PARAMETER NewProfiles
    Path to the new profiles YAML file to merge (default: tabby-profiles.yaml)

.PARAMETER OutputFile
    Path to save the merged config (default: tabby-merged.yaml)

.EXAMPLE
    .\Merge-TabbyProfiles.ps1

.EXAMPLE
    .\Merge-TabbyProfiles.ps1 -ExistingConfig "config.yaml" -NewProfiles "new-profiles.yaml" -OutputFile "merged.yaml"
#>

param(
    [string]$ExistingConfig = "tabby-old.yaml",
    [string]$NewProfiles = "tabby-profiles.yaml",
    [string]$OutputFile = "tabby-merged.yaml"
)

# Simple YAML parser for Tabby profiles
function Parse-TabbyYaml {
    param([string]$FilePath)

    if (-not (Test-Path $FilePath)) {
        Write-Error "File not found: $FilePath"
        return $null
    }

    $content = Get-Content $FilePath -Raw
    $lines = Get-Content $FilePath

    # Extract profiles section
    $profiles = @()
    $inProfiles = $false
    $currentProfile = $null
    $currentSection = $null
    $currentSubSection = $null
    $indentStack = @()

    foreach ($line in $lines) {
        # Skip empty lines
        if ($line -match '^\s*$') { continue }

        # Check for profiles section start
        if ($line -match '^profiles:') {
            $inProfiles = $true
            continue
        }

        # Check for end of profiles section (another top-level key)
        if ($inProfiles -and $line -match '^[a-zA-Z]' -and $line -notmatch '^\s') {
            $inProfiles = $false
            if ($currentProfile) {
                $profiles += $currentProfile
            }
            continue
        }

        if (-not $inProfiles) { continue }

        # New profile entry
        if ($line -match '^\s{2}-\s*type:\s*(.+)$') {
            if ($currentProfile) {
                $profiles += $currentProfile
            }
            $currentProfile = @{
                type = $Matches[1].Trim()
                name = ""
                host = ""
                user = ""
                port = 22
                id = ""
                rawLines = @($line)
            }
            $currentSection = $null
            continue
        }

        # Profile-level properties
        if ($currentProfile -and $line -match '^\s{2}-\s*(\w+):\s*(.*)$') {
            $key = $Matches[1]
            $value = $Matches[2].Trim()
            $currentProfile[$key] = $value
            $currentProfile.rawLines += $line
            continue
        }

        # Capture remaining lines for reconstruction
        if ($currentProfile) {
            $currentProfile.rawLines += $line

            # Extract key values we need for duplicate detection
            if ($line -match '^\s{4}name:\s*(.+)$') {
                $currentProfile.name = $Matches[1].Trim()
            }
            elseif ($line -match '^\s{4}id:\s*(.+)$') {
                $currentProfile.id = $Matches[1].Trim()
            }
            elseif ($line -match '^\s{6}host:\s*(.+)$') {
                $currentProfile.host = $Matches[1].Trim()
            }
            elseif ($line -match '^\s{6}user:\s*(.+)$') {
                $currentProfile.user = $Matches[1].Trim()
            }
            elseif ($line -match '^\s{6}port:\s*(\d+)$') {
                $currentProfile.port = [int]$Matches[1]
            }
        }
    }

    # Don't forget the last profile
    if ($currentProfile) {
        $profiles += $currentProfile
    }

    return @{
        Profiles = $profiles
        FullContent = $content
    }
}

function Get-ProfileKey {
    param($Profile)
    # Create a unique key based on host, user, and port
    $hostValue = ($Profile.host -replace '^\s+|\s+$', '').Trim()
    $userValue = ($Profile.user -replace '^\s+|\s+$', '').Trim()
    $portValue = if ($Profile.port) { $Profile.port } else { 22 }
    return "$($hostValue)|$($userValue)|$($portValue)".ToLower()
}

# Main execution
Write-Host "Tabby Profile Merger" -ForegroundColor Cyan
Write-Host "====================" -ForegroundColor Cyan
Write-Host ""

# Resolve paths
$existingPath = if ([System.IO.Path]::IsPathRooted($ExistingConfig)) { $ExistingConfig } else { Join-Path (Get-Location) $ExistingConfig }
$newPath = if ([System.IO.Path]::IsPathRooted($NewProfiles)) { $NewProfiles } else { Join-Path (Get-Location) $NewProfiles }
$outputPath = if ([System.IO.Path]::IsPathRooted($OutputFile)) { $OutputFile } else { Join-Path (Get-Location) $OutputFile }

# Check files exist
if (-not (Test-Path $existingPath)) {
    Write-Error "Existing config not found: $existingPath"
    exit 1
}

if (-not (Test-Path $newPath)) {
    Write-Error "New profiles file not found: $newPath"
    exit 1
}

Write-Host "Existing config: $existingPath" -ForegroundColor Gray
Write-Host "New profiles: $newPath" -ForegroundColor Gray
Write-Host "Output: $outputPath" -ForegroundColor Gray
Write-Host ""

# Parse both files
$existingData = Parse-TabbyYaml -FilePath $existingPath
$newData = Parse-TabbyYaml -FilePath $newPath

if (-not $existingData -or -not $newData) {
    Write-Error "Failed to parse YAML files"
    exit 1
}

Write-Host "Existing profiles: $($existingData.Profiles.Count)" -ForegroundColor Green
Write-Host "New profiles: $($newData.Profiles.Count)" -ForegroundColor Green
Write-Host ""

# Build lookup of existing profiles
$existingKeys = @{}
foreach ($profile in $existingData.Profiles) {
    $key = Get-ProfileKey -Profile $profile
    $existingKeys[$key] = $profile
    Write-Host "  Existing: $($profile.name) [$($profile.host)]" -ForegroundColor Gray
}

Write-Host ""

# Determine which new profiles to add
$profilesToAdd = @()
$skippedProfiles = @()

foreach ($profile in $newData.Profiles) {
    $key = Get-ProfileKey -Profile $profile
    if ($existingKeys.ContainsKey($key)) {
        $skippedProfiles += @{
            New = $profile
            Existing = $existingKeys[$key]
        }
        Write-Host "  Skipping (duplicate): $($profile.name) [$($profile.host)] - matches '$($existingKeys[$key].name)'" -ForegroundColor Yellow
    }
    else {
        $profilesToAdd += $profile
        Write-Host "  Adding: $($profile.name) [$($profile.host)]" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "Summary:" -ForegroundColor Cyan
Write-Host "  Existing profiles kept: $($existingData.Profiles.Count)" -ForegroundColor White
Write-Host "  New profiles to add: $($profilesToAdd.Count)" -ForegroundColor Green
Write-Host "  Duplicates skipped: $($skippedProfiles.Count)" -ForegroundColor Yellow
Write-Host ""

# Read the existing config and find where profiles section ends
$existingLines = Get-Content $existingPath
$outputLines = @()
$inProfiles = $false
$profilesEnded = $false
$lastProfileLine = -1

# Find the structure of the file
for ($i = 0; $i -lt $existingLines.Count; $i++) {
    $line = $existingLines[$i]

    if ($line -match '^profiles:') {
        $inProfiles = $true
    }
    elseif ($inProfiles -and $line -match '^[a-zA-Z]' -and $line -notmatch '^\s') {
        # This is where profiles section ends
        $lastProfileLine = $i - 1
        $inProfiles = $false
        break
    }
}

if ($lastProfileLine -eq -1) {
    # Profiles section goes to end of file or wasn't found properly
    $lastProfileLine = $existingLines.Count - 1
    # Find the actual last profile line by looking for content
    for ($i = $existingLines.Count - 1; $i -ge 0; $i--) {
        if ($existingLines[$i] -match '^\s{2,}') {
            $lastProfileLine = $i
            break
        }
    }
}

# Build output: existing profiles + new profiles + rest of config
for ($i = 0; $i -le $lastProfileLine; $i++) {
    $outputLines += $existingLines[$i]
}

# Add new profiles
foreach ($profile in $profilesToAdd) {
    foreach ($rawLine in $profile.rawLines) {
        $outputLines += $rawLine
    }
}

# Add rest of config
for ($i = $lastProfileLine + 1; $i -lt $existingLines.Count; $i++) {
    $outputLines += $existingLines[$i]
}

# Write output
$outputLines | Out-File -FilePath $outputPath -Encoding UTF8

Write-Host "Merged config saved to: $outputPath" -ForegroundColor Cyan
Write-Host ""
Write-Host "Total profiles in merged config: $($existingData.Profiles.Count + $profilesToAdd.Count)" -ForegroundColor Green

if ($skippedProfiles.Count -gt 0) {
    Write-Host ""
    Write-Host "Skipped duplicates (existing profiles preserved):" -ForegroundColor Yellow
    foreach ($skip in $skippedProfiles) {
        Write-Host "  - '$($skip.New.name)' matches existing '$($skip.Existing.name)'" -ForegroundColor Gray
    }
}
