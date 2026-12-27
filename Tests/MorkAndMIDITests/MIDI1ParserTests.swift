// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import XCTest

class MIDI1ParserTests: MIDITestCase {

  var parser: MIDI1Parser!
  var packetBuilder: MIDIPacket.Builder!
  let sourceUniqueId: MIDIUniqueID = 10101

  override func setUpMIDITest() {
    super.setUpMIDITest()
    parser = .init(midi: midi)
    packetBuilder = .init(maximumNumberMIDIBytes: 1024)
    packetBuilder.timeStamp = 0
  }

  override func tearDownMIDITest() {
    midi.receiver = nil
    receiver = nil
    super.tearDownMIDITest()
  }

  /// Send the given bytes as a single MIDIPacket. Each call creates a new packet. A MIDIPacket holds at most
  /// `UInt16.max` bytes -- use `sendSysEx` to send larger SysEx payloads over multiple packets.
  func sendMessage(bytes: [UInt8], channel: Int = -1) {
    guard bytes.count <= Int(UInt16.max) else {
      XCTFail("MIDIPacket cannot hold \(bytes.count) bytes -- use sendSysEx")
      return
    }
    midi.channelFilter = channel
    packetBuilder = .init(maximumNumberMIDIBytes: max(1024, bytes.count))
    packetBuilder.timeStamp = 0
    var index = 0;
    while index < bytes.count {
      switch (bytes.count - index) {
      case 1:
        packetBuilder.append(bytes[index])
        index += 1
      case 2:
        packetBuilder.append(bytes[index], bytes[index + 1])
        index += 2
      case 3:
        packetBuilder.append(bytes[index], bytes[index + 1], bytes[index + 2])
        index += 3
      default:
        packetBuilder.append(bytes[index], bytes[index + 1], bytes[index + 2], bytes[index + 3])
        index += 4
      }
    }
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: sourceUniqueId, bytes: pointer.bytes())
    }
  }

  func testParserCanParse() {
    sendMessage(bytes: [0x91, 64, 32])
    XCTAssertEqual(receiver.received, ["noteOn 64 32"])
  }

  func testParserReportsGroupZero() {
    sendMessage(bytes: [0x91, 64, 32, 0xF8, 0xC2, 5])
    XCTAssertEqual(receiver.received, ["noteOn 64 32", "timingClock", "programChange 5"])
    XCTAssertEqual(receiver.receivedGroups, [0, 0, 0])
  }

  func testParserFilteringOutOnChannelMismatch() {
    sendMessage(bytes: [0x91, 64, 32, 0x92, 63, 31], channel: 2)
    XCTAssertEqual(receiver.received, ["noteOn 63 31"])
  }

  func testParserReceivingOnChannelMatch() {
    sendMessage(bytes: [0x91, 64, 32], channel: 1)
    XCTAssertEqual(receiver.received, ["noteOn 64 32"])
  }

  func testParserSkipsUndefinedStatusBytes() {
    sendMessage(bytes: [0xF4, 0x91, 64, 32, 0xF5, 0xF9, 0xFD, 0x81, 64, 0])
    XCTAssertEqual(receiver.received, ["noteOn 64 32", "noteOff 64 0"])
  }

  func testParserSkipsStrayDataBytesAndEOX() {
    sendMessage(bytes: [0x01, 0x02, 0x91, 64, 32, 0xF7, 0x81, 64, 0])
    XCTAssertEqual(receiver.received, ["noteOn 64 32", "noteOff 64 0"])
  }

  func testParserSkippingIncompleteMessage() {
    sendMessage(bytes: [0x91, 64])
    XCTAssertTrue(receiver.received.isEmpty)
  }

  func testParserMultipleMessages() {
    sendMessage(bytes: [0x91, 64, 32, 0x81, 64, 0])
    XCTAssertEqual(receiver.received, ["noteOn 64 32", "noteOff 64 0"])
  }

  func testParserIgnoresEmptyPackets() {
    sendMessage(bytes: [], channel: -1)
    XCTAssertTrue(receiver.received.isEmpty)
  }

  func testParserIgnoresSysEx() {
    var zeros = Array<UInt8>.init(repeating: 0, count: 64)
    zeros[0] = 0xF0
    sendMessage(bytes: zeros, channel: -1)
    XCTAssertTrue(receiver.received.isEmpty)
    // No EOX, so the SysEx message continues in the next packet
    XCTAssertTrue(parser.isInSysEx)
  }

  func testParserDeliversMessagesAfterSysEx() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0x03, 0xF7, 0x91, 64, 32])
    XCTAssertEqual(receiver.received, ["systemExclusive 3", "noteOn 64 32"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x01, 0x02, 0x03]])
    XCTAssertFalse(parser.isInSysEx)
  }

  func testParserHandlesPacketsLargerThan64Bytes() {
    var bytes: [UInt8] = [0xF0] + Array(repeating: 0x55, count: 297) + [0xF7]
    bytes += [0x91, 64, 32]
    sendMessage(bytes: bytes)
    XCTAssertEqual(receiver.received, ["systemExclusive 297", "noteOn 64 32"])
  }

  func testParserDeliversRealTimeMessagesInsideSysEx() {
    sendMessage(bytes: [0xF0, 0x01, 0xF8, 0x02, 0xFA, 0x03, 0xF7, 0x91, 64, 32])
    XCTAssertEqual(receiver.received, ["timingClock", "startCurrentSequence", "systemExclusive 3", "noteOn 64 32"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x01, 0x02, 0x03]])
    XCTAssertFalse(parser.isInSysEx)
  }

  func testUndefinedRealTimeBytesDoNotTerminateSysEx() {
    sendMessage(bytes: [0xF0, 0x01, 0xF9, 0x02, 0xFD, 0x03])
    XCTAssertTrue(parser.isInSysEx)
    sendMessage(bytes: [0x04, 0xF7])
    XCTAssertFalse(parser.isInSysEx)
    XCTAssertEqual(receiver.received, ["systemExclusive 4"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x01, 0x02, 0x03, 0x04]])
  }

  func testParserHandlesSysExSpanningPackets() {
    sendMessage(bytes: [0xF0, 0x01, 0x02])
    XCTAssertTrue(parser.isInSysEx)
    sendMessage(bytes: [0x03, 0x04, 0x05])
    XCTAssertTrue(parser.isInSysEx)
    sendMessage(bytes: [0x06, 0xF7, 0x91, 64, 32])
    XCTAssertFalse(parser.isInSysEx)
    sendMessage(bytes: [0xC1, 7])
    XCTAssertEqual(receiver.received, ["systemExclusive 6", "noteOn 64 32", "programChange 7"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x01, 0x02, 0x03, 0x04, 0x05, 0x06]])
  }

  func testParserDeliversRealTimeMessagesInSysExContinuationPacket() {
    sendMessage(bytes: [0xF0, 0x01])
    sendMessage(bytes: [0x02, 0xF8, 0x03])
    XCTAssertTrue(parser.isInSysEx)
    sendMessage(bytes: [0xF7])
    XCTAssertFalse(parser.isInSysEx)
    XCTAssertEqual(receiver.received, ["timingClock", "systemExclusive 3"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x01, 0x02, 0x03]])
  }

  func testStatusByteImplicitlyTerminatesSysEx() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0x91, 64, 32, 0x03])
    // The note on ends the SysEx message without an EOX, so the payload is dropped. The trailing 0x03 is a stray data
    // byte and is skipped.
    XCTAssertFalse(parser.isInSysEx)
    sendMessage(bytes: [0x81, 64, 0])
    XCTAssertEqual(receiver.received, ["noteOn 64 32", "noteOff 64 0"])
  }

  func testNewSysExWhileInSysEx() {
    sendMessage(bytes: [0xF0, 0x01, 0xF0, 0x02])
    XCTAssertTrue(parser.isInSysEx)
    sendMessage(bytes: [0xF7, 0x91, 64, 32])
    XCTAssertFalse(parser.isInSysEx)
    // The first SysEx message is terminated by the second 0xF0 without an EOX, so it is dropped.
    XCTAssertEqual(receiver.received, ["systemExclusive 1", "noteOn 64 32"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x02]])
  }

  func testSysExStateIsTrackedWithoutReceiver() {
    midi.receiver = nil
    sendMessage(bytes: [0xF0, 0x01])
    XCTAssertTrue(parser.isInSysEx)
    midi.receiver = receiver
    sendMessage(bytes: [0x02, 0x03, 0xF7, 0x91, 64, 32])
    XCTAssertEqual(receiver.received, ["systemExclusive 3", "noteOn 64 32"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x01, 0x02, 0x03]])
  }

  func testSysExPayloadIsDelivered() {
    sendMessage(bytes: [0xF0, 0x43, 0x10, 0x4C, 0x00, 0x00, 0x7E, 0x00, 0xF7])
    XCTAssertEqual(receiver.received, ["systemExclusive 7"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x43, 0x10, 0x4C, 0x00, 0x00, 0x7E, 0x00]])
    XCTAssertEqual(receiver.receivedGroups, [0])
  }

  func testEmptySysExPayloadIsDelivered() {
    sendMessage(bytes: [0xF0, 0xF7])
    XCTAssertEqual(receiver.sysExPayloads, [[]])
  }

  func testConsecutiveSysExMessagesInOnePacket() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0xF7, 0xF0, 0x03, 0xF7, 0xF0, 0x04, 0x05, 0x06, 0xF7])
    XCTAssertEqual(receiver.sysExPayloads, [[0x01, 0x02], [0x03], [0x04, 0x05, 0x06]])
  }

  func testSysExIgnoresChannelFilter() {
    sendMessage(bytes: [0xF0, 0x01, 0xF7, 0x91, 64, 32], channel: 5)
    XCTAssertEqual(receiver.received, ["systemExclusive 1"])
  }

  func testSysExWithoutReceiverIsDropped() {
    midi.receiver = nil
    sendMessage(bytes: [0xF0, 0x01, 0xF7])
    XCTAssertFalse(parser.isInSysEx)
    XCTAssertTrue(receiver.received.isEmpty)
  }

  /**
   Send a SysEx message over as many packets as necessary, since a single MIDIPacket cannot hold more than
   `UInt16.max` bytes. The first packet holds 0xF0 and the start of the payload, and the last packet holds 0xF7
   followed by `trailer`.

   - parameter payload: the SysEx payload to send
   - parameter trailer: additional bytes to send in the same packet as the terminating 0xF7
   - parameter packetSize: the maximum number of payload bytes per packet
   */
  func sendSysEx(payload: [UInt8], trailer: [UInt8] = [], packetSize: Int = 4096) {
    var start = [UInt8(0xF0)]
    for offset in stride(from: 0, to: payload.count, by: packetSize) {
      sendMessage(bytes: start + payload[offset..<min(offset + packetSize, payload.count)])
      start = []
    }
    sendMessage(bytes: start + [0xF7] + trailer)
  }

  func testSysExPayloadOfMaximumSizeIsDelivered() {
    let payload = (0..<midi.maxSysExSize).map { UInt8($0 & 0x7F) }
    sendSysEx(payload: payload)
    XCTAssertEqual(receiver.sysExPayloads, [payload])
  }

  func testOversizedSysExPayloadIsDropped() {
    let payload = [UInt8](repeating: 0x11, count: midi.maxSysExSize + 1)
    sendSysEx(payload: payload, trailer: [0x91, 64, 32])
    XCTAssertEqual(receiver.received, ["noteOn 64 32"])
    XCTAssertFalse(parser.isInSysEx)
  }

  func testOversizedSysExPayloadSpanningPacketsIsDropped() {
    let chunk = [UInt8](repeating: 0x22, count: midi.maxSysExSize / 2)
    sendMessage(bytes: [0xF0] + chunk)
    for _ in 0..<4 {
      sendMessage(bytes: chunk)
    }
    XCTAssertTrue(parser.isInSysEx)
    sendMessage(bytes: [0xF7, 0xF8])
    XCTAssertEqual(receiver.received, ["timingClock"])
  }

  func testSysExAfterOversizedSysExIsDelivered() {
    let payload = [UInt8](repeating: 0x11, count: midi.maxSysExSize + 10)
    sendSysEx(payload: payload)
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0xF7])
    XCTAssertEqual(receiver.sysExPayloads, [[0x01, 0x02]])
  }

  func testMaxSysExSizeIsConfigurable() {
    XCTAssertEqual(MIDI(clientName: "", uniqueId: 1).maxSysExSize, MIDI.defaultMaxSysExSize)
    XCTAssertEqual(MIDI(clientName: "", uniqueId: 1, maxSysExSize: -1).maxSysExSize, 0)

    midi = MIDI(clientName: "", uniqueId: uniqueId, midiProto: .legacy, maxSysExSize: 4)
    midi.receiver = receiver
    parser = .init(midi: midi)
    sendMessage(bytes: [0xF0, 1, 2, 3, 4, 0xF7, 0xF0, 1, 2, 3, 4, 5, 0xF7])
    XCTAssertEqual(receiver.sysExPayloads, [[1, 2, 3, 4]])
  }

  func testSysExAfterUnterminatedSysExIsDelivered() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0x03, 0x91, 64, 32, 0xF0, 0x04, 0xF7])
    XCTAssertEqual(receiver.received, ["noteOn 64 32", "systemExclusive 1"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x04]])
  }

  func testParserIgnoresNilReceiver() {
    midi.receiver = nil
    sendMessage(bytes: [0x91, 64, 32, 0x81, 64, 0])
  }

  final class DummyReceiver: MorkAndMIDI.ReceiverWithDefaults {}

  func testDefaultReceiverStubs() {
    let receiver = DummyReceiver()
    midi.receiver = receiver
    sendMessage(bytes: [0x81, 64, 32,
                        0x91, 63, 0,
                        0xA1, 65, 123,
                        0xB1, 123, 45,
                        0xC1, 12,
                        0xD1, 23,
                        0xE1, 12, 34,
                        0xF1, 98,
                        0xF2, 76, 54,
                        0xF3, 32,
                        0xF6,
                        0xF8,
                        0xFA,
                        0xFB,
                        0xFC,
                        0xFE,
                        0xFF
                       ])
  }

  func testAllMessages() {
    sendMessage(bytes: [0x81, 64, 32,
                        0x91, 63, 0,
                        0xA1, 65, 123,
                        0xB1, 123, 45,
                        0xC1, 12,
                        0xD1, 23,
                        0xE1, 12, 34,
                        0xF1, 98,
                        0xF2, 76, 54,
                        0xF3, 32,
                        0xF6,
                        0xF8,
                        0xFA,
                        0xFB,
                        0xFC,
                        0xFE,
                        0xFF
                       ])
    XCTAssertEqual(receiver.received,
                   ["noteOff 64 32",
                    "noteOn 63 0",
                    "polyphonicKeyPressure 65 123",
                    "controlChange 123 45",
                    "programChange 12",
                    "channelPressure 23",
                    "pitchBendChange 4364",
                    "timeCodeQuarterFrame 98",
                    "songPositionPointer 6988",
                    "songSelect 32",
                    "tuneRequest",
                    "timingClock",
                    "startCurrentSequence",
                    "continueCurrentSequence",
                    "stopCurrentSequence",
                    "activeSensing",
                    "systemReset"])
  }
}
