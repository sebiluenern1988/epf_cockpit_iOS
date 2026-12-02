import Foundation
import CoreBluetooth

/// Separates Log-Objekt, damit Dashboard-Views nicht bei jedem Logeintrag neu zeichnen.
final class DebugLog: ObservableObject {
    static let shared = DebugLog()

    @Published private(set) var lines: [String] = []
    private let maxLines = 400

    func add(_ text: String) {
        DispatchQueue.main.async {
            self.lines.append("\(Self.formatter.string(from: Date()))  \(text)")
            if self.lines.count > self.maxLines {
                self.lines.removeFirst(self.lines.count - self.maxLines)
            }
        }
    }

    func clear() {
        DispatchQueue.main.async { self.lines.removeAll() }
    }

    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}

extension CBUUID {
    /// Passt auf 16-Bit-Kurzform ("F1F1") und 128-Bit-Form mit Bluetooth-Basis-UUID.
    func matches(_ shortID: String) -> Bool {
        let id = uuidString.uppercased()
        return id == shortID || id.hasPrefix("0000" + shortID + "-")
    }
}

final class ScooterConnection: NSObject, ObservableObject {

    enum Phase: Equatable {
        case idle
        case scanning
        case connecting
        case authenticating
        case live
        case reconnecting
    }

    enum DriveMode: String, CaseIterable, Identifiable {
        case kickStart
        case standStop
        var id: String { rawValue }
        var title: String { self == .kickStart ? "Kick Start" : "Stand Stop" }
        var op: UInt8 { self == .kickStart ? DriveOp.kickStart : DriveOp.standStop }
    }

    struct Discovered: Identifiable, Equatable {
        let id: UUID
        let name: String
        var rssi: Int
    }

    /// Namensfilter laut Android-Vorlage: HW_, ePF/EPF, ZYD
    static let namePrefixes = ["hw_", "epf", "zyd"]

    private enum Key {
        static let pin = "pin"
        static let showAll = "showAllDevices"
        static let autoReconnect = "autoReconnect"
        static let lastName = "lastDeviceName"
        static let fullRange = "fullRangeKm"
    }

    // MARK: Einstellungen (persistiert)

    /// Hinweis: Die PIN schützt laut Analyse nur schwach. Ablage daher in UserDefaults.
    @Published var pin: String {
        didSet { UserDefaults.standard.set(pin, forKey: Key.pin) }
    }
    @Published var showAllDevices: Bool {
        didSet { UserDefaults.standard.set(showAllDevices, forKey: Key.showAll) }
    }
    @Published var autoReconnect: Bool {
        didSet { UserDefaults.standard.set(autoReconnect, forKey: Key.autoReconnect) }
    }
    /// Reichweite bei vollem Akku (km), Ausgangswert für die Restreichweiten-Schätzung.
    @Published var fullRangeKm: Double {
        didSet { UserDefaults.standard.set(fullRangeKm, forKey: Key.fullRange) }
    }
    /// Alle empfangenen Frames ins Log schreiben (ca. 8 pro Sekunde, nur zur Fehlersuche).
    @Published var logRawFrames = false

    // MARK: Zustand

    @Published private(set) var bluetoothState: CBManagerState = .unknown
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var devices: [Discovered] = []
    @Published private(set) var errorMessage: String?
    @Published private(set) var deviceModel: String?
    @Published private(set) var deviceName: String?

    @Published private(set) var telemetry: PulseTelemetry?
    @Published private(set) var lastUpdate: Date?
    /// Leistung der letzten 60 s (zwei Werte pro Sekunde), negativ = Rekuperation
    @Published private(set) var powerHistory: [Double] = []
    private var lastHistoryAppend = Date.distantPast
    /// Akkustand und Gesamt-km beim ersten Telemetrie-Paket der Fahrt (für den gemessenen Verbrauch).
    private var rangeStart: (battery: Int, km: Double)?

    /// Restreichweite in km. Sobald ≥ 0,5 km gefahren und ≥ 2 % verbraucht sind, wird der
    /// gemessene Verbrauch (km pro %) genutzt, sonst Akku % × Reichweite bei vollem Akku.
    var rangeEstimate: (km: Double, measured: Bool)? {
        guard let t = telemetry else { return nil }
        if let start = rangeStart {
            let used = start.battery - t.batteryPercent
            let driven = t.totalKm - start.km
            if used >= 2, driven >= 0.5 {
                return (Double(t.batteryPercent) * driven / Double(used), true)
            }
        }
        return (Double(t.batteryPercent) / 100 * fullRangeKm, false)
    }

