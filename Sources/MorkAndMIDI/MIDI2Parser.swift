// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI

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

  private let midi: MIDI

  init(midi: MIDI) {
    self.midi = midi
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
      case .data64bit: log.debug("skipping data64bit messages")
      case .midi2ChannelVoice:
        if let receiver = acceptsChannelMessage(word0) {
          let word1 = words[words.index(after: index)]
          dispatchMIDI2Message(receiver: receiver, source: source, data1: word0, data2: word1)
        }
      case .data128bit: log.debug("skipping data128bit messages")
      }
    }
  }
}

private extension MIDI2Parser {
  func toMidi1Word(value: UInt32) -> UInt16 { UInt16(value.byte3) << 7 + UInt16(value.byte2) }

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
