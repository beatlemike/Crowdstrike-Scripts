<img src="CrowdStrike%20Scripts%20Icon.png" alt="CrowdStrike Scripts" width="128">

# CrowdStrike Scripts
![platform][platform-Jamf-shield] ![language][language-zshell-shield] ![api][api-CrowdStrike-shield]

**macOS** scripts and extension attributes for use in **Jamf Pro** that install, uninstall, and report the version and last cloud connection of CrowdStrike Falcon.

---

## Overview

| Script | Installs Falcon | Uninstalls Falcon | Reports Version | Reports Last Connection | Uses CrowdStrike API |
|--------|-----------------|-------------------|-----------------|-------------------------|----------------------|
| [Install CrowdStrike Falcon.zsh](Install%20CrowdStrike%20Falcon.zsh) | ✅ | ❌ | ❌ | ❌ | ✅ |
| [Uninstall CrowdStrike Falcon.zsh](Uninstall%20CrowdStrike%20Falcon.zsh) | ❌ | ✅ | ❌ | ❌ | ✅ |
| [CrowdStrike Version EA.zsh](CrowdStrike%20Version%20EA.zsh) | ❌ | ❌ | ✅ | ❌ | ❌ |
| [CrowdStrike Last Connected EA.zsh](CrowdStrike%20Last%20Connected%20EA.zsh) | ❌ | ❌ | ❌ | ✅ | ❌ |

---

## Table of Contents

- [What It Does](#what-it-does)
- [Where It Looks](#where-it-looks)
- [How It Works](#how-it-works)
- [Usage](#usage)
- [Notes for Developers](#notes-for-developers)

---

## What It Does

- Installs the Falcon sensor (N-1 by default) using the CrowdStrike Sensor Installer API
- Uninstalls Falcon using a device-specific maintenance token from the CrowdStrike API
- Reports the installed Falcon version in a Jamf Extension Attribute
- Reports the last time Falcon connected to the CrowdStrike cloud in a Jamf Extension Attribute

---

## Where It Looks

**CrowdStrike Falcon:**
```
/Applications/Falcon.app
```

**System-level paths:**
- `/Applications/Falcon.app/Contents/Resources/falconctl`
- `/private/tmp` (temporary installer download)

**CrowdStrike API endpoints:**
- Tenant API base URL (auto-detected)
- `https://api.crowdstrike.com` (install fallback)
- `https://api.us-2.crowdstrike.com` (uninstall fallback)

**Log file (install and uninstall only):**
```
~/Library/Logs/ORG/<Script Name> YYYY-MM-DD HH.MM.SS.log
```

If no user is logged in, the log is written to `/var/root/Library/Logs/ORG`.

---

## How It Works

### Install CrowdStrike Falcon.zsh

1. **Check for Falcon**
   - Exits successfully if `/Applications/Falcon.app` already exists

2. **Validate parameters**
   - Confirms the API Client ID and Secret were passed in parameters 4 and 5

3. **Detect the API base URL**
   - Finds the tenant's base URL, falling back to `https://api.crowdstrike.com`

4. **Authenticate and find the installer**
   - Gets an OAuth token and looks up the sensor installer (N-1 by default, set with `sensor_version`)

5. **Download the installer**
   - Downloads to `/private/tmp`, retrying up to 10 times

6. **Revoke the OAuth token**

7. **Install Falcon**
   - Installs the package with `installer` and removes the temporary installer file

8. **Verify the install**
   - Confirms `/Applications/Falcon.app` exists

### Uninstall CrowdStrike Falcon.zsh

1. **Check for Falcon**
   - Exits successfully if Falcon is not installed

2. **Validate parameters and get the agent ID**
   - Confirms the API Client ID and Secret were passed in parameters 4 and 5
   - Reads the device's agent ID from `falconctl stats`

3. **Detect the API base URL**
   - Finds the tenant's base URL, falling back to `https://api.us-2.crowdstrike.com`

4. **Authenticate and get the maintenance token**
   - Gets an OAuth token and requests a maintenance uninstall token for the device

5. **Revoke the OAuth token**

6. **Uninstall Falcon**
   - Runs the Falcon uninstall command, passing the maintenance token via stdin

7. **Verify the uninstall**
   - Confirms `/Applications/Falcon.app` was removed

### CrowdStrike Version EA.zsh

1. **Check for Falcon**
   - Looks for the Falcon binary at the expected application path

2. **Get the version**
   - Extracts the sensor version

3. **Report the result**
   - Outputs the version in a Jamf Extension Attribute

### CrowdStrike Last Connected EA.zsh

1. **Find falconctl**
   - Searches `/Applications` for the `falconctl` binary

2. **Read the connection time**
   - Reads the `Established At:` line from `falconctl stats` (the older `Last Established At:` field is now blank)

3. **Clean up the timestamp**
   - Replaces the Unicode narrow no-break space macOS uses before AM/PM with a normal space

4. **Report the result**
   - Converts the timestamp to `YYYY-MM-DD HH:MM:SS` (24-hour) and outputs it in a Jamf Extension Attribute

| Result | Meaning |
|--------|---------|
| `YYYY-MM-DD HH:MM:SS` | Last established cloud connection |
| `1975-07-22 14:30:00` | Falcon is installed but no connection time was found |
| `Not Installed` | `falconctl` was not found |

---

## Usage

Intended to be deployed as Jamf policies (install and uninstall) and Jamf Extension Attributes (version and last connected):

- Must be run as root
- Install and uninstall: run from a Jamf policy scoped to the Mac computers that need it
- Extension Attributes: run at every inventory update on all managed Mac computers
- Requires macOS 12 or later (uses `plutil -extract ... raw` to read API responses)

**Parameters (install and uninstall only):**

| Parameter | Variable | Description | Default |
|-----------|----------|-------------|---------|
| `$4` | | CrowdStrike API Client ID | None (required) |
| `$5` | | CrowdStrike API Client Secret | None (required) |

**API client scopes** (set in the CrowdStrike console):

| Script | Scope |
|--------|-------|
| Install | Sensor Download: Read |
| Uninstall | Sensor update policies: Write |

**Last Connected EA:** set the Extension Attribute **Data Type** to **Date** in Jamf Pro so the result can be used in Smart Group criteria such as "more than x days ago".

---

## Notes for Developers

- The install and uninstall scripts authenticate with CrowdStrike OAuth2 API tokens and revoke the token after use.
- Uninstall requires a device-specific maintenance token retrieved from the CrowdStrike API.
- The install and uninstall scripts log each step to terminal (Jamf policy log) and the log file. API responses and tokens are never written to the log.

  | Prefix | Meaning |
  |--------|---------|
  | ✅ | Step succeeded |
  | ⚠️ | Warning, script continues (e.g. OAuth token revoke failed) |
  | ❌ | Error, script exits with code 1 |

- The Extension Attributes rely on the `falconctl stats` output format. If CrowdStrike changes field names or date formatting, update the `awk` pattern and the `date` input format.

[platform-Jamf-shield]: https://img.shields.io/badge/platform-Jamf-blue
[language-zshell-shield]: https://img.shields.io/badge/language-zshell-green
[api-CrowdStrike-shield]: https://img.shields.io/badge/api-CrowdStrike-purple