    /// Wird nur einmal aus der ersten Telemetrie übernommen und danach nur durch
    /// Nutzeraktionen geändert (Kick-Start-Frames kippen sonst das Park-Bit).
    @Published private(set) var parked: Bool?
    @Published private(set) var driveMode: DriveMode = .kickStart
    @Published private(set) var voiceOn: Bool?

    var isLive: Bool { phase == .live }

    // MARK: Intern

    private let log = DebugLog.shared
    private var central: CBCentralManager!
    private var known: [UUID: CBPeripheral] = [:]
    private var peripheral: CBPeripheral?
    private var lastPeripheral: CBPeripheral?
    private var lastName: String?

    private var dataWrite: CBCharacteristic?
    private var dataNotify: CBCharacteristic?
    private var atWrite: CBCharacteristic?
    private var atNotify: CBCharacteristic?
    private var notifying: Set<String> = []

    private var assembler = FrameAssembler()
    private var atBuffer = ""
    private var loggedFirstTelemetry = false

    private var heartbeatTimer: Timer?
    private var heartbeatActive = false
    private var lastHeartbeat = Date.distantPast

    private var authTimeout: DispatchWorkItem?
    private var discoveryTimeout: DispatchWorkItem?
    private var reconnectPhase2: DispatchWorkItem?
    private var reconnectGiveUp: DispatchWorkItem?

    private var wantsScan = false
    private var userInitiatedDisconnect = false
    private var pinRejected = false
    private var reconnectScanning = false

    override init() {
        let defaults = UserDefaults.standard
        pin = defaults.string(forKey: Key.pin) ?? ScooterCommand.defaultPIN
        showAllDevices = defaults.bool(forKey: Key.showAll)
        autoReconnect = (defaults.object(forKey: Key.autoReconnect) as? Bool) ?? true
        lastName = defaults.string(forKey: Key.lastName)
        let storedRange = defaults.double(forKey: Key.fullRange)
        fullRangeKm = storedRange > 0 ? storedRange : 30
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: Scannen & Verbinden

    func startScan() {
        guard phase == .idle || phase == .scanning else { return }
        wantsScan = true
        guard central.state == .poweredOn else { return }
        errorMessage = nil
        devices.removeAll()
        known.removeAll()
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        phase = .scanning
        log.add("Scan gestartet")
    }

    func stopScan() {
        wantsScan = false
        if phase == .scanning {
            central.stopScan()
            phase = .idle
        }
    }

    func connect(to id: UUID) {
        guard let target = known[id] else { return }
        central.stopScan()
        wantsScan = false
        beginConnection(to: target, name: devices.first { $0.id == id }?.name ?? target.name)
    }

    private func beginConnection(to target: CBPeripheral, name: String?) {
        errorMessage = nil
        userInitiatedDisconnect = false
        pinRejected = false
        peripheral = target
        lastPeripheral = target
        target.delegate = self
        deviceName = name
        if let name {
            lastName = name
            UserDefaults.standard.set(name, forKey: Key.lastName)
        }
        phase = .connecting
        log.add("Verbinde mit \(name ?? target.identifier.uuidString)")
        // autoConnect-Optionen gibt es in CoreBluetooth nicht; connect() wartet ohne Timeout.
        central.connect(target, options: nil)
    }

    /// Vom Nutzer ausgelöst: beendet Verbindung und Wiederverbindungsversuche.
    func disconnect() {
        userInitiatedDisconnect = true
        cancelReconnectTimers()
        if let target = peripheral ?? lastPeripheral {
            central.cancelPeripheralConnection(target)
        }
        if central.isScanning { central.stopScan() }
        stopHeartbeat()
        resetSession()
        phase = .idle
    }

    private func resetSession() {
        stopHeartbeat()
        authTimeout?.cancel()
        discoveryTimeout?.cancel()
        peripheral = nil
        dataWrite = nil
        dataNotify = nil
        atWrite = nil
        atNotify = nil
        notifying.removeAll()
        assembler.reset()
        atBuffer = ""
        loggedFirstTelemetry = false
        telemetry = nil
        lastUpdate = nil
        powerHistory = []
        rangeStart = nil
        lastHistoryAppend = .distantPast
        parked = nil
        voiceOn = nil
        deviceModel = nil
    }

    // MARK: Wiederverbinden (zweistufig)

    /// Stufe 1: direkter Verbindungsversuch zum bekannten Peripheral.
    /// Stufe 2: Scan nach dem gespeicherten Gerätenamen (die Pulse Plus nutzt laut Doku
    /// rotierende private Adressen, daher kann ein direkter Versuch scheitern).
    private func beginReconnect() {
        guard let target = lastPeripheral else {
            phase = .idle
            return
        }
        phase = .reconnecting
        reconnectScanning = false
        log.add("Wiederverbinden, Stufe 1 (direkt)")
        target.delegate = self
        central.connect(target, options: nil)

        let toPhase2 = DispatchWorkItem { [weak self] in self?.startReconnectScan() }
        reconnectPhase2 = toPhase2
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: toPhase2)

        let giveUp = DispatchWorkItem { [weak self] in
            guard let self, self.phase == .reconnecting else { return }
            self.log.add("Wiederverbinden aufgegeben")
            self.central.stopScan()
            if let target = self.lastPeripheral { self.central.cancelPeripheralConnection(target) }
            self.errorMessage = "Scooter nicht gefunden. Bitte neu verbinden."
            self.phase = .idle
        }
        reconnectGiveUp = giveUp
        DispatchQueue.main.asyncAfter(deadline: .now() + 70, execute: giveUp)
    }

