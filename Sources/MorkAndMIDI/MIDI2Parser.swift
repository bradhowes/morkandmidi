// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI
import os

/**
 Parser of Universal MIDI Packet (v2 of MIDI spec)
 */
public struct MIDI2Parser: Sendable {
  private let allChannelGroupFilter = -1
  private let neverChannelGroupFilter = -2

  // From M2-104-UM Universal MIDI Packet (UMP) Format and MIDI 2.0 Protocol Appendix G
  enum UniversalMessageType: UInt8 {
    case utility = 0
    case systemCommonAndRealTime = 1
    case midi1ChannelVoice = 2
    case data64bit = 3
    case midi2ChannelVoice = 4
    case data128bit = 5

    var wordCount: Int {
      switch self {
      case .utility: return 1
      case .systemCommonAndRealTime: return 1
      case .midi1ChannelVoice: return 1
      case .data64bit: return 2
      case .midi2ChannelVoice: return 2
      case .data128bit: return 4
      }
    }

    static func from(word: UInt32) -> UniversalMessageType? { .init(rawValue: word.byte0.highNibble) }

    /**
     Obtain the size of a UMP message from its 4-bit message type (MT) field. The UMP spec defines a size for *every*
     message type, including reserved ones, so that receivers can skip over messages they do not understand.

     - parameter messageType: the MT value (0-15)
     - returns: number of 32-bit words in the message
     */
    static func wordCount(forMessageType messageType: UInt8) -> Int {
      switch messageType & 0x0F {
      case 0x0, 0x1, 0x2, 0x6, 0x7: return 1
      case 0x3, 0x4, 0x8, 0x9, 0xA: return 2
      case 0xB, 0xC, 0xE: return 3
      default: return 4 // 0x5, 0xD (Flex Data), 0xF (UMP Stream)
      }
    }
  }

  /// Channel voice message status values (upper nibble of byte 1). Statuses 0x8-0xE are valid in both MIDI 1.0
  /// (MT 2) and MIDI 2.0 (MT 4) channel voice messages; statuses 0x0-0x6 and 0xF are only valid in MIDI 2.0 (MT 4)
  /// channel voice messages.
  enum ChannelVoiceMessage: UInt8 {
    case registeredPerNoteControllerChange = 0
    case assignablePerNoteControllerChange = 1
    case registeredControllerChange = 2
    case assignableControllerChange = 3
    case relativeRegisteredControllerChange = 4
    case relativeAssignableControllerChange = 5
    case perNotePitchBendChange = 6
    case noteOff = 8
    case noteOn = 9
    case polyphonicKeyPressure = 10
    case controlChange = 11
    case programChange = 12
    case channelPressure = 13
    case pitchBendChange = 14
    case perNoteManagement = 15

    static func from(word: UInt32) -> ChannelVoiceMessage? { .init(rawValue: word.byte1.highNibble) }
    static func channel(word: UInt32) -> UInt8 { word.byte1.lowNibble }
  }

  enum SystemCommonAndRealTimeMessage: UInt8 {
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

    static func from(word: UInt32) -> SystemCommonAndRealTimeMessage? { .init(rawValue: word.byte1) }
  }

  /// Status values of Data 64-bit (MT 3) messages, which carry 7-bit system exclusive (SysEx7) data
  enum SysEx7Status: UInt8 {
    case complete = 0
    case start = 1
    case `continue` = 2
    case end = 3
  }

  /// Status values of Data 128-bit (MT 5) messages, which carry 8-bit system exclusive (SysEx8) data or a Mixed Data
  /// Set
  enum SysEx8Status: UInt8 {
    case complete = 0
    case start = 1
    case `continue` = 2
    case end = 3
    case mixedDataSetHeader = 8
    case mixedDataSetPayload = 9
  }

  /// The owner of the parser. Unowned because `MIDI` holds its parsers, so a strong reference would keep a `MIDI`
  /// instance alive for as long as it has connections. A parser is only used while its `MIDI` instance is alive.
  private unowned let midi: MIDI

