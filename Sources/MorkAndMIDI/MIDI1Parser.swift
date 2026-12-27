// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import os

/// Legacy parser for MIDI 1.0 messages.
final class MIDI1Parser: Sendable {
  /// Maximum number of SysEx payload bytes that will be collected. Payloads that are larger are dropped.
  static let maxSysExSize = 4096

  private let noReceiver: Int  = -2
  private let allChannels: Int  = -1
  private let midi: MIDI

  /// State of a SysEx message being collected. This persists across packets because CoreMIDI may split a long SysEx
  /// message over multiple packets.
  struct SysExState: Sendable {
    /// True while inside a SysEx message that has not yet been terminated
    var active = false
    /// True if the payload exceeded `maxSysExSize` bytes
    var overflowed = false
    /// The payload bytes collected so far (without the 0xF0 and 0xF7 markers)
    var buffer: [UInt8] = []

    /// Begin collecting a new SysEx payload, reusing the buffer's storage
    mutating func start() {
      active = true
      overflowed = false
      buffer.removeAll(keepingCapacity: true)
    }

    /// Add a payload byte. Bytes beyond `maxSysExSize` are dropped and the payload is flagged as overflowed.
    mutating func append(_ byte: UInt8) {
      if buffer.count < MIDI1Parser.maxSysExSize {
        buffer.append(byte)
      } else {
        overflowed = true
      }
    }

    /// Stop collecting, reusing the buffer's storage for the next SysEx payload
    mutating func finish() {
      active = false
      overflowed = false
      buffer.removeAll(keepingCapacity: true)
    }
  }

  /// SysEx collection state. There is one parser per connection, and CoreMIDI delivers a connection's packets
  /// serially, so the lock is never contended -- it exists to satisfy `Sendable`. The state is moved out of the lock
  /// while a packet is processed, so the lock is never held while calling the receiver.
  private let sysExState: OSAllocatedUnfairLock<SysExState>

  /// True if the last packet processed ended inside a SysEx message (visible for testing)
  var isInSysEx: Bool { sysExState.withLock { $0.active } }

  init(midi: MIDI) {
    self.midi = midi
    // Allocate the SysEx buffer up front so that collecting a payload does not allocate on CoreMIDI's thread.
    var state = SysExState()
    state.buffer.reserveCapacity(Self.maxSysExSize)
    self.sysExState = .init(initialState: state)
  }

  /**
   Extract MIDI messages from the bytes of a MIDI 1.0 packet and dispatch them to the receiver

   - parameter source: the unique ID of the MIDI endpoint that sent the messages
   - parameter bytes: the bytes of the MIDI packet
   */
  func parse(source: MIDIUniqueID, bytes: MIDIPacket.ByteCollection) {
    let byteCount = bytes.count
    guard byteCount > 0 else {
      log.error("empty packet")
      return
    }

    log.debug("packet - \(byteCount) bytes")
    processBytes(source: source, bytes: bytes, context: midi.receiveContext)
  }
}

extension MIDI1Parser {

