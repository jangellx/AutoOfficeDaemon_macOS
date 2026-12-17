//
//  AODStore+IgnoreSleepState.swift
//  AutoOfficeDaemon
//
//  Lightweight ways for other tools (a Stream Deck key, scripts) to read and change
//  Ignore Next Sleep without running a Shortcut, which shows a Live Activity each time:
//
//  - State file: ~/Library/Application Support/AutoOfficeDaemon/IgnoreNextSleep.txt holds
//    "On" or "Off" (no newline), rewritten whenever the flag changes.
//  - Link: autoofficedaemon://ignore-next-sleep/toggle (or /on, /off). Open it with
//    `open -g` to keep the app in the background.
//

import Foundation

extension AODStore {
	static var ignoreNextSleepStateFileURL: URL {
		FileManager.default.urls( for: .applicationSupportDirectory, in: .userDomainMask ).first!
			.appendingPathComponent( "AutoOfficeDaemon/IgnoreNextSleep.txt" )
	}

	// Writes the current flag (or Off, when quitting) to the state file.
	func writeIgnoreNextSleepStateFile( forceOff: Bool = false ) {
		let url  = AODStore.ignoreNextSleepStateFileURL
		let text = ( ignoreNextSleepRequest && !forceOff ) ? "On" : "Off"
		do {
			try FileManager.default.createDirectory( at: url.deletingLastPathComponent(), withIntermediateDirectories: true )
			try Data( text.utf8 ).write( to: url, options: .atomic )
		} catch {
			appendLog( "Couldn't write the Ignore Next Sleep state file: \(error.localizedDescription)", isError: true )
		}
	}

	// Handles autoofficedaemon://ignore-next-sleep/<toggle|on|off>. Returns false for any other link.
	// Called on the main thread from AppDelegate.
	@discardableResult
	func handleURL( _ url: URL ) -> Bool {
		guard url.scheme?.lowercased() == "autoofficedaemon",
		      url.host()?.lowercased() == "ignore-next-sleep" else {
			appendLog( "Ignored unknown link: \(url.absoluteString)", isError: true )
			return false
		}

		// Match the whole path, so e.g. /something/on isn't taken as /on
		switch url.path().lowercased() {
			case "/toggle": ignoreNextSleepRequest.toggle()
			case "/on":     ignoreNextSleepRequest = true
			case "/off":    ignoreNextSleepRequest = false
			default:
				appendLog( "Ignored unknown link: \(url.absoluteString)", isError: true )
				return false
		}
		return true
	}
}