  /// SysEx collection state, one per group. There is one parser per connection, and CoreMIDI delivers a connection's
  /// packets serially, so the lock is never contended -- it exists to satisfy `Sendable`. The buffers are moved out of
  /// the lock while a packet is processed, so the lock is never held while delivering events.
  private let sysExBuffers: OSAllocatedUnfairLock<[SysExBuffer]>

  /// SysEx8 collection state. Handled the same way as `sysExBuffers`.
  private let sysEx8Pool: OSAllocatedUnfairLock<SysEx8Pool>

  init(midi: MIDI) {
    self.midi = midi
    // Allocate a SysEx buffer for each group up front so that collecting a payload does not allocate on CoreMIDI's
    // thread. UMP allows SysEx messages on different groups to be interleaved.
    let maxSize = midi.configuration.maxSysExSize
    self.sysExBuffers = .init(initialState: (0..<16).map { _ in SysExBuffer.allocate(maxSize: maxSize) })
    // Likewise for SysEx8 payloads, but from a fixed pool since there may be up to 256 interleaved payloads per group.
    self.sysEx8Pool = .init(initialState: .allocate(poolSize: midi.configuration.maxSysEx8PoolSize,
                                                    maxBufferSize: maxSize))
  }

  /// - returns: true if the last packet processed ended inside a SysEx message for the given group (visible for
  /// testing)
  func isInSysEx(group: Int) -> Bool { sysExBuffers.withLock { $0[group].active } }

  /// - returns: true if the last packet processed ended inside a SysEx8 message for the given group and stream ID
  /// (visible for testing)
  func isInSysEx8(group: UInt8, stream: UInt8) -> Bool {
    sysEx8Pool.withLock { pool in
      pool.slot(for: .init(group: group, stream: stream)).map { pool.buffers[$0].active } ?? false
    }
  }
}

// swiftlint:disable cyclomatic_complexity

extension MIDI2Parser {

