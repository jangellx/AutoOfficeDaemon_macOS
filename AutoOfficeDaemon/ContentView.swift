//
//  ContentView.swift
//  AutoOfficeDaemon
//
//  Created by Joe Angell on 1/16/21.
//

import SwiftUI
import CoreImage

struct ContentView: View {
	@ObservedObject var aodStore = AODStore.shared
	@State private var showingSetupQRCode              = false
	@State private var showingResetPairingConfirmation = false
	@State private var showingFullResetConfirmation    = false

	var body: some View {
		VStack {
			VStack {
				ZStack {
					Rectangle()
						.foregroundStyle( Color( red: 0.5, green: 0.65, blue: 0.7 ) )
						.padding( .leading,  -20 )
						.padding( .trailing, -20 )
						.shadow( radius: 10 )
					HStack {
						Spacer()
						Text( "AutoOfficeDaemon" )
							.font( .title )
							.foregroundStyle(.white)
							.shadow( radius: 10 )
						Spacer()
					}
				}
				.frame( height: 80 )
				.padding(0)

				HStack {
					Spacer()
					Text( "Enable" )
						.font( .title2 )
						.bold()
					Toggle( "Enabled", isOn: $aodStore.enabled )
						.toggleStyle( SwitchToggleStyle( tint: Color.green ) )
						.labelsHidden()
						.frame( height: 40 )
					Spacer()
				}


				// HomeKit
				HStack {
					Text( "HomeKit" )
						.font( .headline )
					Spacer()
				}

				VStack {
					HStack {
						Text( "Setup Code" )
							.frame( width: 100, alignment: .trailing )
						Button(action: { showingSetupQRCode = true }) {
							Text( aodStore.hapSetupCode )
								.font( .system(.body, design: .monospaced) )
								.bold()
								.underline()
						}
						.buttonStyle(.plain)
						.help( "Tap to show QR code for HomeKit pairing" )
						.sheet(isPresented: $showingSetupQRCode) {
							SetupQRCodeSheet(setupCode: aodStore.hapSetupCode, setupID: aodStore.hapSetupID)
						}
						Button(action: {
							NSPasteboard.general.clearContents()
							NSPasteboard.general.setString(aodStore.hapSetupCode, forType: .string)
						}) {
							Image(systemName: "doc.on.clipboard")
						}
						.buttonStyle(.plain)
						.help("Copy setup code to clipboard")
						Spacer()
					}

					HStack {
						Text( "Status" )
							.frame( width: 100, alignment: .trailing )
						Text( aodStore.hapIsPaired ? "● Paired" : "● Not Paired" )
							.font( .caption )
							.foregroundStyle( aodStore.hapIsPaired ? Color.green : .secondary )
						Button( "Reset Pairing" ) {
							showingResetPairingConfirmation = true
						}
						.font( .caption )
						.help( "Clears stored pairings and re-advertises as available. Use if iOS shows the device as already paired." )
						.confirmationDialog(
							"Reset HomeKit Pairing?",
							isPresented: $showingResetPairingConfirmation,
							titleVisibility: .visible
						) {
							Button( "Reset Pairing", role: .destructive ) { aodStore.resetHAPPairing() }
							Button( "Cancel", role: .cancel ) {}
						} message: {
							Text( "Clears stored pairings and restarts the server. iOS will need to re-pair using the setup code above." )
						}
						Button( "Full Reset" ) {
							showingFullResetConfirmation = true
						}
						.font( .caption )
						.help( "Generates a new device ID, identity, and setup code. Use when iOS has blacklisted this device after repeated failures." )
						.confirmationDialog(
							"Full HomeKit Reset?",
							isPresented: $showingFullResetConfirmation,
							titleVisibility: .visible
						) {
							Button( "Full Reset", role: .destructive ) { aodStore.fullResetHAP() }
							Button( "Cancel", role: .cancel ) {}
						} message: {
							Text( "Generates a new device ID, identity, and setup code. Also reset the iOS Home app's HomeKit state before re-pairing." )
						}
						Spacer()
					}

					if !aodStore.hapIsPaired {
						HStack {
							Spacer()
								.frame( width: 104 )
							Text( "Open Home app → Add Accessory → enter the code above" )
								.font( .caption )
								.foregroundStyle( .secondary )
							Spacer()
						}
					}
				}
				.padding( .leading, 10 )


				// Options
				Spacer()
					.frame( height: 20 )
				HStack {
					Text( "Options" )
						.font( .headline )
					Spacer()
				}

				VStack( alignment: .leading ) {
					HStack {
						Spacer()
							.frame( width: 100 )

						VStack( alignment: .leading ) {
							HStack {
								Toggle( "Wait", isOn: $aodStore.waitBeforeReportingSleep )
								TextField( "60", value: $aodStore.secondsBeforeReportingSleep, formatter: NumberFormatter() )
									.frame( width: 30 )
									.disabled( !aodStore.waitBeforeReportingSleep )
								Text( "seconds before reporting display sleep" )
								Spacer()
							}

							Toggle( "Respond to Sleep Requests", isOn: $aodStore.respondToSleepRequest )
								.help( "When true, sleep commands from HomeKit will sleep this machine's display." )

							Toggle( "Respond to Wake Requests",  isOn: $aodStore.respondToWakeRequest  )
								.help( "When true, wake commands from HomeKit will wake this machine's display." )

							Toggle( "Act only when plugged in", isOn: $aodStore.onlyActWhenPluggedIn )
								.help( "When true, sleep and wake commands are only acted on when the device is plugged in. Only applies when an internal battery is available." )
								.disabled( !aodStore.hasInternalBattery )

							HStack {
								Spacer()
									.frame( width: 30 )
								Text( aodStore.isPluggedIn ? "● Plugged in" : "● Not plugged in" )
									.font( .caption )
									.foregroundStyle( aodStore.isPluggedIn ? Color.green : .secondary )
							}
						}
					}
				}
				.padding( .leading, 10 )


				// Utilities
				Spacer()
					.frame( height: 20 )
				HStack {
					Text( "Utilities" )
						.font( .headline )
					Spacer()
				}

				HStack {
					Spacer()
						.frame( width: 100 )
					Button( action: { aodStore.toggleLaunchAgent() } ) {
						Text( aodStore.launchAgentIsLoaded ? "Unload Agent" : "Load Agent" )
							.frame( width: 100 )
					}
					.help( aodStore.launchAgentIsLoaded
						? "Unloads the LaunchAgent. launchd will stop its managed instance."
						: "Loads the LaunchAgent and quits this instance. launchd takes over from here." )
					Text( aodStore.launchAgentIsLoaded ? "● Loaded" : "● Not loaded" )
						.font( .caption )
						.foregroundStyle( aodStore.launchAgentIsLoaded ? Color.green : .secondary )
					Spacer()
				}
				.padding( .bottom, 6 )

				Divider()
					.padding( .horizontal, 40 )

				HStack( alignment: .top ) {
					Spacer()

					// Sleep Now, with Ignore Next Sleep centered under it
					VStack( spacing: 6 ) {
						Button(action: {
							aodStore.sleepDisplay( true, force: true )
						}) {
							Text( "Sleep Display Now" )
								.frame( width: 150 )
						}
						IgnoreNextSleepButton( aodStore: aodStore )
					}

					Spacer()

					// Quit
					Button(action: {
						aodStore.unloadAgentIfNeeded()
						NSApplication.shared.terminate(nil)
					}) {
						Text( "Quit" )
							.frame( width: 150 )
					}
					Spacer()
				}


				// Recent Log
				Spacer()
					.frame( height: 20 )
				HStack {
					Text( "Recent Log" )
						.font( .headline )
					Spacer()
				}

				if aodStore.recentLog.isEmpty {
					Text( "No log entries yet" )
						.font( .caption )
						.foregroundStyle( .secondary )
				} else {
					ScrollView {
						VStack( alignment: .leading, spacing: 3 ) {
							ForEach( aodStore.recentLog ) { entry in
								HStack( alignment: .top, spacing: 6 ) {
									// Date as well as time, since the app can run for days at a time
									Text( entry.date, format: .dateTime.month( .abbreviated ).day().hour().minute() )
										.font( .caption.monospacedDigit() )
										.foregroundStyle( .secondary )
										.frame( width: 110, alignment: .trailing )
									Text( entry.message )
										.font( .caption )
										.foregroundStyle( entry.isError ? Color.red : .primary )
										.frame( maxWidth: .infinity, alignment: .leading )
								}
							}
						}
						.textSelection( .enabled )
						.padding( 4 )
					}
					.frame( height: 100 )
					.background( Color( NSColor.textBackgroundColor ) )
					.clipShape( RoundedRectangle( cornerRadius: 4 ) )
				}
			}
			.padding( .leading,  20 )
			.padding( .trailing, 20 )
			.onAppear { aodStore.checkLaunchAgentStatus() }

			VStack {
				ZStack( alignment: .top ) {
					Rectangle()
						.foregroundStyle( Color( red: 0.3, green: 0.5, blue: 0.6 ) )
						.frame( height: 60 )
						.shadow( radius: 10 )
					HStack( alignment: .top ) {
						Text( "Status" )
							.foregroundStyle( .white )
						Text( aodStore.statusString ?? "OK" )
							.foregroundStyle( .white )
							.lineLimit( 2 )
						Spacer()
					}
					.padding( 5 )
					.padding( .horizontal, 3 )
				}
			}
			.padding( 0 )
		}
	}
}


