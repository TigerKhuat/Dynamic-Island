# Notch

A native macOS Dynamic Island prototype built with **SwiftUI + AppKit**. Hover over the top-center island to reveal a small control surface; click its header or pin button to keep it open.

The compact interface includes **real Now Playing controls, a temporary file shelf, and charging status**. Music follows the active player reported by macOS, including Music, Spotify, and browser media such as YouTube. Use your Mac's normal keyboard volume controls; the app does not intercept them.

## Run on your Mac

Requires **macOS 14+** and **Swift 6.0+** (Xcode or Apple Command Line Tools). The MediaRemote adapter is vendored as source and built with Apple's clang; no Homebrew, CMake, backend, account, or API key is needed.

```bash
git clone https://github.com/TigerKhuat/Dynamic-Island.git
cd Dynamic-Island
bash scripts/run.sh
```

The script compiles the executable and media adapter, packages and ad-hoc signs `dist/Notch.app`, then opens it. The app lives in the menu bar and does not appear in the Dock. Open `Package.swift` in Xcode for editing; use the packaged app for music, since it includes the adapter resources and framework. Restart an already-running Notch after rebuilding.

For an optimized local build:

```bash
bash scripts/build.sh release
open dist/Notch.app
```

Ad-hoc signing is intended for local development. Distribution to other Macs will need Developer ID signing and notarization.

To use Notch like a normal installed Mac app, move the built `Notch.app` into
`/Applications` and launch that copy. The app bundle includes its icon and helper
resources. Quit the running copy before replacing it with a newer build.

## Try the prototype

- **Hover** over the island: expand a panel with about half the area of the original prototype (400 × roughly 206 points on a display without a notch). Move away: collapse after a short delay.
- **Click the header or pin icon**: keep the island open. Click the pin again to return to hover behavior.
- **Click the up chevron**: collapse. Escape also collapses while the panel has keyboard focus.
- **Music**: open a player or browser video, then use the centered Play/Pause button, previous/next, and seek bar. Controls follow the capabilities reported by that player. Unsupported skipping/seeking is disabled; live streams do not have a seek bar. There is no volume slider.
- **Progress and layout**: the centered transport row stays fixed independently of the larger, inset artwork. A high-contrast progress track and elapsed/remaining labels remain readable even when seeking is unavailable.
- **Artwork**: uses the actual artwork/thumbnail supplied through macOS Now Playing. YouTube artwork is the video's thumbnail when the browser publishes it. If no artwork is supplied, a music-note placeholder appears. Notch does not scrape tabs or download guessed thumbnails.
- **Playback status**: title, artist/channel, app name, pause state, duration, and elapsed time follow the active Now Playing session. Paused media stays paused. With no active session the app displays Nothing playing, without demo tracks.
- **Files**: drag files or folders onto the island, even when collapsed. It opens the shelf automatically. Alternatively, click the empty shelf or the plus button to choose files.
- **Use a file**: drag a card into another app, double-click to open, or use the context menu to show it in Finder. Scroll horizontally when the shelf has more files.
- **Remove a reference**: use a card's × button, its context menu, or Clear shelf. Original files are never moved or deleted. Duplicate references are ignored.
- **Temporary storage**: references last until you remove them or quit Notch. They are not copies; moving or deleting a source file can make its reference unavailable.
- **Charging**: a small indicator appears only while the Mac is connected to power. Green lightning means actively charging; a plug means connected but not charging (for example, charging is paused or the battery is full). The percentage and state come from IOPowerSources. There is no Power tab or battery polling.
- **Menu bar → Open island / Preview… / Add files…**: open and pin a tab or select files directly.
- **Menu bar → Reconnect music**: restart the media connection if a player or macOS update interrupts it.
- **Notch menu → Launch at login**: register the installed app to open after you sign in to your Mac. This option is also available in the menu bar extra. If macOS asks for approval, use **Approve in Login Items…**. Turn it off here or in System Settings → General → Login Items to stop automatic launch.
- **Menu bar → Collect screenshots · 10 seconds**: enable/disable screenshot intake (enabled by default). See the screenshot workflow below.
- **Menu bar → Open kept screenshots**: find screenshot originals retained by Notch.
- **Menu bar → Move to active display**: move to the display containing the pointer when the action runs.
- **Menu bar → Quit Notch**: exit the app.

