# Notch

A native macOS Dynamic Island prototype built with **SwiftUI + AppKit**. Hover over the top-center island to reveal a small control surface; click its header or pin button to keep it open.

The compact interface includes **demo music, a working temporary file shelf, and real charging status**. Music controls do not play audio or control other apps. Use your Mac's normal keyboard volume controls; the app does not intercept them.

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

- **Hover** over the island: expand a panel with about half the area of the original prototype (400 × roughly 206 points on a display without a notch). Move away: collapse after a short delay.
- **Click the header or pin icon**: keep the island open. Click the pin again to return to hover behavior.
- **Click the up chevron**: collapse. Escape also collapses while the panel has keyboard focus.
- **Music**: play/pause the simulated progress, skip between three demo tracks, and scrub. No audio is produced. There is no volume slider.
- **Files**: drag files or folders onto the island, even when collapsed. It opens the shelf automatically. Alternatively, click the empty shelf or the plus button to choose files.
- **Use a file**: drag a card into another app, double-click to open, or use the context menu to show it in Finder. Scroll horizontally when the shelf has more files.
- **Remove a reference**: use a card's × button, its context menu, or Clear shelf. Original files are never moved or deleted. Duplicate references are ignored.
- **Temporary storage**: references last until you remove them or quit Notch. They are not copies; moving or deleting a source file can make its reference unavailable.
- **Charging**: a small indicator appears only while the Mac is connected to power. Green lightning means actively charging; a plug means connected but not charging (for example, charging is paused or the battery is full). The percentage and state come from IOPowerSources. There is no Power tab or battery polling.
- **Menu bar → Open island / Preview… / Add files…**: open and pin a tab or select files directly.
- **Menu bar → Move to active display**: move to the display containing the pointer when the action runs.
- **Menu bar → Quit Notch**: exit the app.

The initial display is the first screen with a notch, or the primary screen when there is no notch. Screen changes recalculate positioning. Reduce Motion follows the macOS accessibility setting.

## Structure

```text
Sources/Notch/
  NotchApp.swift                App lifecycle and menu bar
  IslandWindowController.swift  Non-activating AppKit panel and placement
  IslandGeometry.swift          Notch-aware screen geometry
  IslandModel.swift             Demo music, presentation state, file shelf
  PowerMonitor.swift            System charging events and battery state
  IslandView.swift              SwiftUI interface and vector artwork
Tests/NotchTests/                File shelf, power state, and display geometry checks
Support/Info.plist               Local app bundle configuration
scripts/                        Build and launch helpers
```

The panel's actual frame expands and collapses with the interface, rather than leaving a large invisible window over other apps. The camera gap is reserved in the header. On displays without a notch, the interface uses a centered pill. The panel is configured to join Spaces and appear as an auxiliary panel alongside full-screen windows; behavior with exclusive full-screen apps needs further validation.

## Validation

```bash
bash scripts/test.sh
bash scripts/build.sh release
```

The tests cover file reference deduplication, keeping original files intact after removal, missing files, file-URL drag-provider loading, connected versus actively charging states, invalid battery capacity, the reduced panel area, and placement on notched and external displays. GitHub Actions runs the tests and packages a release build on macOS.

Manual checks before expanding scope:

- Rapid enter/exit and pin/unpin: no accidental reopening or stuck panel.
- Music controls and file shelf remain usable without activating the app on hover.
- Drag multiple files from Finder into the collapsed island, then drag a file back into Finder or another app.
- Plug/unplug the actual charger; check the difference between charging and charging paused.
- No content overlaps the physical camera housing.
- Move between displays, disconnect an external display, change Spaces, sleep/wake.
- Full-screen Safari/video and Reduce Motion enabled.

## Next

1. Refine animation, hover boundaries, keyboard navigation, and multi-display behavior on physical hardware.
2. Prototype Apple Music integration behind a separate media provider.
3. Add preferences and opt-in launch at login.

The prototype does not request Accessibility, Screen Recording, or Automation permissions.
