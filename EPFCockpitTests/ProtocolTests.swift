import XCTest
@testable import EPFCockpit

/// Testet gegen die in docs/PROTOCOL.md des Android-Projekts dokumentierten Frames.
final class ProtocolTests: XCTestCase {

    func testDocumentedControlFrames() {
        XCTAssertEqual(ScooterCommand.controlFrame(op: DriveOp.readPoll),
                       [0xAF, 0x00, 0x0A, 0x02, 0x00, 0x06, 0x0F, 0x14, 0x96, 0xA7])
        XCTAssertEqual(ScooterCommand.controlFrame(op: DriveOp.parkingOn),
                       [0xAF, 0x00, 0x0A, 0x22, 0x00, 0x06, 0x0F, 0x14, 0x17, 0x60])
        XCTAssertEqual(ScooterCommand.controlFrame(op: DriveOp.kickStart),
                       [0xAF, 0x00, 0x0A, 0x82, 0x00, 0x06, 0x0F, 0x14, 0x97, 0x79])
        XCTAssertEqual(ScooterCommand.controlFrame(op: DriveOp.standStop),
                       [0xAF, 0x00, 0x0A, 0xA2, 0x00, 0x06, 0x0F, 0x14, 0x16, 0xBE])
    }

    func testStaticFrames() {
        XCTAssertEqual(ScooterCommand.heartbeat, [0xA5, 0x02, 0xFD, 0x5A])
        XCTAssertEqual(ScooterCommand.initFrame, [0xA5, 0xFF, 0x00, 0x00, 0x00, 0x00, 0x00, 0x5A])
    }

    func testATCommands() {
        XCTAssertEqual(ScooterCommand.pinCommand("888888"), "AT+PWD[888888]")
        XCTAssertEqual(ScooterCommand.voiceCommand(on: true), "AT+TLVOICEOFF[1]")
        XCTAssertEqual(ScooterCommand.voiceCommand(on: false), "AT+TLVOICEOFF[0]")
    }

    /// Synthetisch gebauter Frame (Werte siehe Assertions), CRC Low-Byte zuerst.
    private let telemetryFrame: [UInt8] = [
        0xAF, 0x00, 0x19, 0x01, 0x02, 0x57, 0x3B, 0x44, 0x3A, 0x98, 0x01, 0xA4, 0x02,
        0x80, 0x1C, 0x23, 0x00, 0x7B, 0x00, 0x01, 0x2C, 0x00, 0x22, 0x49, 0x01
    ]

    func testTelemetryDecoding() throws {
        let t = try XCTUnwrap(PulseParser.telemetry(from: telemetryFrame))
        XCTAssertEqual(t.gear, 2)
        XCTAssertEqual(t.batteryPercent, 87)
        XCTAssertEqual(t.speedKmh, 15.172, accuracy: 0.0001) // größeres der beiden Felder
        XCTAssertEqual(t.voltage, 42.0, accuracy: 0.0001)
        XCTAssertEqual(t.currentA, 10.0, accuracy: 0.0001)   // 640 / 64
        XCTAssertEqual(t.controllerTempC, 28)
        XCTAssertEqual(t.motorTempC, 35)
        XCTAssertEqual(t.tripKm, 12.3, accuracy: 0.0001)
        XCTAssertEqual(t.totalKm, 30.0, accuracy: 0.0001)
        XCTAssertTrue(t.isParked)
    }

    func testBigEndianCRCIsAlsoAccepted() throws {
        var swapped = telemetryFrame
        swapped.swapAt(23, 24)
        XCTAssertNotNil(PulseParser.telemetry(from: swapped))
    }

    func testEchoAndCorruptedFramesAreIgnored() {
        var echo = Array(telemetryFrame.dropLast(2))
        echo[3] = 0x00
        XCTAssertNil(PulseParser.telemetry(from: ModbusCRC.appending(to: echo)))

        var broken = telemetryFrame
        broken[5] = 0x10
        XCTAssertNil(PulseParser.telemetry(from: broken))
    }

    func testATReplies() {
        XCTAssertEqual(ATReply.parse("OK+PWD:Y"), [.pinAccepted])
        XCTAssertEqual(ATReply.parse("OK+PWD:N"), [.pinRejected])
        XCTAssertEqual(ATReply.parse("OK+DEVICE[L10_C1EPULSE]"), [.device("L10_C1EPULSE")])
        XCTAssertEqual(ATReply.parse("OK+TLVOICEOFF:1"), [.voice(on: true)])
        XCTAssertEqual(ATReply.parse("OK+TLVOICEOFF:0"), [.voice(on: false)])
        XCTAssertTrue(ATReply.parse("Rauschen").isEmpty)
    }

    func testAssemblerReassemblesChunks() {
        var assembler = FrameAssembler()
        let stream: [UInt8] = [0x12, 0x34] + telemetryFrame
        XCTAssertTrue(assembler.feed(Array(stream[0..<20])).isEmpty)
        XCTAssertEqual(assembler.feed(Array(stream[20...])), [telemetryFrame])
    }

    func testAssemblerHandlesEchoPlusTelemetry() {
        var assembler = FrameAssembler()
        let echo = ScooterCommand.controlFrame(op: DriveOp.parkingOn)
        let frames = assembler.feed(echo + telemetryFrame)
        XCTAssertEqual(frames, [echo, telemetryFrame])
    }
}