The initial display is the first screen with a notch, or the primary screen when there is no notch. Screen changes recalculate positioning. Reduce Motion follows the macOS accessibility setting.

Launch at login uses Apple's `SMAppService.mainApp` and the current macOS
registration status, with no custom launch agent. It is available when Notch is
installed in `/Applications` or the user's `Applications` folder. It starts the
menu bar utility after login, not before the login screen.

The app icon is generated from [Assets/AppIcon/notch-logo.png](Assets/AppIcon/notch-logo.png).
The built-in ImageGen prompt and provenance are recorded in
[Assets/AppIcon/README.md](Assets/AppIcon/README.md). `scripts/build-icon.sh` creates
the standard 16–1024 px macOS icon representations and packages `AppIcon.icns`.
When building inside a restricted agent sandbox, `iconutil` may need to run
outside the sandbox to access macOS Icon Services.

## Screenshot shelf

While collection is enabled, ordinary file-based macOS screenshots (⌘⇧3, ⌘⇧4, or Screenshot → Capture) go to Notch first. The shelf briefly opens with a thumbnail and an independent **10s → Desktop** countdown for each image.

- Do nothing: after 10 seconds, the image moves to Desktop and leaves the shelf.
- Double-click/open the image, choose Copy, press ⌘C on its card, or complete a drag into another app: the image is marked **Kept** and does not auto-save to Desktop.
- A drag in progress holds delivery so the original cannot move underneath the receiving app. Cancelling the drag or dropping it back into the island resumes the original deadline; it does not count as using the image.
- Hovering, selecting the Files tab, or showing a file in Finder does not cancel its countdown.
- Removing an unused image from the shelf hides its card but keeps its pending Desktop delivery. Removing a kept card leaves its original in Notch's storage. Neither action deletes an image.

Notch temporarily changes macOS's screenshot save location and turns off the native floating thumbnail so intake starts promptly. Switching collection off or quitting normally restores the previous screenshot settings and saves remaining unused images to Desktop immediately. A small process-bound recovery helper restores the destination if Notch crashes; pending images are recovered on the next launch. A later manual destination change in Screenshot Options is respected and collection pauses.

Originals and a recovery journal live in `~/Library/Application Support/Notch/Screenshots/`. Kept screenshots survive relaunches; ordinary dropped-file references remain session-only. Desktop name collisions get a suffix and never overwrite existing files. If Desktop access fails, the original stays in Notch and delivery can retry. macOS may request Desktop folder access for this feature.

Clipboard-only screenshots (with Control held) do not create files and bypass this workflow. Screen recording files arriving in the same capture destination pass through to Desktop without a shelf countdown. No Screen Recording permission, screenshot pixels API, keyboard interception, or clipboard monitoring is used to collect screenshots.

## Structure

```text
Sources/Notch/
  NotchApp.swift                App lifecycle and menu bar
  LoginItemController.swift     Native launch-at-login registration and status
  IslandWindowController.swift  Non-activating AppKit panel and placement
  IslandSurfaceView.swift       Native black surface and clipping during resize
  IslandGeometry.swift          Notch-aware screen geometry
  IslandModel.swift             Now Playing UI state and temporary file shelf
  NowPlayingSnapshot.swift      Media metadata, timing, and player capabilities
  NowPlayingService.swift       Streaming metadata and command child processes
  PowerMonitor.swift            System charging events and battery state
  ScreenshotService.swift       Screenshot intake, deadline and drag handling
  ScreenshotStore.swift         Owned images, journal and safe Desktop delivery
  ScreenshotRouting.swift       Reversible system screenshot preferences
  ShelfFileDragView.swift       Accepted/cancelled drag tracking and file cards
  IslandView.swift              SwiftUI interface and vector artwork
Tests/NotchTests/                File shelf, power state, and display geometry checks
Support/Info.plist               Local app bundle configuration
Support/ScreenshotRecoveryMain.swift  Process-bound preference rollback helper
scripts/                        Build and launch helpers
Vendor/MediaRemoteAdapter/      Pinned upstream sources and BSD license
```

