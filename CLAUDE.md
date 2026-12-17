# AutoOfficeDaemon

Menu bar app that exposes this Mac's display as a HomeKit switch (via the bundled `hap-swift` package, which has its own `CLAUDE.md`). HomeKit "off" sleeps the display, "on" wakes it; display sleep/wake is reported back to HomeKit.

## Map of shared pieces

### State and settings
- Singleton store for all settings, HomeKit and sleep/wake state — `AODStore` (`AODStore.shared`), `AutoOfficeDaemon/AODStore.swift`
- Persisted settings are `@Published` properties with `didSet` writing to `UserDefaults`, loaded in `AODStore.init` — `AODStore.swift`
- One-shot skip of the next HomeKit sleep request plus a 5 s window for follow-on requests that each skipped one restarts (memory only, cleared on display sleep) — `AODStore.ignoreNextSleepRequest`, `handleSleepRequest()`, `clearIgnoreSleepRequests()`, `AODStore.swift`

### HomeKit
- Bridge/service setup and persistent credentials — `AODStore.setupHAP()`, `configureAndStartHAPServer()`, `AODStore.swift`
- HomeKit switch write handler (sleep/wake requests) — inside `configureAndStartHAPServer()`, `AODStore.swift`
- Push display state to HomeKit — `AODStore.updateHAPSwitch(isOn:)`, `AODStore.swift`
- Pairing persistence — `FilePairingStore` (actor), `AODStore.swift`
- Pairing QR code — `SetupQRCodeSheet`, `AutoOfficeDaemon/ContentView.swift`

### Sleep and wake
- Sleep/wake the display — `AODStore.sleepDisplay(_:force:)`, `AODStore.swift`
- Display sleep/wake notifications → store — `AppDelegate.sleepListener(_:)` → `AODStore.sleepStateChanged(isNowAwake:)`
- Power source checks — `AODStore.hasInternalBattery`, `AODStore.isPluggedIn`, `AODStore.swift`

### Shortcuts (App Intents)
- Intents for Shortcuts and Stream Deck; each returns the resulting state. Type names are a saved-shortcut contract, so don't rename them (nor `IgnoreNextSleepState`'s raw values) — `ToggleIgnoreNextSleepIntent`, `SetIgnoreNextSleepIntent`, `GetIgnoreNextSleepIntent`, `SleepDisplayNowIntent`, `SetDaemonEnabledIntent`, On/Off result type `IgnoreNextSleepState` (AppEnum), `AutoOfficeDaemon/AODIntents.swift`
- App Shortcuts (Siri/Spotlight phrases) — `AODShortcuts`, `AODIntents.swift`
- State file for cheap polling (`~/Library/Application Support/AutoOfficeDaemon/IgnoreNextSleep.txt`, "On"/"Off") — `AODStore.writeIgnoreNextSleepStateFile(forceOff:)`, written from `ignoreNextSleepRequest`'s `didSet`, `AutoOfficeDaemon/AODStore+IgnoreSleepState.swift`
- `autoofficedaemon://ignore-next-sleep/toggle|on|off` links — `AODStore.handleURL(_:)` in `AODStore+IgnoreSleepState.swift`, called from `AppDelegate.application(_:open:)`; scheme registered in `Info.plist` `CFBundleURLTypes`
- Stream Deck key for Ignore Next Sleep (signed Shortcuts, key icons, setup and troubleshooting) — `StreamDeck/README.md`

### LaunchAgent
- Write/load/unload the agent plist — `AODStore.toggleLaunchAgent()`, `unloadAgentIfNeeded()`, `AODStore.swift`

### UI
- Menu bar item, popover, status icon and tooltip — `AppDelegate`, `AutoOfficeDaemon/AppDelegate.swift`
- Popover contents — `ContentView`, `ContentView.swift`
- Ignore Next Sleep button and status, stacked under Sleep Display Now — `IgnoreNextSleepButton`, `ContentView.swift`
- Recent log list — `AODStore.recentLog` / `appendLog(_:isError:)`, shown in `ContentView`
