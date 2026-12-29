// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

/// Parser tests feed bytes straight to the parser, so the `MIDI` instance is never started and CoreMIDI is not used.
/// That lets these tests run in parallel, outside of `CoreMIDITests`.
struct MIDI1ParserTests {

  let uniqueId: MIDIUniqueID = 987_654
  let recorder = EventRecorder()
  var midi: MIDI
  var parser: MIDI1Parser
  let sourceUniqueId: MIDIUniqueID = 10101

  init() {
    midi = MIDI(configuration: .init(clientName: "MIDI1ParserTests", uniqueId: uniqueId, midiProto: .v2_0))
    recorder.attach(to: midi)
    parser = .init(midi: midi)
  }

  /// Send the given bytes as a single MIDIPacket. Each call creates a new packet. A MIDIPacket holds at most
  /// `UInt16.max` bytes -- use `sendSysEx` to send larger SysEx payloads over multiple packets.
  func sendMessage(bytes: [UInt8], channel: UInt4? = nil, timestamp: MIDITimeStamp = 0) {
    guard bytes.count <= Int(UInt16.max) else {
      Issue.record("MIDIPacket cannot hold \(bytes.count) bytes -- use sendSysEx")
      return
    }
    midi.channelFilter = channel
    let packetBuilder = MIDIPacket.Builder(maximumNumberMIDIBytes: max(1024, bytes.count))
    packetBuilder.timeStamp = Int(timestamp)
    var index = 0
    while index < bytes.count {
      switch bytes.count - index {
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
      parser.parse(source: sourceUniqueId, timestamp: pointer.pointee.timeStamp, bytes: pointer.bytes())
    }
  }

  @Test func `Parser can parse`() {
    sendMessage(bytes: [0x91, 64, 32])
    #expect(recorder.messages == [.noteOn1(1, 64, 32)])
  }

  @Test func `Source and timestamp are reported`() {
    sendMessage(bytes: [0x91, 64, 32], timestamp: 123_456)
    #expect(recorder.events == [
      MIDIEvent(source: .init(uniqueID: sourceUniqueId), timestamp: 123_456, group: 0, message: .noteOn1(1, 64, 32))
    ])
  }

  @Test func `Parser reports group zero`() {
    sendMessage(bytes: [0x91, 64, 32, 0xF8, 0xC2, 5])
    #expect(recorder.messages == [.noteOn1(1, 64, 32), .timingClock, .programChange1(2, 5)])
    #expect(recorder.groups == [0, 0, 0])
  }

  @Test func `Note on with zero velocity is note off`() {
    sendMessage(bytes: [0x93, 64, 0, 0x93, 64, 1])
    #expect(recorder.messages == [.noteOff1(3, 64, 0), .noteOn1(3, 64, 1)])
  }

  @Test func `Parser filtering out on channel mismatch`() {
    sendMessage(bytes: [0x91, 64, 32, 0x92, 63, 31], channel: 2)
    #expect(recorder.messages == [.noteOn1(2, 63, 31)])
  }

  @Test func `Parser receiving on channel match`() {
    sendMessage(bytes: [0x91, 64, 32], channel: 1)
    #expect(recorder.messages == [.noteOn1(1, 64, 32)])
  }

  @Test func `Parser skips undefined status bytes`() {
    sendMessage(bytes: [0xF4, 0x91, 64, 32, 0xF5, 0xF9, 0xFD, 0x81, 64, 0])
    #expect(recorder.messages == [.noteOn1(1, 64, 32), .noteOff1(1, 64, 0)])
  }

  @Test func `Parser skips stray data bytes and EOX`() {
    sendMessage(bytes: [0x01, 0x02, 0x91, 64, 32, 0xF7, 0x81, 64, 0])
    #expect(recorder.messages == [.noteOn1(1, 64, 32), .noteOff1(1, 64, 0)])
  }

  @Test func `Parser skipping incomplete message`() {
    sendMessage(bytes: [0x91, 64])
    #expect(recorder.messages.isEmpty)
  }

  @Test func `Parser multiple messages`() {
    sendMessage(bytes: [0x91, 64, 32, 0x81, 64, 0])
    #expect(recorder.messages == [.noteOn1(1, 64, 32), .noteOff1(1, 64, 0)])
  }

  @Test func `Parser ignores empty packets`() {
    sendMessage(bytes: [], channel: nil)
    #expect(recorder.messages.isEmpty)
  }

  @Test func `Parser ignores SysEx`() {
    var zeros = [UInt8](repeating: 0, count: 64)
    zeros[0] = 0xF0
    sendMessage(bytes: zeros, channel: nil)
    #expect(recorder.messages.isEmpty)
    // No EOX, so the SysEx message continues in the next packet
    #expect(parser.isInSysEx)
  }

  @Test func `Parser delivers messages after SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0x03, 0xF7, 0x91, 64, 32])
    #expect(recorder.messages == [.systemExclusive(data: [0x01, 0x02, 0x03]), .noteOn1(1, 64, 32)])
    #expect(!parser.isInSysEx)
  }

  @Test func `Parser handles packets larger than 64 bytes`() {
    let payload = [UInt8](repeating: 0x55, count: 297)
    sendMessage(bytes: [0xF0] + payload + [0xF7] + [0x91, 64, 32])
    #expect(recorder.messages == [.systemExclusive(data: payload), .noteOn1(1, 64, 32)])
  }

  @Test func `Parser delivers real-time messages inside SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0xF8, 0x02, 0xFA, 0x03, 0xF7, 0x91, 64, 32])
    #expect(recorder.messages == [.timingClock, .start, .systemExclusive(data: [0x01, 0x02, 0x03]),
                                  .noteOn1(1, 64, 32)])
    #expect(!parser.isInSysEx)
  }

  @Test func `Undefined real-time bytes do not terminate SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0xF9, 0x02, 0xFD, 0x03])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0x04, 0xF7])
    #expect(!parser.isInSysEx)
    #expect(recorder.messages == [.systemExclusive(data: [0x01, 0x02, 0x03, 0x04])])
  }

  @Test func `Parser handles SysEx spanning packets`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0x03, 0x04, 0x05])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0x06, 0xF7, 0x91, 64, 32])
    #expect(!parser.isInSysEx)
    sendMessage(bytes: [0xC1, 7])
    #expect(recorder.messages == [.systemExclusive(data: [0x01, 0x02, 0x03, 0x04, 0x05, 0x06]), .noteOn1(1, 64, 32),
                                  .programChange1(1, 7)])
  }

  @Test func `Parser delivers real-time messages in SysEx continuation packet`() {
    sendMessage(bytes: [0xF0, 0x01])
    sendMessage(bytes: [0x02, 0xF8, 0x03])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0xF7])
    #expect(!parser.isInSysEx)
    #expect(recorder.messages == [.timingClock, .systemExclusive(data: [0x01, 0x02, 0x03])])
  }

  @Test func `Status byte implicitly terminates SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0x91, 64, 32, 0x03])
    // The note on ends the SysEx message without an EOX, so the payload is dropped. The trailing 0x03 is a stray data
    // byte and is skipped.
    #expect(!parser.isInSysEx)
    sendMessage(bytes: [0x81, 64, 0])
    #expect(recorder.messages == [.noteOn1(1, 64, 32), .noteOff1(1, 64, 0)])
  }

  @Test func `New SysEx while in SysEx`() {
    sendMessage(bytes: [0xF0, 0x01, 0xF0, 0x02])
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0xF7, 0x91, 64, 32])
    #expect(!parser.isInSysEx)
    // The first SysEx message is terminated by the second 0xF0 without an EOX, so it is dropped.
    #expect(recorder.messages == [.systemExclusive(data: [0x02]), .noteOn1(1, 64, 32)])
  }

  @Test func `SysEx state is tracked without consumers`() {
    midi.onEvent = nil
    sendMessage(bytes: [0xF0, 0x01])
    #expect(parser.isInSysEx)
    recorder.attach(to: midi)
    sendMessage(bytes: [0x02, 0x03, 0xF7, 0x91, 64, 32])
    #expect(recorder.messages == [.systemExclusive(data: [0x01, 0x02, 0x03]), .noteOn1(1, 64, 32)])
  }

  @Test func `SysEx payload is delivered`() {
    sendMessage(bytes: [0xF0, 0x43, 0x10, 0x4C, 0x00, 0x00, 0x7E, 0x00, 0xF7])
    #expect(recorder.sysExPayloads == [[0x43, 0x10, 0x4C, 0x00, 0x00, 0x7E, 0x00]])
    #expect(recorder.groups == [0])
  }

  @Test func `Empty SysEx payload is delivered`() {
    sendMessage(bytes: [0xF0, 0xF7])
    #expect(recorder.sysExPayloads == [[]])
  }

  @Test func `Consecutive SysEx messages in one packet`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0xF7, 0xF0, 0x03, 0xF7, 0xF0, 0x04, 0x05, 0x06, 0xF7])
    #expect(recorder.sysExPayloads == [[0x01, 0x02], [0x03], [0x04, 0x05, 0x06]])
  }

  @Test func `SysEx ignores channel filter`() {
    sendMessage(bytes: [0xF0, 0x01, 0xF7, 0x91, 64, 32], channel: 5)
    #expect(recorder.messages == [.systemExclusive(data: [0x01])])
  }

  @Test func `SysEx without consumers is dropped`() {
    midi.onEvent = nil
    sendMessage(bytes: [0xF0, 0x01, 0xF7])
    #expect(!parser.isInSysEx)
    #expect(recorder.messages.isEmpty)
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
    let payload = (0..<midi.configuration.maxSysExSize).map { UInt8($0 & 0x7F) }
    sendSysEx(payload: payload)
    #expect(recorder.sysExPayloads == [payload])
  }

  @Test func `Oversized SysEx payload is dropped`() {
    let payload = [UInt8](repeating: 0x11, count: midi.configuration.maxSysExSize + 1)
    sendSysEx(payload: payload, trailer: [0x91, 64, 32])
    #expect(recorder.messages == [.noteOn1(1, 64, 32)])
    #expect(!parser.isInSysEx)
  }

  @Test func `Oversized SysEx payload spanning packets is dropped`() {
    let chunk = [UInt8](repeating: 0x22, count: midi.configuration.maxSysExSize / 2)
    sendMessage(bytes: [0xF0] + chunk)
    for _ in 0..<4 {
      sendMessage(bytes: chunk)
    }
    #expect(parser.isInSysEx)
    sendMessage(bytes: [0xF7, 0xF8])
    #expect(recorder.messages == [.timingClock])
  }

  @Test func `SysEx after oversized SysEx is delivered`() {
    let payload = [UInt8](repeating: 0x11, count: midi.configuration.maxSysExSize + 10)
    sendSysEx(payload: payload)
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0xF7])
    #expect(recorder.sysExPayloads == [[0x01, 0x02]])
  }

  @Test mutating func `Max SysEx size is configurable`() {
    #expect(MIDI(configuration: .init(clientName: "", uniqueId: 1)).configuration.maxSysExSize ==
            MIDI.defaultMaxSysExSize)
    #expect(MIDI(configuration: .init(clientName: "", uniqueId: 1, maxSysExSize: -1)).configuration.maxSysExSize == 0)

    midi = MIDI(configuration: .init(clientName: "", uniqueId: uniqueId, midiProto: .legacy, maxSysExSize: 4))
    recorder.attach(to: midi)
    parser = .init(midi: midi)
    sendMessage(bytes: [0xF0, 1, 2, 3, 4, 0xF7, 0xF0, 1, 2, 3, 4, 5, 0xF7])
    #expect(recorder.sysExPayloads == [[1, 2, 3, 4]])
  }

  @Test func `SysEx after unterminated SysEx is delivered`() {
    sendMessage(bytes: [0xF0, 0x01, 0x02, 0x03, 0x91, 64, 32, 0xF0, 0x04, 0xF7])
    #expect(recorder.messages == [.noteOn1(1, 64, 32), .systemExclusive(data: [0x04])])
  }

  @Test func `Parser without consumers`() {
    midi.onEvent = nil
    sendMessage(bytes: [0x91, 64, 32, 0x81, 64, 0])
    #expect(recorder.messages.isEmpty)
    // The endpoint info is still tracked
    #expect(midi.channels[sourceUniqueId] == 1)
    // MIDI 1.0 byte streams have no group
    #expect(midi.groups[sourceUniqueId] == nil)
  }

  @Test func `All messages`() {
    sendMessage(bytes: [0x81, 64, 32,
                        0x91, 63, 0,
                        0x91, 63, 1,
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
    let expected: [MIDIMessage] = [
      .noteOff1(1, 64, 32),
      .noteOff1(1, 63, 0),
      .noteOn1(1, 63, 1),
      .polyPressure1(1, 65, 123),
      .controlChange1(1, 123, 45),
      .programChange1(1, 12),
      .channelPressure1(1, 23),
      .pitchBend1(1, 4364),
      .timeCodeQuarterFrame(value: 98),
      .songPositionPointer(beats: 6988),
      .songSelect(song: 32),
      .tuneRequest,
      .timingClock,
      .start,
      .continue,
      .stop,
      .activeSensing,
      .systemReset
    ]
    #expect(recorder.messages == expected)
  }
}