The panel's actual frame expands and collapses with the interface, rather than leaving a large invisible window over other apps. A single main-run-loop animation recalculates size and origin together, keeping the top edge attached to the display at every intermediate frame. The native black backing surface and clip update in that same pass; SwiftUI no longer runs a competing spring/position animation. Interrupted transitions restart at the current size. The camera gap is reserved in the header. On displays without a notch, the interface uses a centered pill. The panel joins Spaces and can accompany full-screen windows; exclusive full-screen apps need further validation.

## Music integration

Notch bundles [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) at the revision recorded in [PROVENANCE.md](Vendor/MediaRemoteAdapter/PROVENANCE.md). The app starts its local Perl entry point with the source-built framework, consumes complete newline-delimited JSON snapshots, and sends validated player commands through separate short-lived child processes. Music playback uses no polling subprocess per second, synthetic media-key injection, Automation request, or Accessibility permission. The optional YouTube Skip Ad extension below is separate from ordinary playback.

The helper uses private MediaRemote APIs. Compatibility depends on macOS and on the player publishing metadata and commands; it is not an App Store integration. A player may omit artwork, artist, duration, next/previous, or seek support. Metadata stays on the Mac. The app estimates the live position from the player's timestamp and rate, and resynchronizes on updates. Child processes stop with the app; failures reconnect with bounded backoff and commands have timeouts.

For local development, the terminal sandbox may prevent access to the system media service even when the packaged app works. Do not interpret a sandboxed helper's empty metadata as proof that nothing is playing.

## YouTube Skip Ad (Chrome)

Version 0.6 adds an optional **Skip Ad** pill beside the track title. It appears only while a fresh YouTube tab reports an available native skip button and the current Now Playing source is Google Chrome. Play/Pause stays centered. Clicking sends one request to that exact tab/video/document without activating Chrome. Non-skippable ads and countdowns do not offer the action. This does not block, speed up, seek past, or automatically skip ads.

Install Notch in `/Applications`, then choose **Set up YouTube Skip Ad…** from its menu. This prepares the bundled extension at `~/Library/Application Support/Notch/YouTubeExtension` and the Chrome native-host manifest at `~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.tigerkhuat.notch.youtube.json`. In `chrome://extensions`, enable Developer mode, choose **Load unpacked**, select that extension folder, and reload your YouTube tabs. Chrome may warn that this is an unpacked developer extension. Installation is optional; normal music controls work independently. Safari, Edge, Firefox, Shorts, embeds, and YouTube Music are not supported by this first version.

Extension 0.2 requires `https://www.youtube.com/*`, `nativeMessaging`, a reconnect alarm, and **debugger**. Chrome does not allow debugger as a runtime optional permission, so upgrading from 0.1 requires explicitly accepting this expanded access before loading the new extension. Do not silently replace an installed 0.1 extension. It sends current video ID/title, document nonce, play state and skip availability to Notch; it counts other audible tabs without reading their URLs or titles. There is no server, remote endpoint, history access, cookie access, or ad-network filtering. The native host accepts only this extension’s pinned origin. A private local directory (0700, JSON files 0600) carries bounded messages; state expires after four seconds, commands after three. Duplicate requests, stale documents, ambiguous matching tabs and unrelated players fail closed. A unique audible YouTube tab can be used when an ad replaces the media title; other audible tabs disable that fallback.