  /**
   Extract MIDI messages from the words of a Universal MIDI Packet and deliver them as `MIDIEvent` values.

   - parameter source: the unique ID of the MIDI endpoint that sent the messages
   - parameter timestamp: the timestamp of the packet
   - parameter words: the 32-bit words of the UMP event packet
   */
  func parse(source: MIDIUniqueID, timestamp: MIDITimeStamp, words: MIDIEventPacket.WordCollection) {
    let context = midi.receiveContext
    let hasConsumers = context.hasConsumers
    let receiverGroup = hasConsumers ? context.groupFilter : neverChannelGroupFilter
    let receiverChannel = hasConsumers ? context.channelFilter : neverChannelGroupFilter
    let midiSource = MIDISource(uniqueID: source)

    /// - returns: true if the group of the message passes the group filter
    func acceptsGroup(_ word: UInt32) -> Bool {
      receiverGroup == allChannelGroupFilter || receiverGroup == Int(word.byte0.lowNibble)
    }

    /// Records the group/channel seen from the source, and returns true if the message passes both the group and
    /// channel filters. Only use for channel voice messages (MT 2 and MT 4) where byte 1 holds the channel.
    func acceptsChannelMessage(_ word: UInt32) -> Bool {
      let messageGroup = Int(word.byte0.lowNibble)
      let messageChannel = Int(word.byte1.lowNibble)
      midi.updateEndpointInfo(uniqueId: source, group: messageGroup, channel: messageChannel)
      return acceptsGroup(word) && (receiverChannel == allChannelGroupFilter || receiverChannel == messageChannel)
    }

    /// Deliver a message, taking the group from the first word of the UMP message that carried it
    func deliver(_ message: MIDIMessage?, word0: UInt32) {
      guard let message else { return }
      context.deliver(.init(source: midiSource, timestamp: timestamp,
                            group: .init(truncatingIfNeeded: word0.byte0.lowNibble), message: message))
    }

    // Move the SysEx buffers out of the lock (leaving an empty placeholder) so they stay uniquely referenced, and put
    // them back when done.
    var sysExBuffers = self.sysExBuffers.withLock { buffers in
      defer { buffers = [] }
      return buffers
    }
    defer {
      let buffers = sysExBuffers
      self.sysExBuffers.withLock { $0 = buffers }
    }
    var sysEx8Pool = self.sysEx8Pool.withLock { pool in
      defer { pool = SysEx8Pool() }
      return pool
    }
    defer {
      let pool = sysEx8Pool
      self.sysEx8Pool.withLock { $0 = pool }
    }

    var index = words.startIndex
    while index < words.endIndex {
      let word0 = words[index]
      let wordCount = UniversalMessageType.wordCount(forMessageType: word0.byte0.highNibble)

      // Never read past the end of the packet -- a truncated message ends processing of the packet.
      guard words.distance(from: index, to: words.endIndex) >= wordCount else {
        log.error("truncated UMP message - \(word0) needs \(wordCount) words")
        return
      }
      defer { index = words.index(index, offsetBy: wordCount) }

      guard let messageType = UniversalMessageType.from(word: word0) else {
        log.debug("skipping unsupported UniversalMessageType - \(word0)")
        continue
      }

      switch messageType {
      case .utility: log.debug("skipping utility messages")
      case .systemCommonAndRealTime:
        // System messages have a group but no channel. They are subject to the group filter only, and they do not
        // update the endpoint info since there is no channel to report.
        if hasConsumers, acceptsGroup(word0) {
          deliver(systemCommonAndRealTimeMessage(word0), word0: word0)
        }
      case .midi1ChannelVoice:
        if acceptsChannelMessage(word0) {
          deliver(midi1ChannelVoiceMessage(word0), word0: word0)
        }
      case .data64bit:
        // SysEx payloads are collected even without consumers (or if filtered out) so that the SysEx state stays
        // consistent if the consumers or filter change in the middle of a SysEx message.
        let word1 = words[words.index(after: index)]
        let group = Int(word0.byte0.lowNibble)
        let message = processSysEx7(data1: word0, data2: word1, buffer: &sysExBuffers[group],
                                    wanted: hasConsumers && acceptsGroup(word0))
        deliver(message, word0: word0)
      case .midi2ChannelVoice:
        if acceptsChannelMessage(word0) {
          let word1 = words[words.index(after: index)]
          deliver(midi2ChannelVoiceMessage(word0, word1), word0: word0)
        }
      case .data128bit:
        // Like SysEx7 payloads, SysEx8 payloads are collected even without consumers (or if filtered out).
        let word1 = words[words.index(index, offsetBy: 1)]
        let word2 = words[words.index(index, offsetBy: 2)]
        let word3 = words[words.index(index, offsetBy: 3)]
        let message = processSysEx8(words: (word0, word1, word2, word3), pool: &sysEx8Pool,
                                    wanted: hasConsumers && acceptsGroup(word0))
        deliver(message, word0: word0)
      }
    }
  }
}

extension MIDI2Parser {

  // swiftlint:disable function_body_length