// MARK: - Ignore Next Sleep

// Arms (or cancels) a one-shot skip of the next HomeKit sleep request, with its status centered below.
private struct IgnoreNextSleepButton: View {
	@ObservedObject var aodStore: AODStore

	var body: some View {
		VStack( spacing: 2 ) {
			Button( action: { aodStore.ignoreNextSleepRequest.toggle() } ) {
				Text( aodStore.ignoreNextSleepRequest ? "Cancel Ignore" : "Ignore Next Sleep" )
					.frame( width: 150 )
			}
			.help( "Skips the next sleep request from HomeKit, and any more in the few seconds after it, so this display stays awake. Turns itself off after that, or if the display sleeps." )
			Text( aodStore.ignoreNextSleepRequest ? "● Next sleep will be ignored" : "● Off" )
				.font( .caption )
				.foregroundStyle( aodStore.ignoreNextSleepRequest ? Color.orange : .secondary )
		}
	}
}


// MARK: - HomeKit QR Code Sheet

private struct SetupQRCodeSheet: View {
	let setupCode: String
	let setupID: String
	@Environment(\.dismiss) private var dismiss

	// Generates the X-HM:// URI that the Home app can scan to auto-fill the setup code.
	// Payload layout (36 bits, base36-encoded to 9 chars):
	//   bits 34-31: category (2 = Bridge)
	//   bits 30-27: flags (0x04 = HAP over IP)
	//   bits 26-0:  setup code integer
	private var hapURL: String {
		let digits = setupCode.replacingOccurrences(of: "-", with: "")
		guard let code = UInt64(digits) else { return "" }
		let payload = (UInt64(2) << 31) | (UInt64(4) << 27) | code
		let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ")
		var base36 = ""
		var n = payload
		while n > 0 { base36 = String(chars[Int(n % 36)]) + base36; n /= 36 }
		while base36.count < 9 { base36 = "0" + base36 }
		return "X-HM://\(base36)\(setupID)"
	}

