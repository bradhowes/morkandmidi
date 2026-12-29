// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import os

/// Legacy parser for MIDI 1.0 messages.
final class MIDI1Parser: Sendable {
  private let noConsumers: Int  = -2
  private let allChannels: Int  = -1
  /// The owner of the parser. Unowned because `MIDI` holds its parsers, so a strong reference would keep a `MIDI`
  /// instance alive for as long as it has connections. A parser is only used while its `MIDI` instance is alive.
  private unowned let midi: MIDI

  /// SysEx collection state. There is one parser per connection, and CoreMIDI delivers a connection's packets
  /// serially, so the lock is never contended -- it exists to satisfy `Sendable`. The state is moved out of the lock
  /// while a packet is processed, so the lock is never held while delivering events.
  private let sysExState: OSAllocatedUnfairLock<SysExBuffer>

  /// True if the last packet processed ended inside a SysEx message (visible for testing)
  var isInSysEx: Bool { sysExState.withLock { $0.active } }

  init(midi: MIDI) {
    self.midi = midi
    // Allocate the SysEx buffer up front so that collecting a payload does not allocate on CoreMIDI's thread.
    self.sysExState = .init(initialState: .allocate(maxSize: midi.configuration.maxSysExSize))
  }

  /**
   Extract MIDI messages from the bytes of a MIDI 1.0 packet and deliver them as `MIDIEvent` values

   - parameter source: the unique ID of the MIDI endpoint that sent the messages
   - parameter timestamp: the timestamp of the packet
   - parameter bytes: the bytes of the MIDI packet
   */
  func parse(source: MIDIUniqueID, timestamp: MIDITimeStamp, bytes: MIDIPacket.ByteCollection) {
    let byteCount = bytes.count
    guard byteCount > 0 else {
      log.error("empty packet")
      return
    }

    log.debug("packet - \(byteCount) bytes")
    let packet = Packet(source: source, midiSource: .init(uniqueID: source), timestamp: timestamp,
                        context: midi.receiveContext)
    processBytes(packet: packet, bytes: bytes)
  }
}

extension MIDI1Parser {

  /// What is common to all of the messages of a packet
  private struct Packet {
    let source: MIDIUniqueID
    let midiSource: MIDISource
    let timestamp: MIDITimeStamp
    let context: MIDI.ReceiveContext

    /// Deliver a message. Messages from MIDI 1.0 byte streams have no group, so they always report group 0.
    func deliver(_ message: MIDIMessage) {
      context.deliver(.init(source: midiSource, timestamp: timestamp, group: 0, message: message))
    }
  }

  /**
   Process the bytes of a packet, delivering complete messages.

   A system exclusive (SysEx) message starts with 0xF0 and its payload continues until EOX (0xF7). The payload is
   collected and delivered when the EOX is seen. Processing resumes after the EOX so that messages that follow it in the
   same packet are not lost. If the packet ends before the SysEx message does, the next packet from the same source
   continues the SysEx payload.

   Bytes that do not start a known message -- stray data bytes, a stray EOX, and the undefined status bytes 0xF4,
   0xF5, 0xF9, and 0xFD -- are single bytes and are skipped.
   */
  private func processBytes(packet: Packet, bytes: MIDIPacket.ByteCollection) {
    // Move the SysEx state out of the lock (leaving an empty placeholder) so the buffer stays uniquely referenced, and
    // put it back when done.
    var sysEx = sysExState.withLock { state in
      defer { state = SysExBuffer() }
      return state
    }
    defer {
      let state = sysEx
      sysExState.withLock { $0 = state }
    }

    var index = bytes.startIndex

    // Continue a SysEx message started in an earlier packet
    if sysEx.active {
      index = processSysEx(packet: packet, bytes: bytes, index: index, sysEx: &sysEx)
    }

    while index < bytes.endIndex {
      let status = bytes[index]
      index += 1

      guard let command = MsgKind(status) else {
        log.debug("skipping unexpected byte \(status.hex)")
        continue
      }

      if command == .systemExclusive {
        sysEx.start()
        index = processSysEx(packet: packet, bytes: bytes, index: index, sysEx: &sysEx)
        continue
      }

      index = process(packet: packet, command: command, status: status, bytes: bytes, index: index)
    }
  }