  /**
   Process the bytes of a packet, dispatching complete messages to the receiver.

   A system exclusive (SysEx) message starts with 0xF0 and its payload continues until EOX (0xF7). The payload is
   collected and sent to the receiver when the EOX is seen. Processing resumes after the EOX so that messages that
   follow it in the same packet are not lost. If the packet ends before the SysEx message does, the next packet from
   the same source continues the SysEx payload.

   Bytes that do not start a known message -- stray data bytes, a stray EOX, and the undefined status bytes 0xF4,
   0xF5, 0xF9, and 0xFD -- are single bytes and are skipped.
   */
  private func processBytes(source: MIDIUniqueID, bytes: MIDIPacket.ByteCollection, context: MIDI.ReceiveContext) {
    // Move the SysEx state out of the lock (leaving an empty placeholder) so the buffer stays uniquely referenced, and
    // put it back when done.
    var sysEx = sysExState.withLock { state in
      defer { state = SysExState() }
      return state
    }
    defer {
      let state = sysEx
      sysExState.withLock { $0 = state }
    }

    var index = bytes.startIndex

    // Continue a SysEx message started in an earlier packet
    if sysEx.active {
      index = processSysEx(source: source, bytes: bytes, index: index, context: context, sysEx: &sysEx)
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
        index = processSysEx(source: source, bytes: bytes, index: index, context: context, sysEx: &sysEx)
        continue
      }

      index = process(source: source, command: command, status: status, bytes: bytes, index: index, context: context)
    }
  }

  /**
   Process the payload of a SysEx message, collecting the payload bytes. Real-time messages found in the payload are
   dispatched, since MIDI 1.0 allows them to appear anywhere, including inside a SysEx message.

   When EOX (0xF7) is seen, the collected payload is sent to the receiver unless it exceeded `maxSysExSize` bytes, in
   which case it is dropped. Any other non-real-time status byte terminates the SysEx message without an EOX; the
   payload is considered incomplete and is dropped.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter bytes: the bytes of the MIDI packet
   - parameter index: the index of the first payload byte to process
   - parameter context: the receiver and filter settings
   - parameter sysEx: the SysEx collection state
   - returns: the index of the next byte to process after the SysEx payload
   */
  private func processSysEx(source: MIDIUniqueID, bytes: MIDIPacket.ByteCollection, index: Int,
                            context: MIDI.ReceiveContext, sysEx: inout SysExState) -> Int {
    var index = index
    while index < bytes.endIndex {
      let byte = bytes[index]
      if byte < 0x80 {
        sysEx.append(byte)
        index += 1
      } else if byte >= 0xF8 {
        // Real-time message -- dispatch it (skip if undefined) and continue with the SysEx payload
        if let command = MsgKind(byte) {
          index = process(source: source, command: command, status: byte, bytes: bytes, index: index + 1,
                          context: context)
        } else {
          index += 1
        }
      } else if byte == 0xF7 {
        if sysEx.overflowed {
          log.info("dropping SysEx payload larger than \(Self.maxSysExSize) bytes")
        } else {
          log.debug("SysEx - \(sysEx.buffer.count) bytes")
          context.receiver?.systemExclusive(source: source, data: sysEx.buffer, group: 0)
        }
        sysEx.finish()
        return index + 1
      } else {
        // Any other status byte terminates the SysEx message and starts the next one, so do not consume it.
        log.info("dropping SysEx payload of \(sysEx.buffer.count) bytes terminated by status \(byte.hex) instead of EOX")
        sysEx.finish()
        return index
      }
    }

    log.debug("SysEx - \(sysEx.buffer.count) bytes so far, continues in next packet")
    return index
  }

  /**
   Dispatch a fixed-length message if it is accepted by the filters and is complete.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter command: the message kind
   - parameter status: the status byte of the message
   - parameter bytes: the bytes of the MIDI packet
   - parameter index: the index of the first data byte of the message
   - parameter context: the receiver and filter settings
   - returns: the index of the byte following the message
   */
  private func process(source: MIDIUniqueID, command: MsgKind, status: UInt8, bytes: MIDIPacket.ByteCollection,
                       index: Int, context: MIDI.ReceiveContext) -> Int {
    let needed = command.byteCount
    if acceptsCommand(source: source, status: status, command: command, context: context),
       let receiver = context.receiver,
       index + needed <= bytes.endIndex {
      let channel = command.hasChannel ? UInt8(status & 0x0F) : 0
      dispatch(source: source, command: command, channel: channel, receiver: receiver, bytes: bytes, index: index)
    }
    return index + needed
  }

  private func acceptsCommand(source: MIDIUniqueID, status: UInt8, command: MIDI1Parser.MsgKind,
                              context: MIDI.ReceiveContext) -> Bool {
    guard command.hasChannel else { return true }
    let receiverChannel = context.receiver == nil ? noReceiver : context.channelFilter
    let packetChannel = Int(status & 0x0F)
    midi.updateEndpointInfo(uniqueId: source, group: -1, channel: packetChannel)
    log.debug("message: \(command.rawValue) packetChannel: \(packetChannel)")
    return receiverChannel == allChannels || receiverChannel == packetChannel
  }

  // swiftlint:disable cyclomatic_complexity

  private func dispatch(source: MIDIUniqueID, command: MIDI1Parser.MsgKind, channel: UInt8, receiver: Receiver,
                bytes: MIDIPacket.ByteCollection, index: Int) {
    func byte0() -> UInt8 { bytes[index] }
    func byte1() -> UInt8 { bytes[index + 1] }
    func word() -> UInt16 { UInt16(byte1()) << 7 + UInt16(byte0()) }

    switch command {
    case .noteOff: receiver.noteOff(source: source, note: byte0(), velocity: byte1(), group: 0, channel: channel)
    case .noteOn: receiver.noteOn(source: source, note: byte0(), velocity: byte1(), group: 0, channel: channel)
    case .polyphonicKeyPressure: receiver.polyphonicKeyPressure(source: source, note: byte0(), pressure: byte1(),
                                                                group: 0, channel: channel)
    case .controlChange: receiver.controlChange(source: source, controller: byte0(), value: byte1(), group: 0,
                                                channel: channel)
    case .programChange: receiver.programChange(source: source, program: byte0(), group: 0, channel: channel)
    case .channelPressure: receiver.channelPressure(source: source, pressure: byte0(), group: 0, channel: channel)
    case .pitchBendChange: receiver.pitchBendChange(source: source, value: word(), group: 0, channel: channel)
    case .systemExclusive: break // handled by `processSysEx`
    case .timeCodeQuarterFrame: receiver.timeCodeQuarterFrame(source: source, value: byte0(), group: 0)
    case .songPositionPointer: receiver.songPositionPointer(source: source, value: word(), group: 0)
    case .songSelect: receiver.songSelect(source: source, value: byte0(), group: 0)
    case .tuneRequest: receiver.tuneRequest(source: source, group: 0)
    case .timingClock: receiver.timingClock(source: source, group: 0)
    case .startCurrentSequence: receiver.startCurrentSequence(source: source, group: 0)
    case .continueCurrentSequence: receiver.continueCurrentSequence(source: source, group: 0)
    case .stopCurrentSequence: receiver.stopCurrentSequence(source: source, group: 0)
    case .activeSensing: receiver.activeSensing(source: source, group: 0)
    case .reset: receiver.systemReset(source: source, group: 0)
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
