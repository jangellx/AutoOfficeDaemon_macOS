//
//  AODStore.swift
//  AutoOfficeDaemon
//
//  Created by Joe Angell on 1/16/21.
//

import Foundation
import SwiftUI
import IOKit.ps
import IOKit.pwr_mgt
import Logging
import HAPSwift
import HAPApple

// Captures all swift-log output (including debug/trace) and prints to the console.
// Bootstrapped before any HAP loggers are created so we see the full pairing exchange.
private struct FullDebugLogHandler: LogHandler {
	let label: String
	var metadata: Logger.Metadata = [:]
	var logLevel: Logger.Level = .trace

	subscript(metadataKey key: String) -> Logger.Metadata.Value? {
		get { metadata[key] }
		set { metadata[key] = newValue }
	}

	func log(event: LogEvent) {
		print("[\(event.level)] \(label): \(event.message)")
	}
}


struct LogEntry: Identifiable {
	let id      = UUID()
	let date    : Date
	let message : String
	let isError : Bool
}

// MARK: - Persistent pairing store

// Conforms to PairingStore (from HAPCrypto) and persists pairings as a JSON file
// so paired controllers survive app restarts without requiring re-pairing.
private actor FilePairingStore: PairingStore {
	private let fileURL  : URL
	private var pairings : [String: Data]
	private let onChange : @Sendable () -> Void

	init(fileURL: URL, onChange: @Sendable @escaping () -> Void) {
		self.fileURL  = fileURL
		self.onChange = onChange
		// Load existing pairings; Data values are stored as base64 strings in JSON
		if let raw     = try? Data(contentsOf: fileURL),
		   let decoded = try? JSONDecoder().decode([String: String].self, from: raw) {
			self.pairings = decoded.compactMapValues { Data(base64Encoded: $0) }
		} else {
			self.pairings = [:]
		}
		print("[FilePairingStore] init — loaded \(self.pairings.count) pairings from disk")
	}

	var isPaired: Bool {
		let result = !pairings.isEmpty
		print("[FilePairingStore] isPaired → \(result) (\(pairings.count) pairings)")
		return result
	}

	func store(controllerIdentifier: String, publicKey: Data) async throws {
		print("[FilePairingStore] store(controllerIdentifier: \(controllerIdentifier), publicKey: \(publicKey.count) bytes)")
		pairings[controllerIdentifier] = publicKey
		try persist()
		onChange()
	}

	func publicKey(for controllerIdentifier: String) async throws -> Data? {
		let result = pairings[controllerIdentifier]
		print("[FilePairingStore] publicKey(for: \(controllerIdentifier)) → \(result == nil ? "nil" : "\(result!.count) bytes")")
		return result
	}

	func remove(controllerIdentifier: String) async throws {
		print("[FilePairingStore] remove(controllerIdentifier: \(controllerIdentifier))")
		pairings.removeValue(forKey: controllerIdentifier)
		try persist()
		onChange()
	}

	func listPairings() async throws -> [(identifier: String, publicKey: Data)] {
		let result = pairings.map { ($0.key, $0.value) }
		print("[FilePairingStore] listPairings() → \(result.count) pairings")
		return result
	}

	func removeAllPairings() async throws {
		print("[FilePairingStore] removeAllPairings()")
		pairings.removeAll()
		try persist()
		onChange()
	}

	private func persist() throws {
		let encoded = Dictionary(uniqueKeysWithValues: pairings.map { ($0.key, $0.value.base64EncodedString()) })
		let data    = try JSONEncoder().encode(encoded)
		try data.write(to: fileURL, options: .atomic)
	}
}


class AODStore: ObservableObject, @unchecked Sendable {
	// MARK: - Singleton
	static let _SingletonSharedInstance = AODStore()
	class var shared : AODStore { return _SingletonSharedInstance }

	// MARK: - Init
	init() {
		let isPreview = ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] == "1"

		if !isPreview {
			// Bootstrap the swift-log system BEFORE setupHAP() creates any HAP loggers.
			// This lets us see debug/trace messages from the HAP library in the console.
			LoggingSystem.bootstrap { label in FullDebugLogHandler(label: label) }
		}

