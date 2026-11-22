# NotchDock

A native macOS app (SwiftUI + AppKit) that lives in your notch: hidden docks for quick-launching apps and a full widget library that reveal when you hover the notch or a screen edge. Its feature set follows ExtraDock's.

## Build & run

Needs only the Xcode Command Line Tools (Swift 6.x). Xcode isn't required.

```bash
./scripts/build-app.sh          # → build/NotchDock.app
open build/NotchDock.app
```

### Installer package

```bash
./scripts/make-installer.sh     # → build/NotchDock-1.0.pkg (universal: Apple Silicon + Intel)
```

The package installs `/Applications/NotchDock.app`, quits any running copy first, and opens the app for the logged-in user when it finishes. The version comes from `CFBundleShortVersionString` in `Resources/Info.plist`.

The package is unsigned unless you have Apple Developer ID certificates. Without them, macOS Gatekeeper warns on first open: right-click the .pkg → **Open**, or allow it in System Settings → Privacy & Security. To produce a signed package:

```bash
APP_SIGN_ID="Developer ID Application: Your Name (TEAMID)" \
PKG_SIGN_ID="Developer ID Installer: Your Name (TEAMID)" ./scripts/make-installer.sh
xcrun notarytool submit build/NotchDock-1.0.pkg --keychain-profile <profile> --wait   # needs Xcode
xcrun stapler staple build/NotchDock-1.0.pkg
```

NotchDock runs as a menu-bar app (no Dock icon). Use the menu-bar icon → **Settings…** to configure it.

## Features

**Docks**
- Multiple docks, each with its own position, behavior and styling
- Any screen, any edge (top/notch, bottom, left, right) or floating anywhere (drag the grip); horizontal or vertical
- Docks on the same screen/edge/alignment merge into one stack (default: apps + widgets in one notch island)
- Per-display assignment, or "All screens"; docks on a disconnected display hide and return to the same spot when it's reconnected
- Visibility: always visible, auto-hide (reveal on hover), or collapse into a single button (expand on hover or click)
- Hide when an app is fullscreen; adjustable reveal/hide delays
- Option to hide the native macOS Dock

**Customization**
- Notch (seamless black), Solid, Transparent, or Liquid Glass backgrounds (glass falls back to a blur on macOS < 26)
- 12 color themes from classic macOS to neon, plus custom background/foreground/accent colors
- Icon size, gap, dock scale, hover magnification, corner radius, running indicators, hover labels
- Background effects: snow, fireworks, sparkles, bubbles
- **Custom icon for any item**: right-click → Change Icon…, or drop an image onto the item's row in Settings

**Items**
- Apps & files, Folder Stacks (grid of contents, sort by date added/modified/name), Links, Separators
- Drag & drop: drop files on an app to open them with it, on a folder to move them in (⌥ to copy), on the dock to add items

**Widget library**
Clock · Calendar · Battery · CPU · Memory · GPU · IP & Wi-Fi · Pomodoro · Click Counter · BPM Metronome (tap tempo) · Stripe Revenue · Shelf · Apps Stack · Trash · Live Dock (mirror the native Dock or show running apps) · Space Awareness (apps in the current Space) · Dock Pet

## Notes
- Settings are stored in `~/Library/Application Support/NotchDock/docks.json`; custom icons are copied to `Icons/` there.
- Stripe keys are kept in the macOS Keychain. Use a restricted read-only key.
- The Wi-Fi name requires Location permission (a macOS rule). The public IP is fetched from api.ipify.org only if you turn that option on.
- The macOS 27 SDK's `@State` macro needs Xcode's plugin, so the code uses `@VState` (an alias for the same property wrapper) to build with the CLT.

## Developer flags
- `NOTCHDOCK_DEMO=1`: load every preset dock without saving
- `NOTCHDOCK_SNAPSHOT=/dir`: render each dock group to PNG
- `NOTCHDOCK_SELFTEST=1`: scripted hover test of reveal/hide
