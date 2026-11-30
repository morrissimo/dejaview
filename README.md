# DéjàView

DéjàView remembers and auto-restores your macOS display arrangements.

[![CI](https://github.com/morrissimo/dejaview/actions/workflows/ci.yml/badge.svg)](https://github.com/morrissimo/dejaview/actions/workflows/ci.yml)
[![License: Apache 2.0](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

## The Problem

When you reconnect a dock or external displays to your Mac, macOS often restores the *wrong* arrangement — most painfully when you have two identical monitors, where macOS can silently swap which panel mirrors and which extends on each reconnect. DéjàView captures your display layouts as named profiles (including mirror relationships) and, via a lightweight background daemon, automatically re-applies the matching one the moment that exact set of displays reconnects.

DéjàView identifies each display by its EDID panel serial when it can read a unique one, and by its CoreGraphics UUID (`CGDisplayCreateUUIDFromDisplayID`) otherwise. The serial matters because on Apple Silicon the CG UUID can stay with a display engine while two same-model panels swap engines on a re-dock. Given a stable identity, DéjàView restores the correct **arrangement** (positions, main display, and mirror/extend roles). What it *can't* fix is two same-model displays with identical or missing serials; see [Known limitations](#known-limitations).

## Requirements

- **macOS 13 or later** at runtime (uses native Quartz display APIs).
- **Xcode 16 / Swift 6** to build from source. See [Building on Command Line Tools only](#building-on-command-line-tools-only-no-xcode) if you don't have full Xcode installed.

## Installation

DéjàView is distributed as source — you build it yourself.

1. Build the release binary:
   ```bash
   swift build -c release
   ```

2. Copy the binary onto your PATH:
   ```bash
   cp .build/release/dejaview /usr/local/bin/
   ```

3. (Optional but recommended) ad-hoc code-sign it so macOS gives it a stable
   identity and stops re-prompting the background-item notice on every rebuild:
   ```bash
   codesign --force --sign - /usr/local/bin/dejaview
   ```

4. Install the LaunchAgent daemon:
   ```bash
   dejaview install
   ```

The daemon now starts at login and re-applies matching profiles automatically
when displays reconnect.

> **Heads-up — "can run in the background" / "unknown developer":** because the
> binary isn't signed with a paid Apple Developer ID, macOS shows a background-item
> notification on install. This is expected and harmless — approve it under
> **System Settings → General → Login Items & Extensions** so the daemon may start
> at login. The ad-hoc signing step above quiets the repeat notifications but the
> "unknown developer" label only goes away with a paid Developer ID + notarization.

## Upgrading

Rebuild, replace the binary, then reinstall the daemon. The reinstall matters:
launchd keeps running the old binary until you do it.

1. Pull the latest source and build:
   ```bash
   git pull
   swift build -c release
   ```

2. Replace the installed binary:
   ```bash
   /bin/cp -f .build/release/dejaview /usr/local/bin/
   ```
   Use `/bin/cp -f` (or `command cp -f`) rather than plain `cp`. If your shell
   aliases `cp` to `cp -i`, the copy prompts before overwriting, and an unconfirmed
   prompt silently leaves the old binary in place.

3. (Optional) Ad-hoc code-sign the new binary:
   ```bash
   codesign --force --sign - /usr/local/bin/dejaview
   ```

4. Restart the daemon on the new binary:
   ```bash
   dejaview uninstall
   dejaview install
   ```

5. Check that `~/Library/Logs/dejaview/dejaview.log` shows a new
   `dejaview daemon started` line.

Step 4 also repairs a LaunchAgent written by v1.0.x, whose `dejaview install` could
write a broken binary path when run from a directory other than the binary's own.

### Upgrading from v1.0.x with two same-model monitors

Profiles saved by v1.0.x identify displays by CoreGraphics UUID only. If two
connected monitors are the same make and model, DéjàView refuses such a profile:
it applies nothing, and it logs and prints a "saved before panel serials" message
that tells you to re-save. `dejaview status` shows
`Decision: profile '<name>' needs re-saving`.

To fix a refused profile:

1. Complete the upgrade steps above, including the daemon restart. A v1.0.x daemon
   left running keeps matching displays by CoreGraphics UUID and reverts your
   manual drags.
2. Arrange the displays correctly. The new daemon doesn't revert your drags while
   the profile is refused.
3. Save the layout under the same name:
   ```bash
   dejaview save <name>
   ```

Re-save only while the layout is physically correct.

Other profiles keep working as before. They may show a soft hint to re-save.

For details, see [Migrating a profile](docs/display-identity.md#migrating-a-profile).

### Downgrading

If you run `save` or `rm` with a v1.0.x binary, it drops the panel serials from
every profile. Re-save your profiles after you return to the newer binary.

## Usage

### Save a layout
Arrange your displays how you like, then capture the current arrangement as a named profile:
```bash
dejaview save desk
dejaview save home
```

### List profiles
See all saved profiles and which one matches your current displays:
```bash
dejaview list
```
Example output:
```text
desk  [3 displays] (matches now)
home  [2 displays]
```

### Check current state
See what displays are connected now and whether a profile matches:
```bash
dejaview status
```
Example output:
```text
Connected displays:
  4B95DB79-75CB-E863-8B06-FE33591EDA65 [built-in] 1792x1120@59 at (0,0) main
    no serial
  D8629C5E-917D-841E-0401-C00E0ECD20D7 [external] 1920x1080@60 at (1792,136)
    serial YCB261701165
  AFB0F297-2EC6-E701-FF65-BA5502CEF699 [external] 1920x1200@60 at (0,0) mirrors 4B95DB79-75CB-E863-8B06-FE33591EDA65
    serial YCB261701158
Decision: layout already matches 'desk'.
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
Run the daemon in the foreground (normally launchd does this for you):
```bash
dejaview daemon
```

To uninstall the daemon and LaunchAgent:
```bash
dejaview uninstall
```

## How Matching Works

Profiles match by **exact display-set identity**. Each display is identified by its
panel serial when one is readable and unique, and by its CoreGraphics UUID otherwise
(see [docs/display-identity.md](docs/display-identity.md)). A profile applies
only when your Mac is connected to exactly the same set of displays that
were connected when you saved it.

This means:
- If you save a profile with displays A, B, and C connected, it only applies when
  A, B, and C are *all* connected together.
- Subset matching (applying a 2-display profile when 3 displays are connected) is
  not supported.
- Positions, resolutions, the main display, and **mirror relationships** are all
  captured and restored.
- When no saved profile matches the currently-connected set (e.g. you undock to
  just the laptop screen), the daemon does nothing — it only ever acts on setups
  you've explicitly saved.

The daemon is event-driven: it sleeps until macOS reports a display change, waits
briefly for the change to settle, then applies the matching profile once. Because
`apply` is idempotent (it does nothing when the layout already matches), it never
loops on the reconfiguration its own changes trigger.

## Known limitations

**Same-model displays need distinct serials.** If two connected displays share a model
and have identical or no readable serials, DéjàView can't tell them apart. It falls
back to the CG UUID, which may move between them, and logs a warning. No software on
any platform can fix this, because the displays report no data that differs.

**The serial comes from a private macOS function.** DéjàView loads
`CoreDisplay_DisplayCreateInfoDictionary` with `dlsym`. We have probed it only on
macOS 26. If it's missing, DéjàView identifies all displays by CG UUID and logs a
warning once per daemon start.

**Profiles saved before panel serials need a re-save in one case.** If an old profile
covers two same-model displays, DéjàView refuses to apply it until you re-save it.
Other old profiles keep working with a hint to re-save. See
[Upgrading from v1.0.x with two same-model monitors](#upgrading-from-v10x-with-two-same-model-monitors).

For the mechanics and hardware evidence, see
**[docs/display-identity.md](docs/display-identity.md)**.

## Profile Storage

Profiles are stored at `~/.config/dejaview/profiles.json` as JSON. You can inspect
or hand-edit them, but the CLI is the normal interface.

## Logs

The daemon writes to `~/Library/Logs/dejaview/`:
- `dejaview.log` — **the log to read.** What the daemon decided and did (applied a
  profile, already matched, no match, warnings).
- `dejaview.err.log` — launchd's capture of the daemon's stderr. **Normally empty** —
  it only gets content if the daemon crashes or fails to start, so empty is healthy.

(Installs from before v1.0.2 also have an always-empty `dejaview.out.log` from a
launchd stdout redirect that has since been removed; it's safe to delete.)

## Development

Run the test suite:
```bash
swift test
```
The suite is unit tests plus six hardware-gated integration tests that read real
displays; the gated tests are skipped unless you opt in on a real multi-display Mac:
```bash
DEJAVIEW_HW_TEST=1 swift test
```
CI runs `swift build` + `swift test` on macOS with Swift 6 on every push.

The code is organized as ports-and-adapters: `DejaViewCore` is pure logic
(Foundation only), `DejaViewSystem` holds the CoreGraphics/Quartz adapters,
`dejaview` is the CLI, and `DejaViewTestSupport` provides fakes so the core can be
exercised end-to-end without hardware.

## Building on Command Line Tools only (no Xcode)

On a Mac with only the Command Line Tools installed (no full Xcode), the toolchain
doesn't vend the `Testing` module, so it's pulled in as a test-only package
dependency (the product binary depends only on swift-argument-parser). Running the
test suite there also needs the SDK's libc++ headers on the include path — without
them you'll hit `'atomic' file not found`. Prefix swift commands with:

```bash
CPLUS_INCLUDE_PATH=/Library/Developer/CommandLineTools/SDKs/MacOSX.sdk/usr/include/c++/v1 swift test
```

Machines with full Xcode installed don't need any of this.

## Support

DéjàView is free and open source. If it saved you a monitor-rearranging headache,
you can leave a tip:

- ☕ **[Ko-fi](https://ko-fi.com/morrissimo)**
- 💜 **[GitHub Sponsors](https://github.com/sponsors/morrissimo)**

---

**License:** Apache License 2.0 — see [LICENSE](LICENSE) and [NOTICE](NOTICE).
