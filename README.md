# PuTTY to Tabby Converter

A set of PowerShell scripts to migrate your PuTTY SSH sessions to [Tabby Terminal](https://tabby.sh/).

## Features

- **Convert PuTTY Sessions**: Reads all saved PuTTY sessions from Windows Registry and converts them to Tabby's YAML format
- **Merge Profiles**: Intelligently merges new profiles with existing Tabby configuration, skipping duplicates
- **Preserves Settings**: Maintains hostnames, usernames, ports, private key paths, and port forwarding rules

## Requirements

- Windows (PuTTY stores sessions in Windows Registry)
- PowerShell 5.1 or later
- PuTTY with saved sessions
- Tabby Terminal

## Quick Start

### Step 1: Convert PuTTY Sessions

```powershell
.\Convert-PuttyToTabby.ps1
```

This reads your PuTTY sessions from `HKEY_CURRENT_USER\Software\SimonTatham\PuTTY\Sessions` and creates `tabby-profiles.yaml`.

### Step 2: Merge with Existing Tabby Config (Optional)

If you already have a Tabby configuration with profiles you want to keep:

```powershell
.\Merge-TabbyProfiles.ps1 -ExistingConfig "path\to\your\config.yaml" -NewProfiles "tabby-profiles.yaml" -OutputFile "tabby-merged.yaml"
```

### Step 3: Apply to Tabby

Copy the generated profiles into your Tabby configuration file:
- Windows: `%APPDATA%\tabby\config.yaml`
- macOS: `~/.config/tabby/config.yaml`
- Linux: `~/.config/tabby/config.yaml`

## Scripts

### Convert-PuttyToTabby.ps1

Converts PuTTY sessions from Windows Registry to Tabby YAML format.

**Parameters:**
| Parameter | Default | Description |
|-----------|---------|-------------|
| `-OutputFile` | `tabby-profiles.yaml` | Output file path |

**Example:**
```powershell
.\Convert-PuttyToTabby.ps1 -OutputFile "my-profiles.yaml"
```

**What it converts:**
- Session name
- Hostname (supports `user@host` format)
- Port number
- Username
- Authentication method (password/publicKey)
- Private key file paths (converted to `file://` URI format)
- Port forwarding rules (Local, Remote, Dynamic)

### Merge-TabbyProfiles.ps1

Merges new profiles into an existing Tabby configuration, intelligently skipping duplicates.

**Parameters:**
| Parameter | Default | Description |
|-----------|---------|-------------|
| `-ExistingConfig` | `tabby-old.yaml` | Path to existing Tabby config |
| `-NewProfiles` | `tabby-profiles.yaml` | Path to new profiles to merge |
| `-OutputFile` | `tabby-merged.yaml` | Output file path |

**Duplicate Detection:**
Profiles are considered duplicates if they match on:
- Hostname
- Username
- Port

Existing profiles take precedence when duplicates are found.

**Example:**
```powershell
.\Merge-TabbyProfiles.ps1 -ExistingConfig "C:\Users\You\AppData\Roaming\tabby\config.yaml" -NewProfiles "tabby-profiles.yaml" -OutputFile "tabby-merged.yaml"
```

## Output Format

The generated YAML follows Tabby's profile format:

```yaml
profiles:
  - type: ssh
    name: My Server
    icon: fas fa-desktop
    options:
      host: 192.168.1.100
      port: 22
      user: admin
      algorithms: {}
      input: {}
      privateKeys:
        - >-
          file://C:/Users/You/Keys/my-key.ppk
      auth: publicKey
      forwardedPorts:
        - type: Local
          host: 127.0.0.1
          port: 8080
          targetAddress: localhost
          targetPort: 80
          description: 'Web Server'
    weight: -1
    id: ssh:custom:My-Server:abc12345-...
```

## Notes

- **Private Keys**: PuTTY uses `.ppk` format. Tabby can use these directly, but you may want to convert to OpenSSH format for better compatibility.
- **Passwords**: Passwords are NOT stored in PuTTY registry or migrated. You'll need to enter them manually in Tabby or switch to key-based authentication.
- **Default Settings**: The "Default Settings" session in PuTTY is skipped during conversion.

## Troubleshooting

### "PuTTY sessions not found"
Make sure PuTTY is installed and you have saved sessions. Check if the registry key exists:
```powershell
Test-Path "HKCU:\Software\SimonTatham\PuTTY\Sessions"
```

### Script execution policy error
Run PowerShell as Administrator and execute:
```powershell
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser
```

Or run the script with:
```powershell
powershell -ExecutionPolicy Bypass -File .\Convert-PuttyToTabby.ps1
```

## License

MIT License - feel free to use, modify, and distribute.

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.
