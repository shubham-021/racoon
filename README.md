# Racoon

A lightweight macOS 26+ menu bar utility that turns the four edges of the built-in MacBook Force Touch trackpad into tactile sliders.

## Features (v1 MVP)
- Assign any of the 4 trackpad edges (Left, Right, Top, Bottom) to:
  - Keyboard Brightness (`CoreBrightness`)
  - Display Brightness (`DisplayServices`)
  - System Volume (`CoreAudio`)
  - Night Shift Warmth (`CBBlueLightClient`)
  - Smooth Scroll (`CGEvent`)
  - Zoom (`CGEvent`)
- Zero-jitter cursor freeze while sliding along an edge (`CGEventTap` on a dedicated high-priority run loop with watchdog + `Escape` panic unlock)
- Entry-origin lock, corner dead zones, typing cooldown, and palm-area filtering
- Haptic detents (`MTActuator` with `NSHapticFeedbackManager` fallback)
- Edge-aligned non-activating HUD pill
- Live 1:1 Trackpad Visualizer in Settings

## Requirements
- macOS 26.0 or newer (Apple Silicon MacBook built-in trackpad)
- Swift 6.2 / Xcode Command Line Tools (or Xcode)

## Build and Run

```bash
./scripts/build-app.sh
open build/Racoon.app
```

To run tests:

```bash
./scripts/run-tests.sh
```

## Permissions
Because Racoon reads raw trackpad touch coordinates and locks the pointer during edge slides, grant both permissions when prompted (or in System Settings -> Privacy & Security):
- **Input Monitoring**
- **Accessibility**

When rebuilding locally with ad-hoc signing (`-`), macOS pins TCC permissions to the exact binary `cdhash`, so every rebuild invalidates trust even at the same bundle ID and path. To keep permissions across builds:

1. Open **Keychain Access -> Certificate Assistant -> Create a Certificate...**, name it `Racoon Dev`, set **Identity Type** to *Self Signed Root* and **Certificate Type** to *Code Signing* (and set Code Signing trust to *Always Trust*), or use an Apple Development certificate.
2. Re-run `./scripts/build-app.sh` (it automatically detects `Racoon Dev`, `Apple Development`, or `CODESIGN_IDENTITY`).

If switching from ad-hoc builds or clearing stale entries, reset TCC caches with:

```bash
./scripts/dev-reset-tcc.sh
```