Extension 0.1.1 follows YouTube playlist/SPA navigation using Chrome’s current tab URL, even when the content script sender retains its original URL or navigation-finish is delayed by a preroll ad.

Extension 0.2 adds reliable clicks and a Chrome toolbar popup explaining the required permission. Some YouTube ads ignore JavaScript-generated clicks even while the native Skip button is visible. Reliable mode uses Chrome’s debugger input transport for one real button click. Chrome’s debugger permission is powerful and can inspect/control browser tabs; host permissions do not constrain that capability to YouTube. This implementation checks the exact YouTube video/document, obtains an unobstructed button location after attachment, rechecks it immediately before the click, sends only a fixed mouse-event sequence, and detaches in cleanup with a deadline. It never activates a tab, accepts arbitrary debugger methods, or captures network traffic. Chrome displays a warning bar during attachment. Disable or remove the extension in Chrome to revoke the debugger permission. Normal playback and ad detection do not require it.

Extension 0.2.1 addresses content messages to Chrome’s exact document ID when available and records bounded, local failure-stage diagnostics rather than treating every debugger or message error as a missing content script. The latest live test reached the debugger transport but returned a generic failure; the new diagnostics still need a Chrome reload and live retest.

The content script checks YouTube’s real player and visible enabled skip controls again at click time. YouTube can change its DOM; an unrecognized control stays unavailable until the extension is updated. Reload the extension from Chrome’s Extensions page after a Notch extension update. Remove the extension there to disconnect it; the setup manifest and extension folder can also be removed from the paths above.

Validation uses DOM and Chrome API fixtures plus native framing/selection tests. A live skippable ad must still be checked in Chrome; tests cannot guarantee that an ad is served to a particular account or video. In the first live check, detection succeeded but script-click attempts returned failure; the upgraded version requires expanded permission and live validation before claiming end-to-end support.

## Validation

```bash
bash scripts/test.sh
node --test Tests/BrowserExtension/*.test.cjs
bash scripts/build.sh release
```

Tests cover media snapshot decoding, artwork clearing, source identity, timing after sleep, playback-rate handling, player capabilities, live/disabled seeking, intermediate animation geometry, the file shelf, power state, and display placement. GitHub Actions runs the tests and packages a release build including the native adapter on macOS.

Screenshot tests additionally cover the exact 10-second boundary, per-image deadlines, used-image persistence, cancelled/held drags, name collisions, failed Desktop writes, orphan recovery, setting restoration, and stale recovery-helper leases. These tests use isolated temporary folders and in-memory preferences; they do not change screenshot settings or write to your real Desktop.

Manual checks before expanding scope:

- Rapid enter/exit and pin/unpin: no accidental reopening or stuck panel.
- During open/close, the black surface stays attached to the top edge without a transparent seam.
- Play/Pause is centered horizontally; artwork and long titles do not move it.
- Music/Spotify/browser playback: title, artist/channel, actual artwork or fallback, pause/resume, seek, and unsupported controls.
- Music controls and file shelf remain usable without activating the app on hover.
- Drag multiple files from Finder into the collapsed island, then drag a file back into Finder or another app.
- Take a screenshot: verify its countdown, auto-save after 10 seconds, and retention after Copy/open/accepted drop.
- Cancel a screenshot drag, capture several images, quit with pending images, and check restored Screenshot Options.
- Plug/unplug the actual charger; check the difference between charging and charging paused.
- No content overlaps the physical camera housing.
- Move between displays, disconnect an external display, change Spaces, sleep/wake.
- Full-screen Safari/video and Reduce Motion enabled.

## Next

1. Refine animation, hover boundaries, keyboard navigation, and multi-display behavior on physical hardware.
2. Add further display and interaction preferences.

The prototype does not request Accessibility, Screen Recording, or Automation permissions.
