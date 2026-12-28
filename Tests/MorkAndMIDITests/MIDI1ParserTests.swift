// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

/// Parser tests feed bytes straight to the parser, so the `MIDI` instance is never started and CoreMIDI is not used.
/// That lets these tests run in parallel, outside of `CoreMIDITests`.
struct MIDI1ParserTests {

  let uniqueId: MIDIUniqueID = 987_654
  let receiver = TestReceiver()
  var midi: MIDI
  var parser: MIDI1Parser
  let sourceUniqueId: MIDIUniqueID = 10101

  init() {
    midi = MIDI(clientName: "MIDI1ParserTests", uniqueId: uniqueId, midiProto: .v2_0)
    midi.receiver = receiver
    parser = .init(midi: midi)
  }

  /// Send the given bytes as a single MIDIPacket. Each call creates a new packet. A MIDIPacket holds at most
  /// `UInt16.max` bytes -- use `sendSysEx` to send larger SysEx payloads over multiple packets.
  func sendMessage(bytes: [UInt8], channel: Int = -1) {
    guard bytes.count <= Int(UInt16.max) else {
      Issue.record("MIDIPacket cannot hold \(bytes.count) bytes -- use sendSysEx")
      return
    }
    midi.channelFilter = channel
    let packetBuilder = MIDIPacket.Builder(maximumNumberMIDIBytes: max(1024, bytes.count))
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

  @Test func `Parser can parse`() {
    sendMessage(bytes: [0x91, 64, 32])
    #expect(receiver.received == ["noteOn 64 32"])
  }

  @Test func `Parser reports group zero`() {
    sendMessage(bytes: [0x91, 64, 32, 0xF8, 0xC2, 5])
    #expect(receiver.received == ["noteOn 64 32", "timingClock", "programChange 5"])
    #expect(receiver.receivedGroups == [0, 0, 0])
  }

  @Test func `Parser filtering out on channel mismatch`() {
    sendMessage(bytes: [0x91, 64, 32, 0x92, 63, 31], channel: 2)
    #expect(receiver.received == ["noteOn 63 31"])
  }

  @Test func `Parser receiving on channel match`() {
    sendMessage(bytes: [0x91, 64, 32], channel: 1)
    #expect(receiver.received == ["noteOn 64 32"])
  }

  @Test func `Parser skips undefined status bytes`() {
    sendMessage(bytes: [0xF4, 0x91, 64, 32, 0xF5, 0xF9, 0xFD, 0x81, 64, 0])
    #expect(receiver.received == ["noteOn 64 32", "noteOff 64 0"])
  }

  @Test func `Parser skips stray data bytes and EOX`() {
    sendMessage(bytes: [0x01, 0x02, 0x91, 64, 32, 0xF7, 0x81, 64, 0])
    #expect(receiver.received == ["noteOn 64 32", "noteOff 64 0"])
  }

  @Test func `Parser skipping incomplete message`() {
    sendMessage(bytes: [0x91, 64])
    #expect(receiver.received.isEmpty)
  }

  @Test func `Parser multiple messages`() {
    sendMessage(bytes: [0x91, 64, 32, 0x81, 64, 0])
    #expect(receiver.received == ["noteOn 64 32", "noteOff 64 0"])
  }

  @Test func `Parser ignores empty packets`() {
    sendMessage(bytes: [], channel: -1)
    #expect(receiver.received.isEmpty)
  }

  @Test func `Parser ignores SysEx`() {
    var zeros = Array<UInt8>.init(repeating: 0, count: 64)
    zeros[0] = 0xF0
    sendMessage(bytes: zeros, channel: -1)
    #expect(receiver.received.isEmpty)
    // No EOX, so the SysEx message continues in the next packet
    #expect(parser.isInSysEx)
  }

  @Test func `Parser delivers messages after SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0x03, 0xF7, 0x91, 64, 32])
    #expect(receiver.received == ["systemExclusive 3", "noteOn 64 32"])
    #expect(receiver.sysExPayloads == [[0x01, 0x02, 0x03]])
    #expect(!parser.isInSysEx)
  }

  @Test func `Parser handles packets larger than 64 bytes`() {
    var bytes: [UInt8] = [0xF0] + Array(repeating: 0x55, count: 297) + [0xF7]
    bytes += [0x91, 64, 32]
    sendMessage(bytes: bytes)
    #expect(receiver.received == ["systemExclusive 297", "noteOn 64 32"])
  }

  @Test func `Parser delivers real-time messages inside SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0xF8, 0x02, 0xFA, 0x03, 0xF7, 0x91, 64, 32])
    #expect(receiver.received == ["timingClock", "startCurrentSequence", "systemExclusive 3", "noteOn 64 32"])
    #expect(receiver.sysExPayloads == [[0x01, 0x02, 0x03]])
    #expect(!parser.isInSysEx)
  }

  @Test func `Undefined real-time bytes do not terminate SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0xF9, 0x02, 0xFD, 0x03])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0x04, 0xF7])
    #expect(!parser.isInSysEx)
    #expect(receiver.received == ["systemExclusive 4"])
    #expect(receiver.sysExPayloads == [[0x01, 0x02, 0x03, 0x04]])
  }

  @Test func `Parser handles SysEx spanning packets`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0x03, 0x04, 0x05])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0x06, 0xF7, 0x91, 64, 32])
    #expect(!parser.isInSysEx)
    sendMessage(bytes: [0xC1, 7])
    #expect(receiver.received == ["systemExclusive 6", "noteOn 64 32", "programChange 7"])
    #expect(receiver.sysExPayloads == [[0x01, 0x02, 0x03, 0x04, 0x05, 0x06]])
  }

  @Test func `Parser delivers real-time messages in SysEx continuation packet`() {
    sendMessage(bytes: [0xF0, 0x01])
    sendMessage(bytes: [0x02, 0xF8, 0x03])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0xF7])
    #expect(!parser.isInSysEx)
    #expect(receiver.received == ["timingClock", "systemExclusive 3"])
    #expect(receiver.sysExPayloads == [[0x01, 0x02, 0x03]])
  }

  @Test func `Status byte implicitly terminates SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0x91, 64, 32, 0x03])
    // The note on ends the SysEx message without an EOX, so the payload is dropped. The trailing 0x03 is a stray data
    // byte and is skipped.
    #expect(!parser.isInSysEx)
    sendMessage(bytes: [0x81, 64, 0])
    #expect(receiver.received == ["noteOn 64 32", "noteOff 64 0"])
  }

  @Test func `New SysEx while in SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0xF0, 0x02])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0xF7, 0x91, 64, 32])
    #expect(!parser.isInSysEx)
    // The first SysEx message is terminated by the second 0xF0 without an EOX, so it is dropped.
    #expect(receiver.received == ["systemExclusive 1", "noteOn 64 32"])
    #expect(receiver.sysExPayloads == [[0x02]])
  }

  @Test func `SysEx state is tracked without receiver`() {
    midi.receiver = nil
    sendMessage(bytes: [0xF0, 0x01])
    #expect(parser.isInSysEx)
    midi.receiver = receiver
    sendMessage(bytes: [0x02, 0x03, 0xF7, 0x91, 64, 32])
    #expect(receiver.received == ["systemExclusive 3", "noteOn 64 32"])
    #expect(receiver.sysExPayloads == [[0x01, 0x02, 0x03]])
  }

  @Test func `SysEx payload is delivered`() {
    sendMessage(bytes: [0xF0, 0x43, 0x10, 0x4C, 0x00, 0x00, 0x7E, 0x00, 0xF7])
    #expect(receiver.received == ["systemExclusive 7"])
    #expect(receiver.sysExPayloads == [[0x43, 0x10, 0x4C, 0x00, 0x00, 0x7E, 0x00]])
    #expect(receiver.receivedGroups == [0])
  }

  @Test func `Empty SysEx payload is delivered`() {
    sendMessage(bytes: [0xF0, 0xF7])
    #expect(receiver.sysExPayloads == [[]])
  }

  @Test func `Consecutive SysEx messages in one packet`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0xF7, 0xF0, 0x03, 0xF7, 0xF0, 0x04, 0x05, 0x06, 0xF7])
    #expect(receiver.sysExPayloads == [[0x01, 0x02], [0x03], [0x04, 0x05, 0x06]])
  }

  @Test func `SysEx ignores channel filter`() {
    sendMessage(bytes: [0xF0, 0x01, 0xF7, 0x91, 64, 32], channel: 5)
    #expect(receiver.received == ["systemExclusive 1"])
  }

  @Test func `SysEx without receiver is dropped`() {
    midi.receiver = nil
    sendMessage(bytes: [0xF0, 0x01, 0xF7])
    #expect(!parser.isInSysEx)
    #expect(receiver.received.isEmpty)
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

  @Test func `SysEx payload of maximum size is delivered`() {
    let payload = (0..<midi.maxSysExSize).map { UInt8($0 & 0x7F) }
    sendSysEx(payload: payload)
    #expect(receiver.sysExPayloads == [payload])
  }

  @Test func `Oversized SysEx payload is dropped`() {
    let payload = [UInt8](repeating: 0x11, count: midi.maxSysExSize + 1)
    sendSysEx(payload: payload, trailer: [0x91, 64, 32])
    #expect(receiver.received == ["noteOn 64 32"])
    #expect(!parser.isInSysEx)
  }

  @Test func `Oversized SysEx payload spanning packets is dropped`() {
    let chunk = [UInt8](repeating: 0x22, count: midi.maxSysExSize / 2)
    sendMessage(bytes: [0xF0] + chunk)
    for _ in 0..<4 {
      sendMessage(bytes: chunk)
    }
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0xF7, 0xF8])
    #expect(receiver.received == ["timingClock"])
  }

  @Test func `SysEx after oversized SysEx is delivered`() {
    let payload = [UInt8](repeating: 0x11, count: midi.maxSysExSize + 10)
    sendSysEx(payload: payload)
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0xF7])
    #expect(receiver.sysExPayloads == [[0x01, 0x02]])
  }

  @Test mutating func `Max SysEx size is configurable`() {
    #expect(MIDI(clientName: "", uniqueId: 1).maxSysExSize == MIDI.defaultMaxSysExSize)
    #expect(MIDI(clientName: "", uniqueId: 1, maxSysExSize: -1).maxSysExSize == 0)

    midi = MIDI(clientName: "", uniqueId: uniqueId, midiProto: .legacy, maxSysExSize: 4)
    midi.receiver = receiver
    parser = .init(midi: midi)
    sendMessage(bytes: [0xF0, 1, 2, 3, 4, 0xF7, 0xF0, 1, 2, 3, 4, 5, 0xF7])
    #expect(receiver.sysExPayloads == [[1, 2, 3, 4]])
  }

  @Test func `SysEx after unterminated SysEx is delivered`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0x03, 0x91, 64, 32, 0xF0, 0x04, 0xF7])
    #expect(receiver.received == ["noteOn 64 32", "systemExclusive 1"])
    #expect(receiver.sysExPayloads == [[0x04]])
  }

  @Test func `Parser ignores nil receiver`() {
    midi.receiver = nil
    sendMessage(bytes: [0x91, 64, 32, 0x81, 64, 0])
  }

  final class DummyReceiver: MorkAndMIDI.ReceiverWithDefaults {}

  @Test func `Default receiver stubs`() {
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

  @Test func `All messages`() {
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
    #expect(receiver.received == ["noteOff 64 32",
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