    private func startReconnectScan() {
        guard phase == .reconnecting, !reconnectScanning else { return }
        reconnectScanning = true
        log.add("Wiederverbinden, Stufe 2 (Scan nach Name)")
        if let target = lastPeripheral { central.cancelPeripheralConnection(target) }
        central.scanForPeripherals(withServices: nil, options: nil)
    }

    private func cancelReconnectTimers() {
        reconnectPhase2?.cancel()
        reconnectGiveUp?.cancel()
        reconnectPhase2 = nil
        reconnectGiveUp = nil
        reconnectScanning = false
    }

    // MARK: Befehle (nur auf Nutzeraktion)

    func setParked(_ park: Bool) {
        guard isLive, parked != nil else { return }
        parked = park
        sendDrive(op: park ? DriveOp.parkingOn : driveMode.op)
    }

    func setDriveMode(_ mode: DriveMode) {
        guard isLive else { return }
        driveMode = mode
        // Wunsch des Nutzers: Der Modus wird sofort beim Umlegen des Schalters gesendet.
        // Achtung (ungeprüft): 0x82/0xA2 heben laut Vorlage ggf. die Parkbremse auf.
        sendDrive(op: mode.op)
    }

    func setVoice(_ on: Bool) {
        guard isLive else { return }
        voiceOn = on
        sendAT(ScooterCommand.voiceCommand(on: on))
    }

    private func sendDrive(op: UInt8) {
        let frame = ScooterCommand.controlFrame(op: op)
        log.add("TX \(frame.hexString)")
        write(frame, to: dataWrite, response: true)
    }

    // MARK: Schreiben

    private func sendAT(_ text: String, masked: String? = nil) {
        log.add("TX (AT) \(masked ?? text)")
        write(Array(text.utf8), to: atWrite, response: true)
    }

    private func write(_ bytes: [UInt8], to characteristic: CBCharacteristic?, response: Bool) {
        guard let peripheral, let characteristic else { return }
        let props = characteristic.properties
        let type: CBCharacteristicWriteType
        if response {
            type = props.contains(.write) ? .withResponse : .withoutResponse
        } else {
            type = props.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
        }
        peripheral.writeValue(Data(bytes), for: characteristic, type: type)
    }

    // MARK: Anmeldung und Start