		// Detect prior run via any known key (ListenPort key is from the old HTTP version)
		let hasExistingSettings = UserDefaults.standard.object( forKey: "Enabled"   ) != nil
		                       || UserDefaults.standard.object( forKey: "ListenPort" ) != nil
		if hasExistingSettings {
			if UserDefaults.standard.object( forKey: "Enabled"                    ) != nil { enabled                     = UserDefaults.standard.bool(    forKey: "Enabled"                    ) }
			if UserDefaults.standard.object( forKey: "WaitBeforeReportingSleep"   ) != nil { waitBeforeReportingSleep    = UserDefaults.standard.bool(    forKey: "WaitBeforeReportingSleep"   ) }
			if UserDefaults.standard.object( forKey: "SecondsBeforeReportingSleep") != nil { secondsBeforeReportingSleep = UserDefaults.standard.integer( forKey: "SecondsBeforeReportingSleep") }
			if UserDefaults.standard.object( forKey: "RespondToSleepRequest"      ) != nil { respondToSleepRequest       = UserDefaults.standard.bool(    forKey: "RespondToSleepRequest"      ) }
			if UserDefaults.standard.object( forKey: "RespondToWakeRequest"       ) != nil { respondToWakeRequest        = UserDefaults.standard.bool(    forKey: "RespondToWakeRequest"       ) }
			if UserDefaults.standard.object( forKey: "OnlyActWhenPluggedIn"       ) != nil { onlyActWhenPluggedIn        = UserDefaults.standard.bool(    forKey: "OnlyActWhenPluggedIn"       ) }
		}

