//
//  AppDelegate.swift
//  AutoOfficeDaemon
//
//  Created by Joe Angell on 1/16/21.
//

import Cocoa
import SwiftUI
import Combine

// The app delegate is used to add a menu bar item for our UI.  The code is mostly
// copied from here: https://medium.com/@acwrightdesign/creating-a-macos-menu-bar-application-using-swiftui-54572a5d5f87
@main
@MainActor
class AppDelegate: NSObject, NSApplicationDelegate {

	var popover:       NSPopover?
	var statusBarItem: NSStatusItem!

	let aodStore:          AODStore          = AODStore.shared								// Initialize and hold onto an instance of our store
	var backgroundActivity: NSObjectProtocol?												// Prevents macOS from automatically terminating the process when idle

	func applicationDidFinishLaunching(_ aNotification: Notification) {
		if ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1" {		// Don't create the status bar icon if we're just running previews in Xcode, or it keeps stealing the focus
			return;
		}

		// Create the status bar item for the menu bar
		self.statusBarItem = NSStatusBar.system.statusItem(withLength: CGFloat(NSStatusItem.variableLength))
		if let button = self.statusBarItem.button {
			button.image = NSImage(named: "AOD-StatusBar-Idle")
			button.action = #selector(TogglePopover(_:))

			// Watch HAP pairing state to update the status icon
			Task { [weak self] in
				guard let self else { return }
				for await isPaired in self.aodStore.$hapIsPaired.values {
					self.updateStatusIcon( isPaired: isPaired )
				}
			}
		}

		// Listen for wake/sleep notifications
		NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector( sleepListener(_:) ), name: NSWorkspace.screensDidSleepNotification, object: nil)
		NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector( sleepListener(_:) ), name: NSWorkspace.screensDidWakeNotification,  object: nil)

		// Hold a background activity assertion so macOS does not automatically terminate this process when idle
		backgroundActivity = ProcessInfo.processInfo.beginActivity(
			options: .userInitiatedAllowingIdleSystemSleep,
			reason: "AutoOfficeDaemon must run continuously to monitor display state and serve HomeKit requests"
		)

		// Start the HAP server
		aodStore.didAppFinishLaunching = true
		if aodStore.enabled {
			aodStore.startHAPServer()
		}
	}

	// Update the status icon based on pairing state and enabled state.
	func updateStatusIcon( isPaired: Bool ) {
		if let button = self.statusBarItem.button {
			if !aodStore.enabled {
				button.image = NSImage( named: "AOD-StatusBar-Idle" )
			} else {
				button.image = NSImage( named: isPaired ? "AOD-StatusBar-Connected" : "AOD-StatusBar-NotConnected" )
			}
		}
		updateTooltip()
	}

	func updateTooltip() {
		guard let button = statusBarItem.button else { return }
		var lines = ["AutoOfficeDaemon"]
		if !aodStore.enabled {
			lines.append( "Disabled" )
		} else if aodStore.hapIsPaired {
			lines.append( "Paired with HomeKit" )
		} else {
			lines.append( "Not paired — setup code: \(aodStore.hapSetupCode)" )
		}
		button.toolTip = lines.joined(separator: "\n")
	}

	@objc func TogglePopover(_ sender: AnyObject?) {
		if let button = self.statusBarItem.button {
			if popover?.isShown ?? false {
				popover?.performClose(nil)

			} else {
				if self.popover == nil {
					// Create the SwiftUI view that provides the popover contents.
					let contentView = ContentView()
						.frame(width: 500)

					// Create the popover that will host our UI
					let hostingController = NSHostingController(rootView: contentView)
					hostingController.sizingOptions = .preferredContentSize
					popover = NSPopover()
					popover?.behavior              = .transient
					popover?.contentViewController = hostingController
				}

				popover?.show(relativeTo: button.bounds, of: button, preferredEdge: NSRectEdge.minY)
				popover?.contentViewController?.view.window?.becomeKey()
			}
		}
	}

	// The popover should close when the user clicks elsewhere, but it seems to stick open for some reason.  This might help...?
	@objc func applicationWillResignActive(_ notification: Notification) {
		if popover?.isShown ?? false {
			popover?.close()
			popover = nil
		}
	}

	func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
		aodStore.unloadAgentIfNeeded()
		return .terminateNow
	}

	func applicationWillTerminate(_ aNotification: Notification) {
		aodStore.stopHAPServer()
		aodStore.writeIgnoreNextSleepStateFile( forceOff: true )	// The flag isn't kept across launches
		popover = nil
	}

	// autoofficedaemon:// links, e.g. from a Stream Deck key running `open -g autoofficedaemon://ignore-next-sleep/toggle`
	func application(_ application: NSApplication, open urls: [URL]) {
		for url in urls {
			aodStore.handleURL( url )
		}
	}

	// Handle display sleep/wake events and forward the new state to the store.
	@objc func sleepListener(_ aNotification: NSNotification) {
		if aNotification.name == NSWorkspace.screensDidSleepNotification {
			print("Display slept; updating HomeKit state")
			aodStore.sleepStateChanged( isNowAwake: false )

		} else if aNotification.name == NSWorkspace.screensDidWakeNotification {
			print("Display woke; updating HomeKit state")
			aodStore.sleepStateChanged( isNowAwake: true )

		} else {
			print("Unknown sleep/wake event")
		}
	}

}
