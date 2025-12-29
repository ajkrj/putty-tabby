<#
.SYNOPSIS
    Converts PuTTY sessions from Windows Registry to Tabby terminal configuration format.

.DESCRIPTION
    This script reads PuTTY session configurations from the Windows Registry
    (HKEY_CURRENT_USER\Software\SimonTatham\PuTTY\Sessions) and converts them
    to Tabby's YAML configuration format.

.EXAMPLE
    .\Convert-PuttyToTabby.ps1

.EXAMPLE
    .\Convert-PuttyToTabby.ps1 -OutputFile "my-tabby-profiles.yaml"

.NOTES
    Author: Generated for PuTTY to Tabby migration
    PuTTY stores sessions at: HKEY_CURRENT_USER\Software\SimonTatham\PuTTY\Sessions
#>

param(
    [string]$OutputFile = "tabby-profiles.yaml"
)

$PuttySessionsPath = "HKCU:\Software\SimonTatham\PuTTY\Sessions"

function ConvertTo-TabbyProfile {
    param(
        [string]$SessionName,
        [hashtable]$SessionData
    )

    # URL decode the session name (PuTTY encodes spaces as %20, etc.)
    $decodedName = [System.Uri]::UnescapeDataString($SessionName)

    # Extract host and port
    $rawHostName = $SessionData.HostName
    $port = if ($SessionData.PortNumber) { $SessionData.PortNumber } else { 22 }
    $user = $SessionData.UserName

    # Skip if no hostname (default session or invalid)
    if ([string]::IsNullOrWhiteSpace($rawHostName)) {
        Write-Warning "Skipping session '$decodedName' - no hostname configured"
        return $null
    }

    # Parse hostname - PuTTY sometimes stores as user@host format
    $hostName = $rawHostName
    if ($rawHostName -match '^([^@]+)@(.+)$') {
        # Extract user from host if not already set
        if ([string]::IsNullOrWhiteSpace($user)) {
            $user = $Matches[1]
        }
        $hostName = $Matches[2]
    }

    # Determine authentication method
    $auth = "password"
    $privateKeys = @()

    # Check for private key file
    if (-not [string]::IsNullOrWhiteSpace($SessionData.PublicKeyFile)) {
        $auth = "publicKey"
        # Convert path to file:// URI format for Tabby
        $keyPath = $SessionData.PublicKeyFile -replace '\\', '/'
        $privateKeys += "file://$keyPath"
    }

    # Generate a unique ID
    $guid = [System.Guid]::NewGuid().ToString()
    $sanitizedName = $decodedName -replace '[^a-zA-Z0-9\-_]', '-'
    $id = "ssh:custom:$($sanitizedName):$guid"

    # Build the profile object
    $profile = [ordered]@{
        type = "ssh"
        name = $decodedName
        icon = "fas fa-desktop"
        options = [ordered]@{
            host = $hostName
            port = $port
            user = if ($user) { $user } else { "" }
            algorithms = @{}
            input = @{}
            auth = $auth
            forwardedPorts = @()
        }
        weight = -1
        id = $id
    }

    # Add private keys if using public key auth
    if ($privateKeys.Count -gt 0) {
        $profile.options.privateKeys = $privateKeys
    }

    # Parse port forwarding settings
    # PuTTY stores these in PortForwardings as a string like "L8080=localhost:80,R9000=remotehost:9000"
    if (-not [string]::IsNullOrWhiteSpace($SessionData.PortForwardings)) {
        $forwardedPorts = @()
        $forwards = $SessionData.PortForwardings -split ','

        foreach ($forward in $forwards) {
            if ($forward -match '^([LRD])(\d+)=(.+):(\d+)$') {
                $fwdType = switch ($Matches[1]) {
                    'L' { "Local" }
                    'R' { "Remote" }
                    'D' { "Dynamic" }
                }

                $forwardedPorts += [ordered]@{
                    type = $fwdType
                    host = "127.0.0.1"
                    port = [int]$Matches[2]
                    targetAddress = $Matches[3]
                    targetPort = [int]$Matches[4]
                    description = ""
                }
            }
        }

        if ($forwardedPorts.Count -gt 0) {
            $profile.options.forwardedPorts = $forwardedPorts
        }
    }

    return $profile
}