		if !isPreview {
			setupHAP()
			writeIgnoreNextSleepStateFile()		// Starts Off each launch; clears a stale file
		}
	}

	// MARK: - Settings

	@Published var enabled : Bool = true {
		didSet {
			UserDefaults.standard.set( enabled, forKey: "Enabled" )
			if enabled { startHAPServer() } else { stopHAPServer() }
		}
	}

	@Published var waitBeforeReportingSleep : Bool = false {
		didSet { UserDefaults.standard.set( waitBeforeReportingSleep, forKey: "WaitBeforeReportingSleep" ) }
	}

	@Published var secondsBeforeReportingSleep : Int = 60 {
		didSet { UserDefaults.standard.set( secondsBeforeReportingSleep, forKey: "SecondsBeforeReportingSleep" ) }
	}

	@Published var respondToSleepRequest : Bool = true {
		didSet { UserDefaults.standard.set( respondToSleepRequest, forKey: "RespondToSleepRequest" ) }
	}

	@Published var respondToWakeRequest : Bool = true {
		didSet { UserDefaults.standard.set( respondToWakeRequest, forKey: "RespondToWakeRequest" ) }
	}

	@Published var onlyActWhenPluggedIn : Bool = true {
		didSet { UserDefaults.standard.set( onlyActWhenPluggedIn, forKey: "OnlyActWhenPluggedIn" ) }
	}

	// MARK: - LaunchAgent

	@Published var launchAgentIsLoaded : Bool = false
	var quittingAfterAgentLoad : Bool = false

	private static let agentLabel = "joeangell.AutoOfficeDaemon.agent"

	private var agentPlistURL: URL {
		FileManager.default.homeDirectoryForCurrentUser
			.appendingPathComponent("Library/LaunchAgents/\(AODStore.agentLabel).plist")
	}

	func checkLaunchAgentStatus() {
		launchAgentIsLoaded = FileManager.default.fileExists(atPath: agentPlistURL.path)
	}

	func toggleLaunchAgent() {
		if launchAgentIsLoaded { unloadAgent() } else { loadAgent() }
	}

	private func loadAgent() {
		let executablePath = Bundle.main.executableURL!.path
		let plist: [String: Any] = [
			"Label":            AODStore.agentLabel,
			"ProgramArguments": [executablePath],
			"RunAtLoad":        true,
			"KeepAlive":        true
		]
		let launchAgentsDir = FileManager.default.homeDirectoryForCurrentUser
			.appendingPathComponent("Library/LaunchAgents")
		do {
			try FileManager.default.createDirectory(at: launchAgentsDir, withIntermediateDirectories: true)
			let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
			try data.write(to: agentPlistURL)
		} catch {
			appendLog("Failed to write agent plist: \(error.localizedDescription)", isError: true)
			return
		}
		let task = Process()
		task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
		task.arguments = ["load", agentPlistURL.path]
		do {
			try task.run()
			task.waitUntilExit()
			if task.terminationStatus == 0 {
				launchAgentIsLoaded = true
				quittingAfterAgentLoad = true
				DispatchQueue.main.async { NSApplication.shared.terminate(nil) }
			} else {
				appendLog("launchctl load exited with status \(task.terminationStatus)", isError: true)
			}
		} catch {
			appendLog("Failed to run launchctl load: \(error.localizedDescription)", isError: true)
		}
	}

	func unloadAgentIfNeeded() {
		guard launchAgentIsLoaded, !quittingAfterAgentLoad else { return }
		unloadAgent()
	}

	private func unloadAgent() {
		let task = Process()
		task.executableURL = URL(fileURLWithPath: "/bin/launchctl")
		task.arguments = ["unload", agentPlistURL.path]
		do {
			try task.run()
			task.waitUntilExit()
		} catch {
			appendLog("Failed to run launchctl unload: \(error.localizedDescription)", isError: true)
		}
		try? FileManager.default.removeItem(at: agentPlistURL)
		launchAgentIsLoaded = false
	}

	// MARK: - HAP Accessory

	@Published var hapSetupCode : String  = ""
	@Published var hapSetupID   : String  = "ACMN"
	@Published var hapIsPaired  : Bool    = false
	@Published var statusString : String? = nil
	@Published var recentLog    : [LogEntry] = []

	// We own hapBridge directly so we can call registerWriteHandler / updateCharacteristic.
	// AppleHAPService keeps its bridge private, but accepts a pre-created bridge in its
	// second init — that lets us hold our own reference.
	private var hapBridge       : HAPBridge?
	private var hapService      : AppleHAPService?
	private var hapPairingStore : FilePairingStore?
	private var hapServerTask   : Task<Void, Never>?
	private var hapAccessoryAID : UInt64?
	private var hapOnIID        : UInt64?

	// IID for the "On" characteristic.
	// HAPBridge.addAccessory assigns IIDs sequentially: Accessory Information service=1,
	// its 6 characteristics=2–7, switch service=8, On characteristic=9.
	private static let switchOnIID: UInt64 = 9

	var didAppFinishLaunching : Bool = false

	private func setupHAP() {
		// Stable setup code — generated once and stored across launches
		let code: String
		if let stored = UserDefaults.standard.string(forKey: "HAPSetupCode"),
		   stored.range(of: #"^\d{3}-\d{2}-\d{3}$"#, options: .regularExpression) != nil {
			code = stored
		} else {
			code = generateSetupCode()
			UserDefaults.standard.set(code, forKey: "HAPSetupCode")
		}
		hapSetupCode = code

		// Stable device ID (MAC-address format) — generated once per installation
		let deviceID: String
		if let stored = UserDefaults.standard.string(forKey: "HAPDeviceID"),
		   stored.range(of: #"^([0-9A-F]{2}:){5}[0-9A-F]{2}$"#, options: .regularExpression) != nil {
			deviceID = stored
		} else {
			deviceID = generateDeviceID()
			UserDefaults.standard.set(deviceID, forKey: "HAPDeviceID")
		}

		// Stable setup ID — 4 alphanumeric chars used in QR codes and mDNS to identify this
		// specific accessory. Must be unique per machine so iOS doesn't match the wrong service
		// when multiple instances are on the same network.
		let setupID: String
		if let stored = UserDefaults.standard.string(forKey: "HAPSetupID"),
		   stored.range(of: #"^[A-Z0-9]{4}$"#, options: .regularExpression) != nil {
			setupID = stored
		} else {
			setupID = generateSetupID()
			UserDefaults.standard.set(setupID, forKey: "HAPSetupID")
		}
		hapSetupID = setupID

		// Persistent pairing storage
		let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
		let storageDir = appSupport.appendingPathComponent("AutoOfficeDaemon")
		try? FileManager.default.createDirectory(at: storageDir, withIntermediateDirectories: true)
		let pairingFileURL = storageDir.appendingPathComponent("pairings.json")

		let pairingStore = FilePairingStore(
			fileURL: pairingFileURL,
			onChange: { [weak self] in
				guard let self = self else { return }
				Task { [weak self] in
					guard let self = self, let store = self.hapPairingStore else { return }
					let paired = await store.isPaired
					DispatchQueue.main.async { self.hapIsPaired = paired }
				}
			}
		)
		hapPairingStore = pairingStore

		// Read initial pairing state synchronously from the file (actor not yet needed)
		if let raw     = try? Data(contentsOf: pairingFileURL),
		   let decoded = try? JSONDecoder().decode([String: String].self, from: raw) {
			hapIsPaired = !decoded.isEmpty
		}

		// Stable HAP identity (Ed25519 key pair) — must be persisted across launches.
		// Without a stable identity the accessory signs M6 with a different key every run,
		// causing iOS to reject the handshake with kUnknownErr (-6700).
		let identity: HAPIdentity
		if let stored = UserDefaults.standard.data(forKey: "HAPIdentityPrivateKey"),
		   let restored = try? HAPIdentity(privateKeyData: stored) {
			identity = restored
		} else {
			identity = HAPIdentity()
			UserDefaults.standard.set(identity.privateKeyData, forKey: "HAPIdentityPrivateKey")
		}

		// Create the HAP bridge (AID=1) and hold it directly.
		// We then pass it to AppleHAPService via the bridge-injection init so we retain
		// a reference for registerWriteHandler and updateCharacteristic.
		let machineName = Host.current().localizedName ?? "AutoOfficeDaemon"
		let bridge = HAPBridge(
			info: AccessoryInfo(
				name:             machineName,
				manufacturer:     "AutoOfficeDaemon",
				model:            "Mac Display Controller",
				serialNumber:     "AOD-001",
				firmwareRevision: "2.0"
			)
		)
		hapBridge = bridge

		hapService = AppleHAPService(
			bridge:       bridge,
			setupCode:    code,
			deviceID:     deviceID,
			setupID:      setupID,
			identity:     identity,
			pairingStore: pairingStore
		)
	}

	func startHAPServer() {
		guard didAppFinishLaunching else { return }
		guard ProcessInfo.processInfo.environment["XCODE_RUNNING_FOR_PREVIEWS"] != "1" else { return }
		guard hapServerTask == nil else { return }

		hapServerTask = Task { [weak self] in
			await self?.configureAndStartHAPServer()
		}
	}

	private func configureAndStartHAPServer() async {
		guard let service = hapService, let bridge = hapBridge else { return }

		do {
			// Add the Display switch accessory (AID=2+).
			// HAPService.`switch` uses HomeKit Switch service UUID 0x49 with a single
			// boolean "On" characteristic — exactly what we need for display sleep/wake.
			let switchService = HAPService.`switch`(startIID: AODStore.switchOnIID)
			let aid = await service.addAccessory(
				info: AccessoryInfo(
					name:             Host.current().localizedName ?? "Display",
					manufacturer:     "AutoOfficeDaemon",
					model:            "Mac Display",
					serialNumber:     "AOD-DISP-001",
					firmwareRevision: "2.0"
				),
				services: [switchService]
			)
			hapAccessoryAID = aid
			hapOnIID = AODStore.switchOnIID

			// Register write handler — called when HomeKit turns the switch on or off.
			// We call on our owned bridge reference because AppleHAPService.bridge is private.
			await bridge.registerWriteHandler(aid: aid, iid: AODStore.switchOnIID) { [weak self] value in
				guard let self = self else { return }
				guard case .bool(let isOn) = value else { return }
				// Dispatch to main thread — IOPMAssertionDeclareUserActivity and Process.run()
				// behave most reliably when called from the main thread.
				DispatchQueue.main.async { [weak self] in
					guard let self = self else { return }
					let canAct = !self.onlyActWhenPluggedIn || self.isPluggedIn
					if isOn {
						if self.respondToWakeRequest  && canAct { self.sleepDisplay(false) }
					} else {
						if self.respondToSleepRequest && canAct { self.handleSleepRequest() }
					}
				}
			}

			// Sync the initial switch state so iOS sees "on" when the display is awake.
			await bridge.updateCharacteristic(aid: aid, iid: AODStore.switchOnIID, value: .bool(isAwake))

			// Start the server — binds a TCP port and advertises via mDNS/Bonjour
			try await service.start(port: 0)

			appendLog("HomeKit accessory server started (setup code: \(hapSetupCode))")

			// Sync pairing state after startup
			if let store = hapPairingStore {
				let paired = await store.isPaired
				DispatchQueue.main.async { self.hapIsPaired = paired }
			}

		} catch {
			DispatchQueue.main.async {
				self.statusString = "HomeKit Error: \(error.localizedDescription)"
			}
			appendLog("HomeKit server failed to start: \(error.localizedDescription)", isError: true)
		}
	}

	func stopHAPServer() {
		hapServerTask?.cancel()
		hapServerTask = nil
		guard let service = hapService else { return }
		Task { await service.stop() }
	}

	func resetHAPPairing() {
		guard hapPairingStore != nil else { return }
		Task {
			try? await hapPairingStore?.removeAllPairings()
			// Stop the old service and recreate with the same credentials but a fresh bridge.
			// Recreating avoids duplicate accessories when configureAndStartHAPServer runs again,
			// and ensures mDNS re-advertises with sf=1 (not paired).
			await hapService?.stop()
			hapServerTask?.cancel()
			hapServerTask = nil
			await MainActor.run { self.setupHAP() }
			try? await Task.sleep(for: .milliseconds(500))
			// The outer task already holds self strongly (and AODStore is a singleton), so no weak capture here
			hapServerTask = Task {
				await self.configureAndStartHAPServer()
			}
			appendLog("HomeKit pairing reset — use setup code \(hapSetupCode) to re-pair")
		}
	}

	// Wipes device ID, identity, setup code, and pairings, then restarts with all-new credentials.
	// Use this when iOS has blacklisted our device after repeated failed pairing attempts.
	func fullResetHAP() {
		Task {
			await hapService?.stop()
			hapServerTask?.cancel()
			hapServerTask = nil

			// Delete all persistent HAP credentials
			UserDefaults.standard.removeObject(forKey: "HAPSetupCode")
			UserDefaults.standard.removeObject(forKey: "HAPDeviceID")
			UserDefaults.standard.removeObject(forKey: "HAPSetupID")
			UserDefaults.standard.removeObject(forKey: "HAPIdentityPrivateKey")

			// Delete pairings file
			let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
			let pairingFileURL = appSupport.appendingPathComponent("AutoOfficeDaemon/pairings.json")
			try? FileManager.default.removeItem(at: pairingFileURL)

			// Reinitialize on the main thread (setupHAP sets @Published vars)
			await MainActor.run { self.setupHAP() }

			try? await Task.sleep(for: .milliseconds(500))

			// The outer task already holds self strongly (and AODStore is a singleton), so no weak capture here
			hapServerTask = Task {
				await self.configureAndStartHAPServer()
			}

			appendLog("HomeKit fully reset — new setup code: \(hapSetupCode). Also reset iOS HomeKit state before pairing.")
		}
	}

	// MARK: - Sleep/Wake Handling

	var isAwake : Bool   = true
	var timer   : Timer? = nil

	// One-shot: when set, the next HomeKit sleep request is skipped and this resets itself.
	// Display sleep also clears it. Kept in memory only, so a relaunch always starts with it off.
	@Published var ignoreNextSleepRequest : Bool = false {
		didSet { writeIgnoreNextSleepStateFile() }
	}

	// After the skipped request, further sleep requests are skipped until this time too,
	// since one automation can set off others that also send sleep requests. Each one skipped
	// pushes it back, so the window ends once no request has arrived for its full length.
	private var ignoreSleepRequestsUntil : ContinuousClock.Instant? = nil
	private static let ignoreSleepRequestsWindow : Duration = .seconds(5)

	// Called on the main thread for a HomeKit sleep request we'd otherwise act on.
	private func handleSleepRequest() {
		// Only use up the skip on a request that would actually sleep the display
		guard enabled, isAwake else { return }

		let now = ContinuousClock.now
		if ignoreNextSleepRequest {
			ignoreNextSleepRequest    = false
			ignoreSleepRequestsUntil  = now + AODStore.ignoreSleepRequestsWindow
			appendLog("Ignored HomeKit sleep request (ignore next sleep was on); ignoring more for \(AODStore.ignoreSleepRequestsWindow.components.seconds) seconds")
		} else if let until = ignoreSleepRequestsUntil, now < until {
			// Each skipped follow-on restarts the window, so a longer chain of automations is covered
			ignoreSleepRequestsUntil = now + AODStore.ignoreSleepRequestsWindow
			appendLog("Ignored follow-on HomeKit sleep request; ignoring more for another \(AODStore.ignoreSleepRequestsWindow.components.seconds) seconds")
		} else {
			ignoreSleepRequestsUntil = nil
			sleepDisplay(true)
			return
		}
		// HomeKit now shows the switch off; put it back on, since the display is still awake
		updateHAPSwitch(isOn: true)
	}

	// Drops an armed skip and any ignore window, e.g. once the display has slept anyway.
	private func clearIgnoreSleepRequests() {
		if ignoreNextSleepRequest { appendLog("Ignore next sleep turned off because the display slept") }
		ignoreNextSleepRequest   = false
		ignoreSleepRequestsUntil = nil
	}

	func sleepDisplay(_ goToSleep: Bool, force: Bool = false) {
		if !enabled && !force { return }
		if isAwake == !goToSleep { return }

		if goToSleep {
			let task = Process()
			task.launchPath = "/usr/bin/env"
			task.arguments  = ["pmset", "displaysleepnow"]
			task.terminationHandler = { t in
				print("displaysleepnow: \(t.terminationStatus == 0 ? "success" : "error")")
			}
			try? task.run()
		} else {
			var assertionID: IOPMAssertionID = 0
			let result = IOPMAssertionDeclareUserActivity(
				"AutoOfficeDaemon remote wake" as CFString,
				kIOPMUserActiveLocal,
				&assertionID
			)
			print("wake result: \(result == kIOReturnSuccess ? "success" : "error")")
		}
	}

	public func sleepStateChanged(isNowAwake: Bool) {
		isAwake = isNowAwake
		if isNowAwake {
			timer?.invalidate()
			timer = nil
			updateHAPSwitch(isOn: true)
		} else {
			clearIgnoreSleepRequests()
			armSleepTimer()
		}
	}

	private func armSleepTimer() {
		timer?.invalidate()
		timer = nil

		if !waitBeforeReportingSleep || secondsBeforeReportingSleep == 0 {
			updateHAPSwitch(isOn: false)
			return
		}

		print("Arming timer for \(secondsBeforeReportingSleep) seconds before reporting sleep to HomeKit")
		timer = Timer.scheduledTimer(
			withTimeInterval: TimeInterval(secondsBeforeReportingSleep),
			repeats: false
		) { [weak self] _ in
			guard let self = self, !self.isAwake else { return }
			self.updateHAPSwitch(isOn: false)
		}
	}

	private func updateHAPSwitch(isOn: Bool) {
		guard let bridge = hapBridge,
			  let aid    = hapAccessoryAID,
			  let iid    = hapOnIID else { return }
		Task {
			await bridge.updateCharacteristic(aid: aid, iid: iid, value: .bool(isOn))
		}
	}

	// MARK: - HAP ID Generators

	private func generateSetupCode() -> String {
		let blacklisted: Set<String> = [
			"000-00-000", "111-11-111", "222-22-222", "333-33-333",
			"444-44-444", "555-55-555", "666-66-666", "777-77-777",
			"888-88-888", "999-99-999", "123-45-678", "876-54-321"
		]
		var code: String
		repeat {
			// Use 100...999 for first/third segments so the 8-digit string never has a
			// leading zero. A leading zero causes an SRP proof mismatch when iOS reconstructs
			// the PIN from the QR code integer without zero-padding.
			code = String(format: "%03d-%02d-%03d",
				Int.random(in: 100...999), Int.random(in: 10...99), Int.random(in: 100...999))
		} while blacklisted.contains(code)
		return code
	}

	private func generateSetupID() -> String {
		let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
		var bytes = [UInt8](repeating: 0, count: 4)
		_ = SecRandomCopyBytes(kSecRandomDefault, 4, &bytes)
		return String(bytes.map { chars[Int($0) % chars.count] })
	}

	private func generateDeviceID() -> String {
		// Locally-administered unicast MAC address (bit 1 set, bit 0 clear in first octet)
		var bytes = [UInt8](repeating: 0, count: 6)
		_ = SecRandomCopyBytes(kSecRandomDefault, 6, &bytes)
		bytes[0] = (bytes[0] | 0x02) & 0xFE
		return bytes.map { String(format: "%02X", $0) }.joined(separator: ":")
	}

	// MARK: - Battery Detection

	var hasInternalBattery : Bool {
		guard
			let psi = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
			let cf  = IOPSCopyPowerSourcesList(psi)?.takeRetainedValue()
		else { return false }
		let psl = cf as [CFTypeRef]
		for ps in psl {
			guard let cfd = IOPSGetPowerSourceDescription(psi, ps)?.takeUnretainedValue() else { return false }
			let d = cfd as! [String: Any]
			guard let psTypeStr = d[kIOPSTypeKey] as? String else { return false }
			if psTypeStr == kIOPSInternalBatteryType { return true }
		}
		return false
	}

	// Devices without a battery always return true.  We also assume plugged in on any error.
	var isPluggedIn : Bool {
		if !hasInternalBattery { return true }
		guard let type = IOPSGetProvidingPowerSourceType(nil)?.takeRetainedValue() else { return true }
		return (type as String) != kIOPMBatteryPowerKey
	}

	func appendLog(_ message: String, isError: Bool = false) {
		let entry = LogEntry(date: Date(), message: message, isError: isError)
		DispatchQueue.main.async {
			self.recentLog.insert(entry, at: 0)
			if self.recentLog.count > 50 { self.recentLog.removeLast() }
		}
	}
}
