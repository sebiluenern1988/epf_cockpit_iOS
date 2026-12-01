import Foundation

/// MODBUS-CRC16 (Polynom 0xA001, Startwert 0xFFFF).
///
/// Gesendet wird das Low-Byte zuerst. Die dokumentierten Frames des Pulse Plus
/// (z. B. `AF 00 0A 22 00 06 0F 14` -> `17 60`) wurden gegen diese Implementierung geprüft.
enum ModbusCRC {
    static func compute(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for byte in bytes {
            crc ^= UInt16(byte)
            for _ in 0..<8 {
                if crc & 0x0001 != 0 {
                    crc = (crc >> 1) ^ 0xA001
                } else {
                    crc >>= 1
                }
            }
        }
        return crc
    }

    /// Hängt die CRC (Low-Byte zuerst) an.
    static func appending(to payload: [UInt8]) -> [UInt8] {
        let crc = compute(payload)
        return payload + [UInt8(crc & 0xFF), UInt8(crc >> 8)]
    }

    /// Strikte Prüfung: Low-Byte zuerst.
    static func isValid(frame: [UInt8]) -> Bool {
        guard frame.count >= 3 else { return false }
        let crc = compute(Array(frame.dropLast(2)))
        return frame[frame.count - 2] == UInt8(crc & 0xFF)
            && frame[frame.count - 1] == UInt8(crc >> 8)
    }

    /// Tolerante Prüfung: akzeptiert beide Byte-Reihenfolgen. Die Protokolldoku
    /// nennt für Telemetrie-Frames widersprüchliche Angaben (Big- bzw. Little-Endian).
    static func isValidEitherOrder(frame: [UInt8]) -> Bool {
        guard frame.count >= 3 else { return false }
        let crc = compute(Array(frame.dropLast(2)))
        let lo = UInt8(crc & 0xFF)
        let hi = UInt8(crc >> 8)
        let a = frame[frame.count - 2]
        let b = frame[frame.count - 1]
        return (a == lo && b == hi) || (a == hi && b == lo)
    }
}