  /**
   Process a Data 128-bit (MT 5) message. SysEx8 messages carry a stream ID and up to 13 bytes of an 8-bit SysEx
   payload. As with SysEx7, a payload arrives either in a single "complete" message, or as a "start" message followed by
   zero or more "continue" messages and an "end" message. Payloads are identified by their group and stream ID, and
   each is collected in a buffer from a fixed pool. When the payload is complete, it is returned unless it is invalid
   (larger than `maxSysExSize` bytes, or containing a message with an invalid byte count), in which case it is dropped.
   A payload that starts when all buffers of the pool are in use is dropped.

   Mixed Data Set messages are not supported and are skipped.

   - parameter words: the four words of the message
   - parameter pool: the pool of SysEx8 buffers
   - parameter wanted: true if a complete payload should be returned
   - returns: the complete SysEx8 message, or nil if the payload is not complete, is invalid, or is not wanted
   */
  private func processSysEx8(words: (UInt32, UInt32, UInt32, UInt32), pool: inout SysEx8Pool,
                             wanted: Bool) -> MIDIMessage? {
    let group = words.0.byte0.lowNibble
    // The byte count includes the stream ID
    let byteCount = Int(words.0.byte1.lowNibble)
    let stream = words.0.byte2
    let key = SysEx8Pool.Key(group: group, stream: stream)

    guard let status = SysEx8Status(rawValue: words.0.byte1.highNibble) else {
      log.error("invalid SysEx8 status - \(words.0)")
      return nil
    }

    let slot: Int
    switch status {
    case .mixedDataSetHeader, .mixedDataSetPayload:
      log.debug("skipping Mixed Data Set message")
      return nil
    case .complete, .start:
      guard let claimed = pool.claim(key) else {
        log.info("dropping SysEx8 payload on group \(group) stream \(stream) -- all \(pool.size) buffers in use")
        return nil
      }
      if pool.buffers[claimed].active {
        log.info("dropping SysEx8 payload of \(pool.buffers[claimed].bytes.count) bytes on group \(group) stream " +
                 "\(stream) that was not ended")
      }
      pool.buffers[claimed].start()
      slot = claimed
    case .continue, .end:
      guard let found = pool.slot(for: key) else {
        log.info("ignoring SysEx8 \(status == .end ? "end" : "continue") on group \(group) stream \(stream) " +
                 "without a start")
        return nil
      }
      slot = found
    }

    if byteCount < 1 || byteCount > 14 {
      log.error("invalid SysEx8 byte count \(byteCount) on group \(group) stream \(stream)")
      pool.buffers[slot].markInvalid()
    } else {
      // Payload bytes are byte 3 of the first word followed by bytes 0-3 of the remaining words.
      for offset in 0..<(byteCount - 1) {
        let byte: UInt8
        switch offset {
        case 0: byte = words.0.byte3
        case 1...4: byte = UInt8(truncatingIfNeeded: words.1 >> (8 * (4 - offset)))
        case 5...8: byte = UInt8(truncatingIfNeeded: words.2 >> (8 * (8 - offset)))
        default: byte = UInt8(truncatingIfNeeded: words.3 >> (8 * (12 - offset)))
        }
        pool.buffers[slot].append(byte)
      }
    }

    guard status == .complete || status == .end else { return nil }

    var message: MIDIMessage?
    if pool.buffers[slot].invalid {
      log.info("dropping invalid SysEx8 payload on group \(group) stream \(stream)")
    } else if wanted {
      log.debug("SysEx8 - \(pool.buffers[slot].bytes.count) bytes on group \(group) stream \(stream)")
      message = .systemExclusive8(streamID: stream, data: pool.buffers[slot].payloadCopy)
    }
    pool.release(slot)
    return message
  }

  // swiftlint:enable function_body_length

  /**
   Process a Data 64-bit (MT 3) message that carries up to 6 bytes of a 7-bit SysEx payload. A payload arrives either in
   a single "complete" message, or as a "start" message followed by zero or more "continue" messages and an "end"
   message. When the payload is complete, it is returned unless it is invalid (larger than `maxSysExSize` bytes, or
   containing a message with an invalid byte count), in which case it is dropped.

   - parameter data1: the first word of the message
   - parameter data2: the second word of the message
   - parameter buffer: the SysEx buffer for the message's group
   - parameter wanted: true if a complete payload should be returned
   - returns: the complete SysEx message, or nil if the payload is not complete, is invalid, or is not wanted
   */
  private func processSysEx7(data1: UInt32, data2: UInt32, buffer: inout SysExBuffer, wanted: Bool) -> MIDIMessage? {
    let group = data1.byte0.lowNibble
    let byteCount = Int(data1.byte1.lowNibble)
    guard let status = SysEx7Status(rawValue: data1.byte1.highNibble) else {
      log.error("invalid SysEx7 status - \(data1)")
      return nil
    }

    switch status {
    case .complete, .start:
      if buffer.active {
        log.info("dropping SysEx payload of \(buffer.bytes.count) bytes on group \(group) that was not ended")
      }
      buffer.start()
    case .continue, .end:
      guard buffer.active else {
        log.info("ignoring SysEx7 \(status == .end ? "end" : "continue") on group \(group) without a start")
        return nil
      }
    }

    if byteCount > 6 {
      log.error("invalid SysEx7 byte count \(byteCount) on group \(group)")
      buffer.markInvalid()
    } else {
      // Payload bytes are bytes 2-3 of the first word followed by bytes 0-3 of the second word.
      for offset in 0..<byteCount {
        buffer.append(offset < 2 ? (offset == 0 ? data1.byte2 : data1.byte3)
                                 : UInt8(truncatingIfNeeded: data2 >> (8 * (5 - offset))))
      }
    }

    guard status == .complete || status == .end else { return nil }

    var message: MIDIMessage?
    if buffer.invalid {
      log.info("dropping invalid SysEx payload on group \(group)")
    } else if wanted {
      log.debug("SysEx - \(buffer.bytes.count) bytes on group \(group)")
      message = .systemExclusive(data: buffer.payloadCopy)
    }
    buffer.finish()
    return message
  }