    private func startAuthenticationIfReady() {
        guard phase == .connecting,
              dataWrite != nil, atWrite != nil,
              notifying.contains(PulseUUID.dataNotify),
              notifying.contains(PulseUUID.atNotify) else { return }

        discoveryTimeout?.cancel()
        phase = .authenticating
        sendAT(ScooterCommand.pinCommand(pin),
               masked: ScooterCommand.pinCommand(String(repeating: "•", count: pin.count)))

        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.phase == .authenticating else { return }
            self.errorMessage = "Keine Antwort auf die PIN-Prüfung. Passt das Gerät zum Protokoll?"
            self.log.add("Timeout bei PIN-Prüfung")
            self.userInitiatedDisconnect = true
            self.disconnectFromScooter()
        }
        authTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: timeout)
    }

    private func disconnectFromScooter() {
        if let target = peripheral { central.cancelPeripheralConnection(target) }
    }

    private func handle(_ reply: ATReply) {
        switch reply {
        case .pinAccepted:
            guard phase == .authenticating else { return }
            authTimeout?.cancel()
            log.add("PIN akzeptiert")
            runStartSequence()
        case .pinRejected:
            authTimeout?.cancel()
            pinRejected = true
            userInitiatedDisconnect = true
            errorMessage = "PIN abgelehnt. Bitte in den Einstellungen prüfen."
            log.add("PIN abgelehnt")
            disconnectFromScooter()
        case .device(let model):
            deviceModel = model
        case .voice(let on):
            voiceOn = on
        }
    }

    /// Abfragen, Init-Burst, dann Heartbeat (Reihenfolge laut Verbindungsablauf der Doku).
    private func runStartSequence() {
        phase = .live
        var steps: [() -> Void] = [
            { [weak self] in self?.sendAT(ScooterCommand.queryDevice) },
            { [weak self] in self?.sendAT(ScooterCommand.queryVoice) }
        ]
        for _ in 0..<ScooterCommand.initFrameCount {
            steps.append { [weak self] in
                self?.log.add("TX \(ScooterCommand.initFrame.hexString)")
                self?.write(ScooterCommand.initFrame, to: self?.dataWrite, response: false)
            }
        }
        steps.append { [weak self] in self?.startHeartbeat() }
        run(steps, at: 0)
    }

    private func run(_ steps: [() -> Void], at index: Int) {
        guard index < steps.count, peripheral != nil else { return }
        steps[index]()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            self?.run(steps, at: index + 1)
        }
    }

    // MARK: Heartbeat

    private func startHeartbeat() {
        guard peripheral != nil else { return }
        heartbeatActive = true
        sendHeartbeat()
        heartbeatTimer?.invalidate()
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: ScooterCommand.heartbeatInterval,
                                              repeats: true) { [weak self] _ in
            self?.sendHeartbeat()
        }
    }

    private func stopHeartbeat() {
        heartbeatActive = false
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
    }

    private func sendHeartbeat() {
        guard heartbeatActive else { return }
        lastHeartbeat = Date()
        write(ScooterCommand.heartbeat, to: dataWrite, response: false)
    }

    /// Hängt den Heartbeat zusätzlich an eingehende Daten. Läuft die App im Hintergrund
    /// (Hintergrundmodus "bluetooth-central"), feuern Timer nicht zuverlässig, die
    /// Telemetrie-Notifications aber wecken die App.
    private func heartbeatIfDue() {
        guard heartbeatActive,
              Date().timeIntervalSince(lastHeartbeat) >= ScooterCommand.heartbeatInterval * 0.9 else { return }
        sendHeartbeat()
    }

    // MARK: Empfang

    private func handleData(_ data: Data) {
        let bytes = [UInt8](data)
        if logRawFrames { log.add("RX \(bytes.hexString)") }
        heartbeatIfDue()

        for frame in assembler.feed(bytes) {
            if let t = PulseParser.telemetry(from: frame) {
                if !loggedFirstTelemetry {
                    loggedFirstTelemetry = true
                    log.add("Erste Telemetrie: \(frame.hexString)")
                }
                if rangeStart == nil { rangeStart = (t.batteryPercent, t.totalKm) }
                if telemetry != t { telemetry = t }
                lastUpdate = Date()
                if Date().timeIntervalSince(lastHistoryAppend) >= 0.5 {
                    lastHistoryAppend = Date()
                    powerHistory.append(t.powerWatts)
                    if powerHistory.count > 120 {
                        powerHistory.removeFirst(powerHistory.count - 120)
                    }
                }
                if parked == nil { parked = t.isParked }
            } else if !logRawFrames, frame.count > 3, frame[3] != 0x00 {
                log.add("Unbekannter Frame: \(frame.hexString)")
            }
        }
    }

    private func handleAT(_ data: Data) {
        let text = String(decoding: data, as: UTF8.self)
        log.add("RX (AT) \(text.trimmingCharacters(in: .whitespacesAndNewlines))")
        atBuffer += text
        let replies = ATReply.parse(atBuffer)
        if !replies.isEmpty || atBuffer.count > 200 { atBuffer = "" }
        replies.forEach(handle)
    }
}

