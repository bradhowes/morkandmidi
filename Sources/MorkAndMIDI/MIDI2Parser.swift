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

  private let midi: MIDI

  /// SysEx collection state, one per group. There is one parser per connection, and CoreMIDI delivers a connection's
  /// packets serially, so the lock is never contended -- it exists to satisfy `Sendable`. The buffers are moved out of
  /// the lock while a packet is processed, so the lock is never held while calling the receiver.
  private let sysExBuffers: OSAllocatedUnfairLock<[SysExBuffer]>

  /// SysEx8 collection state. Handled the same way as `sysExBuffers`.
  private let sysEx8Pool: OSAllocatedUnfairLock<SysEx8Pool>

  init(midi: MIDI) {
    self.midi = midi
    // Allocate a SysEx buffer for each group up front so that collecting a payload does not allocate on CoreMIDI's
    // thread. UMP allows SysEx messages on different groups to be interleaved.
    let maxSize = midi.maxSysExSize
    self.sysExBuffers = .init(initialState: (0..<16).map { _ in SysExBuffer.allocate(maxSize: maxSize) })
    // Likewise for SysEx8 payloads, but from a fixed pool since there may be up to 256 interleaved payloads per group.
    self.sysEx8Pool = .init(initialState: .allocate(poolSize: midi.maxSysEx8PoolSize, maxBufferSize: maxSize))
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

public extension MIDI2Parser {

  /**
   Extract MIDI messages from the words of a Universal MIDI Packet and dispatch them to the receiver

   - parameter source: the unique ID of the MIDI endpoint that sent the messages
   - parameter words: the 32-bit words of the UMP event packet
   */
  func parse(source: MIDIUniqueID, words: MIDIEventPacket.WordCollection) {
    let context = midi.receiveContext
    let receiver = context.receiver
    let receiverGroup = receiver == nil ? neverChannelGroupFilter : context.groupFilter
    let receiverChannel = receiver == nil ? neverChannelGroupFilter : context.channelFilter

    /// - returns: true if the group of the message passes the group filter
    func acceptsGroup(_ word: UInt32) -> Bool {
      receiverGroup == allChannelGroupFilter || receiverGroup == Int(word.byte0.lowNibble)
    }

    /// Records the group/channel seen from the source, and returns the receiver if the message passes both the group
    /// and channel filters. Only use for channel voice messages (MT 2 and MT 4) where byte 1 holds the channel.
    func acceptsChannelMessage(_ word: UInt32) -> Receiver? {
      let messageGroup = Int(word.byte0.lowNibble)
      let messageChannel = Int(word.byte1.lowNibble)
      midi.updateEndpointInfo(uniqueId: source, group: messageGroup, channel: messageChannel)
      return (acceptsGroup(word) &&
              (receiverChannel == allChannelGroupFilter || receiverChannel == messageChannel)) ? receiver : nil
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
        if let receiver, acceptsGroup(word0) {
          dispatchSystemCommandAndRealTime(receiver: receiver, source: source, data: word0)
        }
      case .midi1ChannelVoice:
        if let receiver = acceptsChannelMessage(word0) {
          dispatchMIDI1Message(receiver: receiver, source: source, data: word0)
        }
      case .data64bit:
        // SysEx payloads are collected even without a receiver (or if filtered out) so that the SysEx state stays
        // consistent if the receiver or filter changes in the middle of a SysEx message.
        let word1 = words[words.index(after: index)]
        let group = Int(word0.byte0.lowNibble)
        processSysEx7(source: source, data1: word0, data2: word1, buffer: &sysExBuffers[group],
                      receiver: acceptsGroup(word0) ? receiver : nil)
      case .midi2ChannelVoice:
        if let receiver = acceptsChannelMessage(word0) {
          let word1 = words[words.index(after: index)]
          dispatchMIDI2Message(receiver: receiver, source: source, data1: word0, data2: word1)
        }
      case .data128bit:
        // Like SysEx7 payloads, SysEx8 payloads are collected even without a receiver (or if filtered out).
        let word1 = words[words.index(index, offsetBy: 1)]
        let word2 = words[words.index(index, offsetBy: 2)]
        let word3 = words[words.index(index, offsetBy: 3)]
        processSysEx8(source: source, words: (word0, word1, word2, word3), pool: &sysEx8Pool,
                      receiver: acceptsGroup(word0) ? receiver : nil)
      }
    }
  }
}

private extension MIDI2Parser {
  func toMidi1Word(value: UInt32) -> UInt16 { UInt16(value.byte3) << 7 + UInt16(value.byte2) }

  // swiftlint:disable function_body_length