  /**
   Convert a system common or real-time (MT 1) message.

   - parameter data: the word of the message
   - returns: the message, or nil if the status is not valid
   */
  func systemCommonAndRealTimeMessage(_ data: UInt32) -> MIDIMessage? {
    switch SystemCommonAndRealTimeMessage.from(word: data) {
    case .timeCodeQuarterFrame: return .timeCodeQuarterFrame(value: .init(truncatingIfNeeded: data.byte2))
    case .songPositionPointer: return .songPositionPointer(beats: midi1Word(data))
    case .songSelect: return .songSelect(song: .init(truncatingIfNeeded: data.byte2))
    case .tuneRequest: return .tuneRequest
    case .timingClock: return .timingClock
    case .startCurrentSequence: return .start
    case .continueCurrentSequence: return .continue
    case .stopCurrentSequence: return .stop
    case .activeSensing: return .activeSensing
    case .reset: return .systemReset
    case nil:
      log.error("invalid SystemCommonAndRealTimeMessage - \(data)")
      return nil
    }
  }

  /**
   Convert a MIDI 1.0 channel voice (MT 2) message. As in a MIDI 1.0 byte stream, a note-on with a velocity of 0 is a
   note-off.

   - parameter data: the word of the message
   - returns: the message, or nil if the status is not valid in a MIDI 1.0 channel voice message
   */
  func midi1ChannelVoiceMessage(_ data: UInt32) -> MIDIMessage? {
    let channel = UInt4(truncatingIfNeeded: ChannelVoiceMessage.channel(word: data))
    let data1 = UInt7(truncatingIfNeeded: data.byte2)
    let data2 = UInt7(truncatingIfNeeded: data.byte3)
    switch ChannelVoiceMessage.from(word: data) {
    case .noteOff:
      return .noteOff(channel: channel, note: data1, velocity: .init(midi1: data2), attribute: nil)
    case .noteOn:
      return data2 == 0
      ? .noteOff(channel: channel, note: data1, velocity: .init(midi1: 0), attribute: nil)
      : .noteOn(channel: channel, note: data1, velocity: .init(midi1: data2), attribute: nil)
    case .polyphonicKeyPressure:
      return .polyphonicKeyPressure(channel: channel, note: data1, pressure: .init(midi1: data2))
    case .controlChange:
      return .controlChange(channel: channel, controller: data1, value: .init(midi1: data2))
    case .programChange:
      return .programChange(channel: channel, program: data1, bank: nil)
    case .channelPressure:
      return .channelPressure(channel: channel, pressure: .init(midi1: data1))
    case .pitchBendChange:
      return .pitchBend(channel: channel, value: .init(midi1: midi1Word(data)))
    case .registeredPerNoteControllerChange, .assignablePerNoteControllerChange, .registeredControllerChange,
        .assignableControllerChange, .relativeRegisteredControllerChange, .relativeAssignableControllerChange,
        .perNotePitchBendChange, .perNoteManagement, nil:
      log.debug("ignoring MIDI 2.0-only or invalid status in MIDI 1.0 channel voice message - \(data)")
      return nil
    }
  }

