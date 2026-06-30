# DéjàView

DéjàView remembers and auto-restores your macOS display arrangements.

## The Problem

When you reconnect a dock or external displays to your Mac, macOS forgets the window positions and sizes from before the disconnect. DéjàView solves this by capturing display layouts as named profiles and automatically applying the matching one when that exact set of displays reconnects.

## Installation

1. Build the release binary:
   ```bash
   swift build -c release
   ```

2. Copy the binary onto your PATH:
   ```bash
   cp .build/release/dejaview /usr/local/bin/
   ```

3. Install the LaunchAgent daemon:
   ```bash
   dejaview install
   ```

The daemon will now start on login and automatically apply matching profiles when displays reconnect.

## Usage

### Save a layout
Capture your current display arrangement as a named profile:
```bash
dejaview save desk
dejaview save home
```

### List profiles
See all saved profiles and which one matches your current displays:
```bash
dejaview list
```

Output shows profile names, display count, and marks the current match (if any).

### Check current state
See what displays are connected now and whether a profile matches:
```bash
dejaview status
```

### Apply a profile
Manually restore a layout to match a saved profile:
```bash
dejaview apply desk
```

### Remove a profile
Delete a saved profile:
```bash
dejaview rm desk
```

### Daemon control
View daemon status or run the daemon manually:
```bash
dejaview daemon
```

To uninstall the daemon and LaunchAgent:
```bash
dejaview uninstall
```

## How Matching Works

Profiles match by **exact display-set identity**. Each display has a stable UUID. A profile applies only when your Mac is connected to exactly the same set of displays (by UUID) that were connected when you saved it.

This means:
- If you save a profile with displays A, B, and C connected, it will only apply when A, B, and C are all connected together.
- Subset matching (applying a 2-display profile when 3 displays are connected) is not supported.
- Display order and position changes are captured and restored.

## Profile Storage

Profiles are stored at `~/.config/dejaview/profiles.json` as JSON. You can inspect or manually edit them, but the normal interface is the CLI.

## Requirements

- **macOS 13 or later** (uses native Quartz APIs for display detection and management)
- Swift 6.0 or later (for building from source)

---

**License:** MIT — Copyright 2026 Robert <robert@emthree.com>
