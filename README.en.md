<div align="center">

# WenjeWin11ImageToolkit

Start from an official Windows 11 ISO and let an AI Agent customize scripts safely—removing unwanted components while preserving core dependencies to deliver a bootable image.

![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11-475569?style=flat-square)
![PowerShell](https://img.shields.io/badge/PowerShell-5.1%2B-2563eb?style=flat-square)
![License](https://img.shields.io/badge/license-MIT-16a34a?style=flat-square)
[![简体中文](https://img.shields.io/badge/lang-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-2563eb?style=flat-square)](README.md)

[Why This Toolkit](#why-this-toolkit) · [Working with an Agent](#working-with-an-agent) · [Quick Start](#quick-start) · [Removal Boundaries & Guide](docs/GUIDE.md)

</div>

```console
> powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Verify-CustomIso.ps1
ISO: 5.42 GB | install.wim: 4.81 GB | boot.wim: 0.51 GB
7z ReferenceCountWarning: False
PROTO Classes\ms-gamingoverlay\shell\open\command -> {'(Default)': 'rundll32.exe'}
PresenceWriter ActivationType -> 0
Policy AllowGameDVR -> 0
Default GameBar -> {'UseNexusForGameBarEnabled': 0, 'ShowStartupPanel': 0}
```

## Why This Toolkit

Asking an AI Agent to write Windows 11 debloating scripts from scratch often breaks subtle system dependencies: removing Edge can wipe out WebView2 and break desktop apps or the Store; stripping Xbox triggers `ms-gamingoverlay` popups whenever a Bluetooth controller connects, kicking fullscreen games to the desktop; forgetting `reg unload` locks WIM commits; and `.cmd` encoding quirks cause silent crashes.

`WenjeWin11ImageToolkit` captures those hard-won lessons into **clear removal/retention boundaries, strict Agent guardrails ([AGENTS.md](AGENTS.md)), and reusable PowerShell build & verification scripts**. Instead of teaching your Agent every pitfall from zero, tell it what you want trimmed and let it follow a proven path to a verified ISO.

## Working with an Agent

1. **Prepare an official ISO**: Download an official Microsoft Windows 11 ISO (or your base image) and open this repository with your AI Agent.
2. **Describe your changes in plain language**: For example:
   > "Using my official Win11 25H2 ISO, remove Edge and OneDrive, disable telemetry and GameBar, keep the Store and WebView2, fix the Bluetooth popup, and optionally embed my tools."
3. **Agent edits, you elevate once, Agent verifies**: The Agent updates the scripts under [AGENTS.md](AGENTS.md) rules and runs syntax checks. You right-click [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) and choose **Run as administrator** (or use [Resume-PackIsoAsAdmin.cmd](Resume-PackIsoAsAdmin.cmd) to resume from WIM export). Finally, the Agent runs the read-only verification script and hands off the output ISO.

## What's Baked In

- **Safe removal list**: Targets the Edge browser and `EdgeUpdate` auto-reinstallers, `OneDriveSetup.exe` and default-user autostart, Xbox / GameBar packages, bloatware, and telemetry.
- **Non-negotiable retention boundaries**: Always preserves `Microsoft-Edge-WebView`, Microsoft Store, `WindowsTerminal`, firewall services (`BFE` / `mpssvc`), and `GameInputSvc` so everyday apps, terminals, and gamepads keep working.
- **Side-effect fixes out of the box**: Eliminates the Bluetooth `ms-gamingoverlay` focus-stealing popup by writing dummy protocol handlers, taking ownership of `PresenceWriter`, and disabling `GameDVR`; optionally embeds portable CLI tools (`PEA`) when Edge is removed.
- **Reliable packing & read-only checks**: Enforces `try/finally` + GC `reg unload` for offline hives, clean `dism /Export-Image` to eliminate WIM reference-count warnings, and a non-admin verification script to inspect the final ISO.

## Quick Start

### 1. Install Prerequisites

Building a dual BIOS/UEFI bootable ISO requires `oscdimg.exe` (keep > 40 GB free on your working drive). Running the read-only verification script requires `7-Zip` and `python-registry`:

```powershell
winget install --id Microsoft.OSCDIMG -e
winget install --id 7zip.7zip -e
python -m pip install --user python-registry
```

### 2. Configure & Run

```powershell
Copy-Item config.example.json local.config.json
notepad local.config.json
```

Right-click [Run-AllAsAdmin.cmd](Run-AllAsAdmin.cmd) → **Run as administrator** (cleans up the temporary work directory on success), then verify in a regular terminal:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\Verify-CustomIso.ps1
```

If you only want to fix the Xbox/Bluetooth focus popup on your current PC without building an ISO, right-click [Fix-LocalOnlyAsAdmin.cmd](Fix-LocalOnlyAsAdmin.cmd) → **Run as administrator**.

## Learn More

- Agent workflow and strict editing rules: [AGENTS.md](AGENTS.md)
- Removal boundaries, six-step build pipeline, script parameters, and troubleshooting (in Chinese): [docs/GUIDE.md](docs/GUIDE.md)

Licensed under [MIT](LICENSE).