// MARK: - CBCentralManagerDelegate

extension ScooterConnection: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        log.add("Bluetooth-Status: \(central.state.rawValue)")
        if central.state == .poweredOn, wantsScan, phase == .idle {
            startScan()
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover discovered: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        guard RSSI.intValue != 127 else { return }
        let advertised = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        guard let name = discovered.name ?? advertised, !name.isEmpty else { return }

        // Wiederverbinden Stufe 2: auf gespeicherten Namen warten
        if phase == .reconnecting, reconnectScanning {
            if name == lastName {
                central.stopScan()
                cancelReconnectTimers()
                log.add("Scooter per Scan wiedergefunden")
                beginConnection(to: discovered, name: name)
            }
            return
        }

        guard phase == .scanning else { return }
        let lower = name.lowercased()
        let matches = Self.namePrefixes.contains { lower.hasPrefix($0) }
        guard matches || showAllDevices else { return }

        known[discovered.identifier] = discovered
        if let index = devices.firstIndex(where: { $0.id == discovered.identifier }) {
            devices[index].rssi = RSSI.intValue
        } else {
            devices.append(Discovered(id: discovered.identifier, name: name, rssi: RSSI.intValue))
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect connected: CBPeripheral) {
        cancelReconnectTimers()
        peripheral = connected
        lastPeripheral = connected
        connected.delegate = self
        phase = .connecting
        log.add("Verbunden, suche Dienste")
        connected.discoverServices(nil)

        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.phase == .connecting else { return }
            self.errorMessage = "Erwartete Characteristics (F1F1/F1F2/F2F1/F2F2) nicht gefunden."
            self.log.add("Timeout bei der Dienstsuche")
            self.userInitiatedDisconnect = true
            self.disconnectFromScooter()
        }
        discoveryTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: timeout)
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect failed: CBPeripheral,
                        error: Error?) {
        log.add("Verbindung fehlgeschlagen: \(error?.localizedDescription ?? "unbekannt")")
        if phase == .reconnecting {
            startReconnectScan()
            return
        }
        errorMessage = "Verbindung fehlgeschlagen: \(error?.localizedDescription ?? "unbekannt")"
        resetSession()
        phase = .idle
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral disconnected: CBPeripheral,
                        error: Error?) {
        log.add("Getrennt\(error.map { " (\($0.localizedDescription))" } ?? "")")

        // Während des Wiederverbindens kommen Rückmeldungen vom bewusst abgebrochenen Versuch.
        if phase == .reconnecting { return }

        let keepGoing = autoReconnect && !userInitiatedDisconnect && !pinRejected
        resetSession()
        if keepGoing {
            beginReconnect()
        } else {
            if let error, !userInitiatedDisconnect { errorMessage = "Getrennt: \(error.localizedDescription)" }
            phase = .idle
        }
    }
}

// MARK: - CBPeripheralDelegate

extension ScooterConnection: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for service in peripheral.services ?? [] {
            log.add("Dienst \(service.uuid.uuidString)")
            // Den TI-OAD-Dienst (Firmware-Update) bewusst nicht anfassen.
            if service.uuid.uuidString.uppercased().hasPrefix("F000FFC") { continue }
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        for characteristic in service.characteristics ?? [] {
            let uuid = characteristic.uuid
            if uuid.matches(PulseUUID.dataWrite) {
                dataWrite = characteristic
            } else if uuid.matches(PulseUUID.dataNotify) {
                dataNotify = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
            } else if uuid.matches(PulseUUID.atWrite) {
                atWrite = characteristic
            } else if uuid.matches(PulseUUID.atNotify) {
                atNotify = characteristic
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error {
            log.add("Notify-Fehler \(characteristic.uuid.uuidString): \(error.localizedDescription)")
            return
        }
        guard characteristic.isNotifying else { return }
        if characteristic.uuid.matches(PulseUUID.dataNotify) { notifying.insert(PulseUUID.dataNotify) }
        if characteristic.uuid.matches(PulseUUID.atNotify) { notifying.insert(PulseUUID.atNotify) }
        startAuthenticationIfReady()
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard let data = characteristic.value else { return }
        if characteristic === dataNotify {
            handleData(data)
        } else if characteristic === atNotify {
            handleAT(data)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        if let error {
            log.add("Schreibfehler \(characteristic.uuid.uuidString): \(error.localizedDescription)")
        }
    }
}