  /**
   Process the payload of a SysEx message, collecting the payload bytes. Real-time messages found in the payload are
   delivered, since MIDI 1.0 allows them to appear anywhere, including inside a SysEx message.

   When EOX (0xF7) is seen, the collected payload is delivered unless it exceeded `maxSysExSize` bytes, in which case
   it is dropped. Any other non-real-time status byte terminates the SysEx message without an EOX; the payload is
   considered incomplete and is dropped.

   - parameter packet: the packet being processed
   - parameter bytes: the bytes of the MIDI packet
   - parameter index: the index of the first payload byte to process
   - parameter sysEx: the SysEx collection state
   - returns: the index of the next byte to process after the SysEx payload
   */
  private func processSysEx(packet: Packet, bytes: MIDIPacket.ByteCollection, index: Int,
                            sysEx: inout SysExBuffer) -> Int {
    var index = index
    while index < bytes.endIndex {
      let byte = bytes[index]
      if byte < 0x80 {
        sysEx.append(byte)
        index += 1
      } else if byte >= 0xF8 {
        // Real-time message -- dispatch it (skip if undefined) and continue with the SysEx payload
        if let command = MsgKind(byte) {
          index = process(packet: packet, command: command, status: byte, bytes: bytes, index: index + 1)
        } else {
          index += 1
        }
      } else if byte == 0xF7 {
        if sysEx.invalid {
          log.info("dropping SysEx payload larger than \(sysEx.maxSize) bytes")
        } else if packet.context.hasConsumers {
          log.debug("SysEx - \(sysEx.bytes.count) bytes")
          packet.deliver(.systemExclusive(data: sysEx.payloadCopy))
        }
        sysEx.finish()
        return index + 1
      } else {
        // Any other status byte terminates the SysEx message and starts the next one, so do not consume it.
        log.info("dropping SysEx payload of \(sysEx.bytes.count) bytes terminated by status \(byte.hex) instead of EOX")
        sysEx.finish()
        return index
      }
    }

    log.debug("SysEx - \(sysEx.bytes.count) bytes so far, continues in next packet")
    return index
  }

  /**
   Deliver a fixed-length message if it is accepted by the filters and is complete.

   - parameter packet: the packet being processed
   - parameter command: the message kind
   - parameter status: the status byte of the message
   - parameter bytes: the bytes of the MIDI packet
   - parameter index: the index of the first data byte of the message
   - returns: the index of the byte following the message
   */
  private func process(packet: Packet, command: MsgKind, status: UInt8, bytes: MIDIPacket.ByteCollection,
                       index: Int) -> Int {
    let needed = command.byteCount
    if acceptsCommand(packet: packet, status: status, command: command),
       packet.context.hasConsumers,
       index + needed <= bytes.endIndex,
       let message = message(command: command, channel: .init(truncatingIfNeeded: status), bytes: bytes,
                             index: index) {
      packet.deliver(message)
    }
    return index + needed
  }

  private func acceptsCommand(packet: Packet, status: UInt8, command: MIDI1Parser.MsgKind) -> Bool {
    guard command.hasChannel else { return true }
    let receiverChannel = packet.context.hasConsumers ? packet.context.channelFilter : noConsumers
    let packetChannel = Int(status & 0x0F)
    midi.updateEndpointInfo(uniqueId: packet.source, group: -1, channel: packetChannel)
    log.debug("message: \(command.rawValue) packetChannel: \(packetChannel)")
    return receiverChannel == allChannels || receiverChannel == packetChannel
  }

  // swiftlint:disable cyclomatic_complexity