  /**
   Convert a MIDI 2.0 channel voice (MT 4) message.

   - parameter data1: the first word of the message
   - parameter data2: the second word of the message
   - returns: the message, or nil if the status is not valid
   */
  func midi2ChannelVoiceMessage(_ data1: UInt32, _ data2: UInt32) -> MIDIMessage? {
    let channel = UInt4(truncatingIfNeeded: ChannelVoiceMessage.channel(word: data1))
    let note = UInt7(truncatingIfNeeded: data1.byte2)
    // For (N)RPN messages, byte2 holds the 7-bit bank and byte3 holds the 7-bit index.
    let bank = UInt7(truncatingIfNeeded: data1.byte2)
    let index = UInt7(truncatingIfNeeded: data1.byte3)
    let value = ControlValue(midi2: data2)
    switch ChannelVoiceMessage.from(word: data1) {
    case .registeredPerNoteControllerChange:
      return .registeredPerNoteController(channel: channel, note: note, controller: data1.byte3, value: value)
    case .assignablePerNoteControllerChange:
      return .assignablePerNoteController(channel: channel, note: note, controller: data1.byte3, value: value)
    case .registeredControllerChange:
      return .registeredController(channel: channel, bank: bank, index: index, value: value)
    case .assignableControllerChange:
      return .assignableController(channel: channel, bank: bank, index: index, value: value)
    case .relativeRegisteredControllerChange:
      return .relativeRegisteredController(channel: channel, bank: bank, index: index, delta: .init(bitPattern: data2))
    case .relativeAssignableControllerChange:
      return .relativeAssignableController(channel: channel, bank: bank, index: index, delta: .init(bitPattern: data2))
    case .perNotePitchBendChange:
      return .perNotePitchBend(channel: channel, note: note, value: .init(midi2: data2))
    case .noteOff:
      return .noteOff(channel: channel, note: note, velocity: .init(midi2: data2.word0),
                      attribute: .init(type: data1.byte3, data: data2.word1))
    case .noteOn:
      return .noteOn(channel: channel, note: note, velocity: .init(midi2: data2.word0),
                     attribute: .init(type: data1.byte3, data: data2.word1))
    case .polyphonicKeyPressure:
      return .polyphonicKeyPressure(channel: channel, note: note, pressure: value)
    case .controlChange:
      return .controlChange(channel: channel, controller: note, value: value)
    case .programChange:
      // Word 2 layout: [program][reserved][bank MSB][bank LSB] with 7-bit values. Bit 0 of byte3 of word 1 is the
      // "bank valid" flag.
      let bank: UInt14? = data1.byte3[0]
      ? UInt14(msb: .init(truncatingIfNeeded: data2.byte2), lsb: .init(truncatingIfNeeded: data2.byte3))
      : nil
      return .programChange(channel: channel, program: .init(truncatingIfNeeded: data2.byte0), bank: bank)
    case .channelPressure:
      return .channelPressure(channel: channel, pressure: value)
    case .pitchBendChange:
      return .pitchBend(channel: channel, value: .init(midi2: data2))
    case .perNoteManagement:
      return .perNoteManagement(channel: channel, note: note, detach: data1.byte3[1], reset: data1.byte3[0])
    case nil:
      log.error("invalid ChannelVoiceMessage - \(data1)")
      return nil
    }
  }

  /// - returns: the 14-bit value held in bytes 2 (LSB) and 3 (MSB) of a word
  private func midi1Word(_ value: UInt32) -> UInt14 {
    UInt14(msb: .init(truncatingIfNeeded: value.byte3), lsb: .init(truncatingIfNeeded: value.byte2))
  }
}
// swiftlint:enable cyclomatic_complexity

private let log: Logger = .init(category: "MIDI2Parser")
