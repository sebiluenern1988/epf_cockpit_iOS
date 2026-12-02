import Foundation

// Protokoll des ePowerFun EPF Pulse Plus (Hobbywing-Controller `L10_C1EPULSE`),
// wie in docs/PROTOCOL.md des Projekts DoM1niC/epf_cockpit_android beschrieben.
// Eigene Neuimplementierung in Swift, kein übersetzter Quellcode.
//
// Verifiziert ist das Protokoll laut Doku nur auf dem Pulse Plus. Ob ein EPF-2 Pro
// identisch funkt, ist eine Annahme.

/// Kurz-UUIDs der Characteristics (Dienste `F1F0` und `F2F0`).
/// NICHT anfassen: TI-OAD-Dienst `F000FFC1/FFC2` (Firmware-Update-Kanal).
enum PulseUUID {
    /// Telemetrie/Steuerung: an den Scooter schreiben
    static let dataWrite = "F1F1"
    /// Telemetrie/Steuerung: Notifications vom Scooter
    static let dataNotify = "F1F2"
    /// AT-Kommandos (ASCII): an den Scooter schreiben
    static let atWrite = "F2F1"
    /// AT-Kommandos (ASCII): Antworten
    static let atNotify = "F2F2"
}

/// OP-Codes im Steuer-Frame `AF 00 0A <OP> 00 06 0F 14 <CRC>`.
enum DriveOp {
    static let readPoll: UInt8 = 0x02
    static let parkingOn: UInt8 = 0x22
    /// Parken aus. Dasselbe Frame wird auch als "Kick Start" verwendet.
    static let kickStart: UInt8 = 0x82
    static let standStop: UInt8 = 0xA2
}

enum ScooterCommand {
    /// Keep-alive, ca. alle 600 ms. Ohne Heartbeat endet die Telemetrie und der Scooter
    /// trennt nach etwa 30 s.
    static let heartbeat: [UInt8] = [0xA5, 0x02, 0xFD, 0x5A]

    /// Init-Frame, nach erfolgreicher PIN-Prüfung fünfmal senden.
    static let initFrame: [UInt8] = [0xA5, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x5A]
    static let initFrameCount = 5

    static let heartbeatInterval: TimeInterval = 0.6

    static func controlFrame(op: UInt8) -> [UInt8] {
        ModbusCRC.appending(to: [0xAF, 0x00, 0x0A, op, 0x00, 0x06, 0x16, 0x16])
    }

    /// Die Doku nennt `AT+PWD[123456]`. Die eckigen Klammern gehören wörtlich zum
    /// Befehl, wie auch bei den Antworten (`OK+DEVICE[...]`).
    static func pinCommand(_ pin: String) -> String { "AT+PWD[\(pin)]" }
    static let queryDevice = "AT+DEVICE?"
    static let queryVoice = "AT+TLVOICEOFF?"

    /// ANNAHME: Der gesetzte Wert entspricht dem abgefragten (laut Doku bedeutet 1 = Ton an).
    static func voiceCommand(on: Bool) -> String { "AT+TLVOICEOFF[\(on ? 1 : 0)]" }

    /// Standardmäßig vom Hersteller vergebene PIN (laut Doku).
    static let defaultPIN = "888888"
}

struct PulseTelemetry: Equatable {
    var gear: Int
    var batteryPercent: Int
    var speedKmh: Double
    var voltage: Double
    /// negativ = Rekuperation
    var currentA: Double
    var controllerTempC: Int
    var motorTempC: Int
    var tripKm: Double
    var totalKm: Double
    /// Bytes 21-22 als u16
    var statusBits: UInt16

    var powerWatts: Double { voltage * currentA }
    /// Bit 5 des Bytes 22
    var isParked: Bool { statusBits & 0x0020 != 0 }
}

enum PulseParser {
    static let telemetryLength = 25

    private static func be16(_ hi: UInt8, _ lo: UInt8) -> UInt16 {
        (UInt16(hi) << 8) | UInt16(lo)
    }