	private var qrImage: NSImage? {
		guard let data = hapURL.data(using: .ascii) else { return nil }
		let ctx = CIContext()
		guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
		filter.setValue(data,  forKey: "inputMessage")
		filter.setValue("M",   forKey: "inputCorrectionLevel")
		guard let output = filter.outputImage else { return nil }
		let scale = CGFloat(220) / output.extent.width
		let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
		guard let cg = ctx.createCGImage(scaled, from: scaled.extent) else { return nil }
		return NSImage(cgImage: cg, size: CGSize(width: 220, height: 220))
	}

	var body: some View {
		VStack(spacing: 16) {
			Text("Pair with HomeKit")
				.font(.headline)
			Text("Open the Home app, tap  +  → Add Accessory, then scan this code.")
				.font(.caption)
				.foregroundStyle(.secondary)
				.multilineTextAlignment(.center)

			if let image = qrImage {
				Image(nsImage: image)
					.interpolation(.none)
					.resizable()
					.frame(width: 220, height: 220)
					.padding(12)
					.background(Color.white)
					.cornerRadius(10)
			}

			Text(setupCode)
				.font(.system(.title2, design: .monospaced))
				.bold()
				.textSelection(.enabled)

			Text("Or enter the code above manually in the Home app.")
				.font(.caption)
				.foregroundStyle(.secondary)

			Button("Done") { dismiss() }
				.keyboardShortcut(.defaultAction)
		}
		.padding(30)
		.frame(width: 320)
	}
}


struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
			.frame( width: 500 )
    }
}
