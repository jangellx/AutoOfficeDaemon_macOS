//
//  AODIntents.swift
//  AutoOfficeDaemon
//
//  App Intents so Shortcuts (and things that run Shortcuts, like a Stream Deck) can
//  control the daemon. Each returns the resulting state, so a caller can show it.
//
//  The intent type names and IgnoreNextSleepState's raw values are what saved shortcuts
//  store, so don't rename them.
//

import AppIntents

// MARK: - Ignore Next Sleep

// Returned instead of a Bool so the output reads as "On" or "Off" when a Shortcut's result
// becomes text (as a Stream Deck plugin sees it), rather than "Yes"/"No" or "1"/"0".
enum IgnoreNextSleepState: String, AppEnum {
	case on
	case off

	init( _ isOn: Bool ) { self = isOn ? .on : .off }

	static let typeDisplayRepresentation : TypeDisplayRepresentation = "Ignore Next Sleep State"
	static let caseDisplayRepresentations : [IgnoreNextSleepState: DisplayRepresentation] = [
		.on:  "On",
		.off: "Off",
	]
}

struct ToggleIgnoreNextSleepIntent: AppIntent {
	static let title          : LocalizedStringResource = "Toggle Ignore Next Sleep"
	static let description    = IntentDescription( "Turns Ignore Next Sleep on or off, and returns On or Off for its new state. While on, the next HomeKit sleep request (and any in the few seconds after it) is skipped." )
	static let supportedModes : IntentModes = .background

	@MainActor
	func perform() async throws -> some ReturnsValue<IgnoreNextSleepState> {
		let store = AODStore.shared
		store.ignoreNextSleepRequest.toggle()
		return .result( value: IgnoreNextSleepState( store.ignoreNextSleepRequest ) )
	}
}

struct SetIgnoreNextSleepIntent: AppIntent {
	static let title          : LocalizedStringResource = "Set Ignore Next Sleep"
	static let description    = IntentDescription( "Turns Ignore Next Sleep on or off, and returns On or Off for its new state." )
	static let supportedModes : IntentModes = .background

	@Parameter( title: "Ignore Next Sleep", displayName: Bool.IntentDisplayName( true: "On", false: "Off" ) )
	var isOn: Bool

	static var parameterSummary: some ParameterSummary {
		Summary( "Turn Ignore Next Sleep \(\.$isOn)" )
	}

	@MainActor
	func perform() async throws -> some ReturnsValue<IgnoreNextSleepState> {
		let store = AODStore.shared
		store.ignoreNextSleepRequest = isOn
		return .result( value: IgnoreNextSleepState( store.ignoreNextSleepRequest ) )
	}
}

struct GetIgnoreNextSleepIntent: AppIntent {
	static let title          : LocalizedStringResource = "Get Ignore Next Sleep"
	static let description    = IntentDescription( "Returns On or Off for Ignore Next Sleep, without changing it." )
	static let supportedModes : IntentModes = .background

	@MainActor
	func perform() async throws -> some ReturnsValue<IgnoreNextSleepState> {
		.result( value: IgnoreNextSleepState( AODStore.shared.ignoreNextSleepRequest ) )
	}
}

// MARK: - Display

struct SleepDisplayNowIntent: AppIntent {
	static let title          : LocalizedStringResource = "Sleep Display Now"
	static let description    = IntentDescription( "Puts this Mac's display to sleep, the same as the Sleep Display Now button." )
	static let supportedModes : IntentModes = .background

	@MainActor
	func perform() async throws -> some IntentResult {
		AODStore.shared.sleepDisplay( true, force: true )
		return .result()
	}
}

// MARK: - Enabled

struct SetDaemonEnabledIntent: AppIntent {
	static let title          : LocalizedStringResource = "Set AutoOfficeDaemon Enabled"
	static let description    = IntentDescription( "Turns AutoOfficeDaemon on or off, the same as its Enable switch, and returns whether it is now on." )
	static let supportedModes : IntentModes = .background

	@Parameter( title: "Enabled", displayName: Bool.IntentDisplayName( true: "On", false: "Off" ) )
	var isOn: Bool

	static var parameterSummary: some ParameterSummary {
		Summary( "Turn AutoOfficeDaemon \(\.$isOn)" )
	}

	@MainActor
	func perform() async throws -> some ReturnsValue<Bool> {
		let store = AODStore.shared
		store.enabled = isOn
		return .result( value: store.enabled )
	}
}

// MARK: - App Shortcuts

// Get Ignore Next Sleep is left out on purpose: as a Siri phrase it would need a spoken
// dialog, which could also pop up each time a Stream Deck polls it. It's still in Shortcuts.
struct AODShortcuts: AppShortcutsProvider {
	static var appShortcuts: [AppShortcut] {
		AppShortcut(
			intent: ToggleIgnoreNextSleepIntent(),
			phrases: [ "Toggle ignore next sleep in \(.applicationName)" ],
			shortTitle: "Toggle Ignore Next Sleep",
			systemImageName: "moon.zzz"
		)
		AppShortcut(
			intent: SleepDisplayNowIntent(),
			phrases: [ "Sleep the display with \(.applicationName)" ],
			shortTitle: "Sleep Display Now",
			systemImageName: "display"
		)
	}
}
