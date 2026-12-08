# Notch

A native macOS Dynamic Island prototype built with **SwiftUI + AppKit**. Hover over the top-center island to reveal a small control surface; click its header or pin button to keep it open.

This first version explores the interface and interaction. **Music, volume, and battery are simulated.** Music controls do not play audio or control other apps. The focus countdown works locally, but sessions are not persisted after quitting.

## Run on your Mac

Requires **macOS 14+** and **Swift 6.0+** (Xcode or Apple Command Line Tools). No third-party dependencies, accounts, backend, or API keys.

```bash
git clone https://github.com/TigerKhuat/Dynamic-Island.git
cd Dynamic-Island
bash scripts/run.sh
```

The script compiles the executable, packages and ad-hoc signs `dist/Notch.app`, then opens it. The app lives in the menu bar and does not appear in the Dock. You can also open `Package.swift` in Xcode and run the `Notch` executable scheme.

For an optimized local build:

```bash
bash scripts/build.sh release
open dist/Notch.app
```

Ad-hoc signing is intended for local development. Distribution to other Macs will need Developer ID signing and notarization.

## Try the prototype

- **Hover** over the island: expand it. Move away: collapse after a short delay.
- **Click the header or pin icon**: keep the island open. Click the pin again to return to hover behavior.
- **Click the up chevron**: collapse. Escape also collapses while the panel has keyboard focus.
- **Music**: play/pause the simulated progress, skip between three demo tracks, scrub, and adjust demo volume. No audio is produced.
- **Focus**: choose 15, 25, or 45 minutes; start, pause, or reset. Choosing a preset resets the current session. A running timer is visible in the compact island.
- **Power**: simulate plugging in and unplugging the charger. The battery percentage is a fixed demo value.
- **Menu bar → Open island / Preview…**: open and pin a tab directly.
- **Menu bar → Move to active display**: move to the display containing the pointer when the action runs.
- **Menu bar → Quit Notch**: exit the app.

The initial display is the first screen with a notch, or the primary screen when there is no notch. Screen changes recalculate positioning. Reduce Motion follows the macOS accessibility setting.

## Structure

```text
Sources/Notch/
  NotchApp.swift                App lifecycle and menu bar
  IslandWindowController.swift  Non-activating AppKit panel and placement
  IslandGeometry.swift          Notch-aware screen geometry
  IslandModel.swift             Demo data, presentation state, countdown
  IslandView.swift              SwiftUI interface and vector artwork
Tests/NotchTests/                Countdown and display geometry checks
Support/Info.plist               Local app bundle configuration
scripts/                        Build and launch helpers
```

The panel's actual frame expands and collapses with the interface, rather than leaving a large invisible window over other apps. The camera gap is reserved in the header. On displays without a notch, the interface uses a centered pill. The panel is configured to join Spaces and appear as an auxiliary panel alongside full-screen windows; behavior with exclusive full-screen apps needs further validation.

## Validation

```bash
bash scripts/test.sh
bash scripts/build.sh release
```

The tests cover countdown pause/resume and sleep recovery, one-time completion, preset resets, and placement on a notched display and an external display with a negative origin. GitHub Actions runs the tests and packages a release build on macOS.

Manual checks before expanding scope:

- Rapid enter/exit and pin/unpin: no accidental reopening or stuck panel.
- Music, focus, and power controls remain usable without activating the app on hover.
- No content overlaps the physical camera housing.
- Move between displays, disconnect an external display, change Spaces, sleep/wake.
- Full-screen Safari/video and Reduce Motion enabled.

## Next

1. Refine animation, hover boundaries, keyboard navigation, and multi-display behavior on physical hardware.
2. Connect battery events through IOPowerSources.
3. Prototype Apple Music integration behind a separate media provider.
4. Add the temporary file shelf, preferences, and opt-in launch at login.

The prototype does not request Accessibility, Screen Recording, or Automation permissions.