  /**
   Process a Data 128-bit (MT 5) message. SysEx8 messages carry a stream ID and up to 13 bytes of an 8-bit SysEx
   payload. As with SysEx7, a payload arrives either in a single "complete" message, or as a "start" message followed by
   zero or more "continue" messages and an "end" message. Payloads are identified by their group and stream ID, and
   each is collected in a buffer from a fixed pool. When the payload is complete, it is sent to the receiver unless it
   is invalid (larger than `MIDI.maxSysExSize` bytes, or containing a message with an invalid byte count), in which
   case it is dropped. A payload that starts when all buffers of the pool are in use is dropped.

   Mixed Data Set messages are not supported and are skipped.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter words: the four words of the message
   - parameter pool: the pool of SysEx8 buffers
   - parameter receiver: the receiver to deliver a complete payload to, or nil if there is none or the group is
   filtered out
   */
  func processSysEx8(source: MIDIUniqueID, words: (UInt32, UInt32, UInt32, UInt32), pool: inout SysEx8Pool,
                     receiver: Receiver?) {
    let group = words.0.byte0.lowNibble
    // The byte count includes the stream ID
    let byteCount = Int(words.0.byte1.lowNibble)
    let stream = words.0.byte2
    let key = SysEx8Pool.Key(group: group, stream: stream)

    guard let status = SysEx8Status(rawValue: words.0.byte1.highNibble) else {
      log.error("invalid SysEx8 status - \(words.0)")
      return
    }

    let slot: Int
    switch status {
    case .mixedDataSetHeader, .mixedDataSetPayload:
      log.debug("skipping Mixed Data Set message")
      return
    case .complete, .start:
      guard let claimed = pool.claim(key) else {
        log.info("dropping SysEx8 payload on group \(group) stream \(stream) -- all \(pool.size) buffers in use")
        return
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
        return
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

    guard status == .complete || status == .end else { return }

    if pool.buffers[slot].invalid {
      log.info("dropping invalid SysEx8 payload on group \(group) stream \(stream)")
    } else {
      log.debug("SysEx8 - \(pool.buffers[slot].bytes.count) bytes on group \(group) stream \(stream)")
      receiver?.systemExclusive8(source: source, data: pool.buffers[slot].bytes, streamId: stream, group: group)
    }
    pool.release(slot)
  }

  // swiftlint:enable function_body_length

  /**
   Process a Data 64-bit (MT 3) message that carries up to 6 bytes of a 7-bit SysEx payload. A payload arrives either in
   a single "complete" message, or as a "start" message followed by zero or more "continue" messages and an "end"
   message. When the payload is complete, it is sent to the receiver unless it is invalid (larger than
   `MIDI.maxSysExSize` bytes, or containing a message with an invalid byte count), in which case it is dropped.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter data1: the first word of the message
   - parameter data2: the second word of the message
   - parameter buffer: the SysEx buffer for the message's group
   - parameter receiver: the receiver to deliver a complete payload to, or nil if there is none or the group is
   filtered out
   */
  func processSysEx7(source: MIDIUniqueID, data1: UInt32, data2: UInt32, buffer: inout SysExBuffer,
                     receiver: Receiver?) {
    let group = data1.byte0.lowNibble
    let byteCount = Int(data1.byte1.lowNibble)
    guard let status = SysEx7Status(rawValue: data1.byte1.highNibble) else {
      log.error("invalid SysEx7 status - \(data1)")
      return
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
        return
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

    guard status == .complete || status == .end else { return }

    if buffer.invalid {
      log.info("dropping invalid SysEx payload on group \(group)")
    } else {
      log.debug("SysEx - \(buffer.bytes.count) bytes on group \(group)")
      receiver?.systemExclusive(source: source, data: buffer.bytes, group: group)
    }
    buffer.finish()
  }

  func dispatchSystemCommandAndRealTime(receiver: Receiver, source: MIDIUniqueID, data: UInt32) {
    let group = data.byte0.lowNibble
    switch SystemCommonAndRealTimeMessage.from(word: data) {
    case .timeCodeQuarterFrame: receiver.timeCodeQuarterFrame(source: source, value: data.byte2, group: group)
    case .songPositionPointer: receiver.songPositionPointer(source: source, value: toMidi1Word(value: data),
                                                            group: group)
    case .songSelect: receiver.songSelect(source: source, value: data.byte2, group: group)
    case .tuneRequest: receiver.tuneRequest(source: source, group: group)
    case .timingClock: receiver.timingClock(source: source, group: group)
    case .startCurrentSequence: receiver.startCurrentSequence(source: source, group: group)
    case .continueCurrentSequence: receiver.continueCurrentSequence(source: source, group: group)
    case .stopCurrentSequence: receiver.stopCurrentSequence(source: source, group: group)
    case .activeSensing: receiver.activeSensing(source: source, group: group)
    case .reset: receiver.systemReset(source: source, group: group)
    case nil: log.error("invalid SystemCommonAndRealTimeMessage - \(data)")
    }
  }

  func dispatchMIDI1Message(receiver: Receiver, source: MIDIUniqueID, data: UInt32) {
    let group = data.byte0.lowNibble
    let channel = ChannelVoiceMessage.channel(word: data)
    switch ChannelVoiceMessage.from(word: data) {
    case .noteOff:
      receiver.noteOff(source: source, note: data.byte2, velocity: data.byte3, group: group, channel: channel)
    case .noteOn:
      receiver.noteOn(source: source, note: data.byte2, velocity: data.byte3, group: group, channel: channel)
    case .polyphonicKeyPressure:
      receiver.polyphonicKeyPressure(source: source, note: data.byte2, pressure: data.byte3, group: group,
                                     channel: channel)
    case .controlChange:
      receiver.controlChange(source: source, controller: data.byte2, value: data.byte3, group: group,
                             channel: channel)
    case .programChange:
      receiver.programChange(source: source, program: data.byte2, group: group, channel: channel)
    case .channelPressure:
      receiver.channelPressure(source: source, pressure: data.byte2, group: group, channel: channel)
    case .pitchBendChange:
      receiver.pitchBendChange(source: source, value: toMidi1Word(value: data), group: group, channel: channel)
    default: log.debug("ignoring MIDI 2.0-only or invalid status in MIDI 1.0 channel voice message - \(data)")
    }
  }

  func dispatchMIDI2Message(receiver: Receiver, source: MIDIUniqueID, data1: UInt32, data2: UInt32) {
    func toInt32(value: UInt32) -> Int32 { .init(bitPattern: value) }
    let group = data1.byte0.lowNibble
    let channel = ChannelVoiceMessage.channel(word: data1)
    // For (N)RPN messages, byte2 holds the 7-bit bank and byte3 holds the 7-bit index.
    let bank = data1.byte2 & 0x7F
    let index = data1.byte3 & 0x7F
    switch ChannelVoiceMessage.from(word: data1) {
    case .registeredPerNoteControllerChange:
      receiver.registeredPerNoteControllerChange(source: source, note: data1.byte2, controller: data1.byte3,
                                                 value: data2, group: group, channel: channel)
    case .assignablePerNoteControllerChange:
      receiver.assignablePerNoteControllerChange(source: source, note: data1.byte2, controller: data1.byte3,
                                                 value: data2, group: group, channel: channel)
    case .registeredControllerChange:
      receiver.registeredControllerChange(source: source, bank: bank, index: index, value: data2, group: group,
                                          channel: channel)
    case .assignableControllerChange:
      receiver.assignableControllerChange(source: source, bank: bank, index: index, value: data2, group: group,
                                          channel: channel)
    case .relativeRegisteredControllerChange:
      receiver.relativeRegisteredControllerChange(source: source, bank: bank, index: index,
                                                  value: toInt32(value: data2), group: group, channel: channel)
    case .relativeAssignableControllerChange:
      receiver.relativeAssignableControllerChange(source: source, bank: bank, index: index,
                                                  value: toInt32(value: data2), group: group, channel: channel)
    case .perNotePitchBendChange:
      receiver.perNotePitchBendChange(source: source, note: data1.byte2, value: data2, group: group,
                                      channel: channel)
    case .noteOff:
      receiver.noteOff2(source: source, note: data1.byte2, velocity: data2.word0, group: group, channel: channel,
                        attributeType: data1.byte3, attributeData: data2.word1)
    case .noteOn:
      receiver.noteOn2(source: source, note: data1.byte2, velocity: data2.word0, group: group, channel: channel,
                       attributeType: data1.byte3, attributeData: data2.word1)
    case .polyphonicKeyPressure:
      receiver.polyphonicKeyPressure2(source: source, note: data1.byte2, pressure: data2, group: group,
                                      channel: channel)
    case .controlChange:
      receiver.controlChange2(source: source, controller: data1.byte2, value: data2, group: group, channel: channel)
    case .programChange:
      // Word 2 layout: [program][reserved][bank MSB][bank LSB] with 7-bit values. Bit 0 of byte3 of word 1 is the
      // "bank valid" flag.
      let program = data2.byte0 & 0x7F
      let bank: UInt16? = data1.byte3[0] ? UInt16(data2.byte2 & 0x7F) << 7 | UInt16(data2.byte3 & 0x7F) : nil
      receiver.programChange2(source: source, program: program, bank: bank, group: group, channel: channel)
    case .channelPressure:
      receiver.channelPressure2(source: source, pressure: data2, group: group, channel: channel)
    case .pitchBendChange:
      receiver.pitchBendChange2(source: source, value: data2, group: group, channel: channel)
    case .perNoteManagement:
      receiver.perNoteManagement(source: source, note: data1.byte2, detach: data1.byte3[1], reset: data1.byte3[0],
                                 group: group, channel: channel)
    case nil: log.error("invalid ChannelVoiceMessage - \(data1)")
    }
  }
}
// swiftlint:enable cyclomatic_complexity

private let log: Logger = .init(category: "MIDI2Parser")
