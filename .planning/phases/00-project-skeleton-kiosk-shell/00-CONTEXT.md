# Phase 0: Project Skeleton & Kiosk Shell - Context

**Gathered:** 2026-04-27
**Status:** Ready for planning
**Mode:** Auto-generated (infrastructure phase — discuss skipped)

<domain>
## Phase Boundary

A signed/notarized empty SoundTemple app boots automatically into a chrome-free, sleep-disabled, notification-suppressed kiosk on a Mac mini and survives a `kill -9` via LaunchAgent.

This phase delivers the kiosk environment — the lockdown shell that every later phase will build inside. No audio, no DSP, no operator UI yet. Just: an app that fills the screen, suppresses every macOS interruption, restarts itself if it crashes, writes its own logs, and self-checks the Screen Recording permission it'll need in Phase 2.

</domain>

<decisions>
## Implementation Decisions

### Project Structure (locked from STACK.md / ARCHITECTURE.md)
- Xcode project at repo root: `SoundTemple.xcodeproj`, app target `SoundTemple`
- Folder layout: `App/` (entry, AppDelegate, KioskHost), `Audio/` with `RealTime/` subfolder enforcement, `UI/`, `Session/`, `Persistence/`, `OSC/`, `Service/`, `Resources/`, `Tests/`
- Swift 5.10+, deployment target macOS 14.4 (deploy on 15.1+)
- Swift Package Manager for OSCKit (orchetect/OSCKit), swift-log
- App Sandbox **OFF** — required for ScreenCaptureKit + LaunchAgent + multi-out routing
- Distribution: Developer ID + notarytool (NOT App Store)

### Kiosk Shell (locked from PITFALLS.md #11/#13/#18/#19)
- `NSWindow` with `.borderless` style + `level = .screenSaver` to sit above menu bar
- `NSApp.presentationOptions = [.hideMenuBar, .hideDock, .disableProcessSwitching, .disableForceQuit, .autoHideMenuBar]`
- System sleep disabled at install time via `pmset -a sleep 0` (documented in install runbook)
- Display sleep disabled via `IOPMAssertionCreateWithName(kIOPMAssertionTypeNoDisplaySleep, ...)`
- Kiosk macOS user is non-admin; no Apple ID, no iCloud, no Calendar, no Mail, no Bluetooth pairing
- Permanent Do Not Disturb via `defaults write com.apple.notificationcenterui doNotDisturb -bool true`
- macOS auto-update disabled via `softwareupdate --schedule off` + Settings lockdown

### Lifecycle (locked from PITFALLS.md #11)
- LaunchAgent plist at `~/Library/LaunchAgents/dev.soundtemple.SoundTemple.plist`
- `KeepAlive = true` so the app restarts within seconds of any crash
- `RunAtLoad = true` paired with macOS auto-login of the kiosk user
- Crash-loop guard: 5 restarts within 60 s triggers a back-off (logged, not silent)

### Permissions (locked from PITFALLS.md #2 + STACK.md TCC)
- On launch, call `CGPreflightScreenCaptureAccess()` to check Screen Recording permission
- If missing: surface a full-screen remediation card with explicit instructions and a one-tap "Open System Settings → Privacy → Screen Recording" deeplink
- App proceeds in a degraded "no capture" mode if permission isn't granted (operator can still see kiosk UI; capture surfaces an error banner)

### Logging (locked from STACK.md)
- `swift-log` with a file backend writing to `~/Library/Application Support/SoundTemple/Logs/`
- Log rotation: 10 files × 10 MB max each (100 MB total cap)
- Log levels: info for normal lifecycle, warn for recoverable issues, error for unrecoverable + crash signal
- No log lines from the audio render thread (Phase 3 will enforce; Phase 0 just sets up the infrastructure)

### Build & Sign
- Apple Developer ID Application certificate (provisioned manually before Phase 0 starts)
- `notarytool` invocation in a `Scripts/notarize.sh` script
- Hardened runtime ON; specific entitlements declared (Screen Recording, audio device access, Mach lookup for service helpers)
- A single notarized `.app` ships at end of Phase 0 to prove the entire pipeline works on the deployment Mac mini

### What's NOT in Phase 0
- No audio engine code (Phase 1)
- No capture (Phase 2)
- No DSP (Phase 3)
- No operator UI (Phase 4) — Phase 0 ships a placeholder "SoundTemple — initializing" splash so we can verify the kiosk shell visibly
- No presets (Phase 6)
- No OSC (Phase 7)

### Claude's Discretion
All implementation details inside the locked decisions above are at Claude's discretion — naming, file organization within folders, helper utility shape, splash design (subject to design language: Dieter Rams + Apple HIG → "as little design as possible"; pure black, white SoundTemple wordmark centered, that's it).

</decisions>

<code_context>
## Existing Code Insights

### Reusable Assets
- `prototype-v1.html` at repo root — visual reference for design language (grayscale, monochrome, generous whitespace, SF Pro typography, hairline dividers, translucent surfaces, pill controls). Phase 0 splash inherits the visual vocabulary.
- No existing Swift code yet — this is the first Swift commit.

### Established Patterns
- N/A (first Swift phase). Phase 0 establishes the patterns:
  - `Audio/RealTime/` folder convention (enforcement boundary for the audio render thread — no Swift runtime, no allocations, no locks; PRs into this folder require manual audit)
  - swift-log file backend convention
  - SwiftUI + AppKit hybrid (SwiftUI for content, AppKit for `NSWindow` kiosk options)

### Integration Points
- Phase 1 will plug into `App/AppDelegate.swift` to instantiate `AudioEngine`
- Phase 4 will replace the splash view in `App/SoundTempleApp.swift` with `OperatorView`
- Phase 6 will add `Service/` editors that the kiosk will gate behind a PIN

</code_context>

<specifics>
## Specific Ideas

- Splash screen: pure black background, white "SoundTemple" wordmark in SF Pro Display (system font, weight 300, tracking -0.01em), centered. No logo, no version number, no progress bar. Directly inspired by "as little design as possible" (Rams principle 10).
- LaunchAgent label `dev.soundtemple.SoundTemple` so the kiosk user can be `soundtemple` and the bundle ID `dev.soundtemple.SoundTemple`.
- Kiosk window cannot be force-quit by default (`.disableForceQuit` in presentation options) — service mode (Phase 6) is the only escape hatch.

</specifics>

<deferred>
## Deferred Ideas

- Apple Configurator / mdmctl-based fully-managed kiosk — overkill for a single-venue install; LaunchAgent + presentation options is the right size for v1.
- A "kiosk health" status endpoint over HTTP/OSC — interesting but Phase 7 (OSC) territory, not Phase 0.
- Boot-to-app via `loginwindow` AutoLaunchedApplicationDictionary — investigated and rejected for v1; LaunchAgent KeepAlive is more robust against crashes.

</deferred>