  /**
   Convert a fixed-length message. A note-on with a velocity of 0 is a note-off.

   - parameter command: the message kind
   - parameter channel: the channel of the message (ignored for system messages)
   - parameter bytes: the bytes of the MIDI packet
   - parameter index: the index of the first data byte of the message
   - returns: the message, or nil for a SysEx message, which is handled by `processSysEx`
   */
  private func message(command: MIDI1Parser.MsgKind, channel: UInt4, bytes: MIDIPacket.ByteCollection,
                       index: Int) -> MIDIMessage? {
    func byte0() -> UInt7 { .init(truncatingIfNeeded: bytes[index]) }
    func byte1() -> UInt7 { .init(truncatingIfNeeded: bytes[index + 1]) }
    func word() -> UInt14 { .init(msb: byte1(), lsb: byte0()) }

    switch command {
    case .noteOff: return .noteOff(channel: channel, note: byte0(), velocity: .init(midi1: byte1()), attribute: nil)
    case .noteOn:
      let velocity = byte1()
      return velocity == 0
      ? .noteOff(channel: channel, note: byte0(), velocity: .init(midi1: 0), attribute: nil)
      : .noteOn(channel: channel, note: byte0(), velocity: .init(midi1: velocity), attribute: nil)
    case .polyphonicKeyPressure:
      return .polyphonicKeyPressure(channel: channel, note: byte0(), pressure: .init(midi1: byte1()))
    case .controlChange: return .controlChange(channel: channel, controller: byte0(), value: .init(midi1: byte1()))
    case .programChange: return .programChange(channel: channel, program: byte0(), bank: nil)
    case .channelPressure: return .channelPressure(channel: channel, pressure: .init(midi1: byte0()))
    case .pitchBendChange: return .pitchBend(channel: channel, value: .init(midi1: word()))
    case .systemExclusive: return nil // handled by `processSysEx`
    case .timeCodeQuarterFrame: return .timeCodeQuarterFrame(value: byte0())
    case .songPositionPointer: return .songPositionPointer(beats: word())
    case .songSelect: return .songSelect(song: byte0())
    case .tuneRequest: return .tuneRequest
    case .timingClock: return .timingClock
    case .startCurrentSequence: return .start
    case .continueCurrentSequence: return .continue
    case .stopCurrentSequence: return .stop
    case .activeSensing: return .activeSensing
    case .reset: return .systemReset
    }
  }

  // swiftlint:enable cyclomatic_complexity

  /// MIDI 1.0 messages
  private enum MsgKind: UInt8 {
    case noteOff = 0x80
    case noteOn = 0x90
    case polyphonicKeyPressure = 0xA0
    case controlChange = 0xB0
    case programChange = 0xC0
    case channelPressure = 0xD0
    case pitchBendChange = 0xE0
    case systemExclusive = 0xF0
    case timeCodeQuarterFrame = 0xF1
    case songPositionPointer = 0xF2
    case songSelect = 0xF3
    case tuneRequest = 0xF6
    case timingClock = 0xF8
    case startCurrentSequence = 0xFA
    case continueCurrentSequence = 0xFB
    case stopCurrentSequence = 0xFC
    case activeSensing = 0xFE
    case reset = 0xFF

    /**
     Attempt to convert a byte into a MIDI command.

     - parameter raw: the byte to use
     */
    init?(_ raw: UInt8) {
      // Commands starting at 0xF0 require the whole byte, not just the upper 4 bits.
      let highNibble = raw & 0xF0
      self.init(rawValue: highNibble == 0xF0 ? raw : highNibble)
    }

    /// True if MIDI message has channel
    var hasChannel: Bool { self.rawValue < 0xF0 }

    /// Number of data bytes that follow the status byte. A SysEx message has a variable-length payload that is handled
    /// by `processSysEx`.
    var byteCount: Int {
      switch self {
      case .noteOff: return 2
      case .noteOn: return 2
      case .polyphonicKeyPressure: return 2
      case .controlChange: return 2
      case .programChange: return 1
      case .channelPressure: return 1
      case .pitchBendChange: return 2
      case .systemExclusive: return 0
      case .timeCodeQuarterFrame: return 1
      case .songPositionPointer: return 2
      case .songSelect: return 1
      case .tuneRequest: return 0
      case .timingClock: return 0
      case .startCurrentSequence: return 0
      case .continueCurrentSequence: return 0
      case .stopCurrentSequence: return 0
      case .activeSensing: return 0
      case .reset: return 0
      }
    }
  }
}

private let log: Logger = .init(category: "MIDI1Parser")