    /// Wertet einen 25-Byte-Telemetrie-Frame (`AF 00 19 01 ...`) aus.
    /// Frames mit Byte 3 = 0x00 sind Befehls-Echos und werden ignoriert.
    static func telemetry(from f: [UInt8]) -> PulseTelemetry? {
        guard f.count == telemetryLength,
              f[0] == 0xAF,
              Int(f[2]) == telemetryLength,
              f[3] == 0x01,
              ModbusCRC.isValidEitherOrder(frame: f) else { return nil }

        // Zwei Geschwindigkeitsfelder; die Hersteller-App zeigt laut Doku das größere.
        let speedA = be16(f[6], f[7])
        let speedB = be16(f[8], f[9])
        let speed = Double(max(speedA, speedB)) / 1000.0

        let voltage = Double(be16(f[10], f[11])) / 10.0
        // Skalierung /64 (ePF-1 mit /100 zeigt ca. 36 % zu wenig)
        let current = Double(Int16(bitPattern: be16(f[12], f[13]))) / 64.0
        let trip = Double(be16(f[16], f[17])) / 10.0
        let totalRaw = (UInt32(f[18]) << 16) | (UInt32(f[19]) << 8) | UInt32(f[20])

        return PulseTelemetry(
            gear: Int(f[4]),
            batteryPercent: min(Int(f[5]), 100),
            speedKmh: speed,
            voltage: voltage,
            currentA: current,
            controllerTempC: Int(Int8(bitPattern: f[14])),
            motorTempC: Int(Int8(bitPattern: f[15])),
            tripKm: trip,
            totalKm: Double(totalRaw) / 10.0,
            statusBits: be16(f[21], f[22])
        )
    }
}

/// Antworten auf AT-Kommandos (ASCII auf `F2F2`).
enum ATReply: Equatable {
    case pinAccepted
    case pinRejected
    case device(String)
    case voice(on: Bool)

    static func parse(_ text: String) -> [ATReply] {
        var replies: [ATReply] = []
        if text.contains("OK+PWD:Y") { replies.append(.pinAccepted) }
        if text.contains("OK+PWD:N") { replies.append(.pinRejected) }

        if let start = text.range(of: "OK+DEVICE[") {
            let rest = text[start.upperBound...]
            if let end = rest.firstIndex(of: "]") {
                replies.append(.device(String(rest[..<end])))
            }
        }

        if let marker = text.range(of: "TLVOICEOFF") {
            let digit = text[marker.upperBound...].first { $0 == "0" || $0 == "1" }
            if let digit { replies.append(.voice(on: digit == "1")) }
        }
        return replies
    }
}

/// Setzt Frames aus Notifications zusammen und synchronisiert auf das Startbyte `0xAF`.
struct FrameAssembler {
    private var buffer: [UInt8] = []
    private let maxFrameLength = 64
    private let maxBufferLength = 256

    mutating func reset() {
        buffer.removeAll()
    }

    mutating func feed(_ bytes: [UInt8]) -> [[UInt8]] {
        buffer.append(contentsOf: bytes)
        if buffer.count > maxBufferLength {
            buffer.removeFirst(buffer.count - maxBufferLength)
        }

        var frames: [[UInt8]] = []
        while true {
            guard let start = buffer.firstIndex(of: 0xAF) else {
                buffer.removeAll()
                break
            }
            if start > 0 { buffer.removeFirst(start) }

            guard buffer.count >= 3 else { break }
            let length = Int(buffer[2])
            if length < 5 || length > maxFrameLength {
                buffer.removeFirst()
                continue
            }
            guard buffer.count >= length else { break }

            let candidate = Array(buffer[0..<length])
            if ModbusCRC.isValidEitherOrder(frame: candidate) {
                frames.append(candidate)
                buffer.removeFirst(length)
            } else {
                buffer.removeFirst()
            }
        }
        return frames
    }
}

extension Sequence where Element == UInt8 {
    var hexString: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}