function Convert-ToYaml {
    param(
        [array]$Profiles
    )

    $yaml = "profiles:`n"

    foreach ($profile in $Profiles) {
        $yaml += "  - type: $($profile.type)`n"
        $yaml += "    name: $($profile.name)`n"
        $yaml += "    icon: $($profile.icon)`n"
        $yaml += "    options:`n"
        $yaml += "      host: $($profile.options.host)`n"

        if ($profile.options.port -and $profile.options.port -ne 22) {
            $yaml += "      port: $($profile.options.port)`n"
        }

        if ($profile.options.user) {
            $yaml += "      user: $($profile.options.user)`n"
        }

        $yaml += "      algorithms: {}`n"
        $yaml += "      input: {}`n"

        # Add private keys if present
        if ($profile.options.privateKeys -and $profile.options.privateKeys.Count -gt 0) {
            $yaml += "      privateKeys:`n"
            foreach ($key in $profile.options.privateKeys) {
                # Handle long paths with YAML folded style
                $yaml += "        - >-`n"
                $yaml += "          $key`n"
            }
        }

        $yaml += "      auth: $($profile.options.auth)`n"

        # Add forwarded ports
        if ($profile.options.forwardedPorts -and $profile.options.forwardedPorts.Count -gt 0) {
            $yaml += "      forwardedPorts:`n"
            foreach ($fwd in $profile.options.forwardedPorts) {
                $yaml += "        - type: $($fwd.type)`n"
                $yaml += "          host: $($fwd.host)`n"
                $yaml += "          port: $($fwd.port)`n"
                $yaml += "          targetAddress: $($fwd.targetAddress)`n"
                $yaml += "          targetPort: $($fwd.targetPort)`n"
                $yaml += "          description: '$($fwd.description)'`n"
            }
        } else {
            $yaml += "      forwardedPorts: []`n"
        }

        $yaml += "    weight: -1`n"
        $yaml += "    id: $($profile.id)`n"
    }

    return $yaml
}

# Main execution
Write-Host "PuTTY to Tabby Converter" -ForegroundColor Cyan
Write-Host "========================" -ForegroundColor Cyan
Write-Host ""

# Check if PuTTY sessions exist
if (-not (Test-Path $PuttySessionsPath)) {
    Write-Error "PuTTY sessions not found at $PuttySessionsPath"
    Write-Host "Make sure PuTTY is installed and has saved sessions."
    exit 1
}

# Get all session names
$sessions = Get-ChildItem -Path $PuttySessionsPath -ErrorAction SilentlyContinue

if ($sessions.Count -eq 0) {
    Write-Warning "No PuTTY sessions found."
    exit 0
}

Write-Host "Found $($sessions.Count) PuTTY session(s)" -ForegroundColor Green
Write-Host ""

$tabbyProfiles = @()

foreach ($session in $sessions) {
    $sessionName = $session.PSChildName

    # Skip the "Default%20Settings" session
    if ($sessionName -eq "Default%20Settings") {
        Write-Host "  Skipping: Default Settings" -ForegroundColor Gray
        continue
    }

    Write-Host "  Processing: $([System.Uri]::UnescapeDataString($sessionName))" -ForegroundColor Yellow

    # Read all properties from the session
    $properties = Get-ItemProperty -Path $session.PSPath

    # Convert to hashtable for easier access
    $sessionData = @{}
    $properties.PSObject.Properties | ForEach-Object {
        $sessionData[$_.Name] = $_.Value
    }

    # Convert to Tabby profile
    $tabbyProfile = ConvertTo-TabbyProfile -SessionName $sessionName -SessionData $sessionData

    if ($tabbyProfile) {
        $tabbyProfiles += $tabbyProfile
        Write-Host "    -> Converted successfully" -ForegroundColor Green
    }
}

Write-Host ""

if ($tabbyProfiles.Count -eq 0) {
    Write-Warning "No valid sessions to convert."
    exit 0
}

# Generate YAML output
$yamlOutput = Convert-ToYaml -Profiles $tabbyProfiles

# Save to file
$outputPath = Join-Path (Get-Location) $OutputFile
$yamlOutput | Out-File -FilePath $outputPath -Encoding UTF8

Write-Host "Successfully converted $($tabbyProfiles.Count) session(s)" -ForegroundColor Green
Write-Host "Output saved to: $outputPath" -ForegroundColor Cyan
Write-Host ""
Write-Host "You can now copy the contents of this file into your Tabby config.yaml" -ForegroundColor White
Write-Host ""

# Also output to console for quick copy
Write-Host "=== YAML Output ===" -ForegroundColor Magenta
Write-Host $yamlOutput
