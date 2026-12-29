// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import Testing
@testable import MorkAndMIDI

/// Parser tests feed words straight to the parser, so the `MIDI` instance is never started and CoreMIDI is not used.
/// That lets these tests run in parallel, outside of `CoreMIDITests`.
struct MIDI2ParserTests {

  let uniqueId: MIDIUniqueID = 987_654
  let recorder = EventRecorder()
  var midi: MIDI
  var parser: MIDI2Parser
  let packetBuilder = MIDIEventPacket.Builder(maximumNumberMIDIWords: 64)
  let sourceUniqueId: MIDIUniqueID = 10101

  init() {
    midi = MIDI(configuration: .init(clientName: "MIDI2ParserTests", uniqueId: uniqueId, midiProto: .v2_0))
    recorder.attach(to: midi)
    parser = .init(midi: midi)
    packetBuilder.timeStamp = 0
  }

  @Test func `Universal message type`() {
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x01_23_45_67)) == .utility)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x11_23_45_67)) == .systemCommonAndRealTime)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x21_23_45_67)) == .midi1ChannelVoice)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x31_23_45_67)) == .data64bit)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x41_23_45_67)) == .midi2ChannelVoice)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x51_23_45_67)) == .data128bit)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x61_23_45_67)) == nil)
  }

  @Test func `Universal message type word count`() {
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x01_23_45_67))?.wordCount == 1)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x11_23_45_67))?.wordCount == 1)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x21_23_45_67))?.wordCount == 1)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x31_23_45_67))?.wordCount == 2)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x41_23_45_67))?.wordCount == 2)
    #expect(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x51_23_45_67))?.wordCount == 4)
  }

  @Test func `Channel voice message`() {
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_03_45_67)) == .registeredPerNoteControllerChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_13_45_67)) == .assignablePerNoteControllerChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_23_45_67)) == .registeredControllerChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_33_45_67)) == .assignableControllerChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_43_45_67)) == .relativeRegisteredControllerChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_53_45_67)) == .relativeAssignableControllerChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_63_45_67)) == .perNotePitchBendChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_73_45_67)) == nil)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_83_45_67)) == .noteOff)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_93_45_67)) == .noteOn)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_A3_45_67)) == .polyphonicKeyPressure)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_B3_45_67)) == .controlChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_C3_45_67)) == .programChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_D3_45_67)) == .channelPressure)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_E3_45_67)) == .pitchBendChange)
    #expect(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_F3_45_67)) == .perNoteManagement)
  }

  @Test func `System common and real-time message`() {
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F0_45_67)) == nil)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F1_45_67)) == .timeCodeQuarterFrame)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F2_45_67)) == .songPositionPointer)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F3_45_67)) == .songSelect)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F4_45_67)) == nil)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F5_45_67)) == nil)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F6_45_67)) == .tuneRequest)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F7_45_67)) == nil)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F8_45_67)) == .timingClock)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F9_45_67)) == nil)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FA_45_67)) == .startCurrentSequence)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FB_45_67)) == .continueCurrentSequence)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FC_45_67)) == .stopCurrentSequence)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FD_45_67)) == nil)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FE_45_67)) == .activeSensing)
    #expect(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FF_45_67)) == .reset)
  }

  @Test func `Parser ignores unsupported message types`() {
    packetBuilder.append(UInt32(0x01_23_45_67))
    packetBuilder.append(UInt32(0x11_23_45_67))
    packetBuilder.append(UInt32(0x21_00_01_02))
    packetBuilder.append(UInt32(0x21_10_01_02))
    packetBuilder.append(UInt32(0x21_20_01_02))
    packetBuilder.append(UInt32(0x21_30_01_02))
    packetBuilder.append(UInt32(0x21_40_01_02))
    packetBuilder.append(UInt32(0x21_50_01_02))
    packetBuilder.append(UInt32(0x21_63_45_67), UInt32(0x00))
    packetBuilder.append(UInt32(0x21_71_01_02))
    packetBuilder.append(UInt32(0x21_81_01_02))
    packetBuilder.append(UInt32(0x21_F1_01_02))
    packetBuilder.append(UInt32(0x31_23_45_67))
    packetBuilder.append(UInt32(0x41_23_45_67))
    packetBuilder.append(UInt32(0x41_71_01_02), UInt32(0x00))
    packetBuilder.append(UInt32(0x51_23_45_67), UInt32(0x00), UInt32(0x00), UInt32(0x00))
    packetBuilder.append(UInt32(0x61_81_01_02))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOff1(1, 1, 2)])
  }

  @Test func `Parsing MIDI 1 channel voice messages`() {
    packetBuilder.append(UInt32(0x21_81_01_02))
    packetBuilder.append(UInt32(0x21_92_03_04))
    packetBuilder.append(UInt32(0x21_A3_05_06))
    packetBuilder.append(UInt32(0x21_B4_07_08))
    packetBuilder.append(UInt32(0x21_C5_09_0A))
    packetBuilder.append(UInt32(0x21_D6_0B_0C))
    packetBuilder.append(UInt32(0x21_E7_0D_0E))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    let expected: [MIDIMessage] = [
      .noteOff1(1, 1, 2),
      .noteOn1(2, 3, 4),
      .polyPressure1(3, 5, 6),
      .controlChange1(4, 7, 8),
      .programChange1(5, 9),
      .channelPressure1(6, 11),
      .pitchBend1(7, 1805)
    ]
    #expect(recorder.messages == expected)
  }

  @Test func `MIDI 1 note on with zero velocity is note off`() {
    packetBuilder.append(UInt32(0x22_93_3C_00))
    packetBuilder.append(UInt32(0x22_93_3C_01))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOff1(3, 60, 0), .noteOn1(3, 60, 1)])
  }

  @Test func `MIDI 2 note on with zero velocity is note on`() {
    packetBuilder.append(UInt32(0x42_93_3C_00), UInt32(0x00_00_00_00))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOn2(3, 60, 0)])
    if case let .noteOn(_, _, velocity, _) = recorder.messages.first {
      #expect(velocity.midi1NoteOn == 1)
    }
  }

  @Test func `Source, timestamp, and group are reported`() {
    packetBuilder.timeStamp = 987_654_321
    packetBuilder.append(UInt32(0x2A_93_3C_40))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: pointer.pointee.timeStamp, words: pointer.words())
    }
    #expect(recorder.events == [
      MIDIEvent(source: .init(uniqueID: 456), timestamp: 987_654_321, group: 10, message: .noteOn1(3, 60, 64))
    ])
  }

  @Test func `Parser ignores message if group mismatch`() {
    midi.groupFilter = 1
    packetBuilder.append(UInt32(0x21_81_01_02))
    packetBuilder.append(UInt32(0x11_92_01_02))
    packetBuilder.append(UInt32(0x22_81_01_02))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOff1(1, 1, 2)])
  }

  @Test func `Parser ignores message if channel mismatch`() {
    midi.channelFilter = 1
    packetBuilder.append(UInt32(0x21_81_01_02))
    packetBuilder.append(UInt32(0x21_92_01_02))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOff1(1, 1, 2)])
  }

  @Test func `Clearing filters accepts all messages`() {
    midi.channelFilter = 1
    midi.groupFilter = 1
    midi.channelFilter = nil
    midi.groupFilter = nil
    packetBuilder.append(UInt32(0x21_81_01_02))
    packetBuilder.append(UInt32(0x22_92_01_02))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOff1(1, 1, 2), .noteOn1(2, 1, 2)])
  }

  @Test func `Parsing MIDI 1 system messages`() {
    packetBuilder.append(UInt32(0x10_F1_01_02))
    packetBuilder.append(UInt32(0x10_F2_03_04))
    packetBuilder.append(UInt32(0x10_F3_05_06))
    packetBuilder.append(UInt32(0x10_F6_07_08))
    packetBuilder.append(UInt32(0x10_F8_09_0A))
    packetBuilder.append(UInt32(0x10_FA_0B_0C))
    packetBuilder.append(UInt32(0x10_FB_0D_0E))
    packetBuilder.append(UInt32(0x10_FC_0F_10))
    packetBuilder.append(UInt32(0x10_FD_13_14)) // Invalid
    packetBuilder.append(UInt32(0x10_FE_11_12))
    packetBuilder.append(UInt32(0x10_FF_13_14))

    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    let expected: [MIDIMessage] = [
      .timeCodeQuarterFrame(value: 1),
      .songPositionPointer(beats: 515),
      .songSelect(song: 5),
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

  @Test func `Parsing MIDI 2 channel voice messages`() {
    packetBuilder.append(UInt32(0x41_81_01_02), UInt32(0x12_34_56_78))
    packetBuilder.append(UInt32(0x41_92_03_04), UInt32(0x23_45_67_89))
    packetBuilder.append(UInt32(0x41_A3_04_FF), UInt32(0xFF_FF_FF_FF))
    packetBuilder.append(UInt32(0x41_B4_05_08), UInt32(0x12_34_56_78))
    packetBuilder.append(UInt32(0x41_C5_09_FF), UInt32(0xFF_FF_FF_FF))
    packetBuilder.append(UInt32(0x41_C5_01_00), UInt32(0xFF_FF_FF_FF))
    packetBuilder.append(UInt32(0x41_D6_0B_0C), UInt32(0x12_34_56_78))
    packetBuilder.append(UInt32(0x41_E7_0D_0E), UInt32(0x00_00_00_07))

    packetBuilder.append(UInt32(0x41_08_0D_0E), UInt32(0x00_00_00_07))
    packetBuilder.append(UInt32(0x41_18_0D_0E), UInt32(0x00_00_00_07))
    packetBuilder.append(UInt32(0x41_28_0D_0E), UInt32(0x00_00_00_07))
    packetBuilder.append(UInt32(0x41_38_0D_0E), UInt32(0x00_00_00_07))
    packetBuilder.append(UInt32(0x41_48_0D_0E), UInt32(0x00_00_00_07))
    packetBuilder.append(UInt32(0x41_58_0D_0E), UInt32(0xFF_12_34_07))

    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }

    let expected: [MIDIMessage] = [
      .noteOff2(1, 1, 0x1234, 2, 0x5678),
      .noteOn2(2, 3, 0x2345, 4, 0x6789),
      .polyphonicKeyPressure(channel: 3, note: 4, pressure: .init(midi2: 0xFFFF_FFFF)),
      .controlChange(channel: 4, controller: 5, value: .init(midi2: 0x1234_5678)),
      .programChange(channel: 5, program: 127, bank: 16383),
      .programChange(channel: 5, program: 127, bank: nil),
      .channelPressure(channel: 6, pressure: .init(midi2: 0x1234_5678)),
      .pitchBend(channel: 7, value: .init(midi2: 7)),

      .registeredPerNoteController(channel: 8, note: 13, controller: 14, value: .init(midi2: 7)),
      .assignablePerNoteController(channel: 8, note: 13, controller: 14, value: .init(midi2: 7)),
      .registeredController(channel: 8, bank: 13, index: 14, value: .init(midi2: 7)),
      .assignableController(channel: 8, bank: 13, index: 14, value: .init(midi2: 7)),
      .relativeRegisteredController(channel: 8, bank: 13, index: 14, delta: 7),
      .relativeAssignableController(channel: 8, bank: 13, index: 14, delta: -15584249)
    ]
    #expect(recorder.messages == expected)
  }

  @Test func `Per-note management`() {
    packetBuilder.append(UInt32(0x41_F0_11_32), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_12_33), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_13_34), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_14_35), UInt32(0x56_78_9A_BC))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    let expected: [MIDIMessage] = [
      .perNoteManagement(channel: 0, note: 17, detach: true, reset: false),
      .perNoteManagement(channel: 0, note: 18, detach: true, reset: true),
      .perNoteManagement(channel: 0, note: 19, detach: false, reset: false),
      .perNoteManagement(channel: 0, note: 20, detach: false, reset: true)
    ]
    #expect(recorder.messages == expected)
  }

  @Test func `Parser without consumers`() {
    midi.onEvent = nil
    packetBuilder.append(UInt32(0x41_F0_11_32), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_12_33), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_13_34), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_14_35), UInt32(0x56_78_9A_BC))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages.isEmpty)
  }

  @Test func `Parser ignores unknown universal message type`() {
    packetBuilder.append(UInt32(0xF1_F0_11_32), UInt32(0x56_78_9A_BC))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages.isEmpty)
  }

  @Test(arguments: zip(0..<16, [1, 1, 1, 2, 2, 4, 1, 1, 2, 2, 2, 3, 3, 4, 3, 4]))
  func `Word count for all message types`(messageType: Int, count: Int) {
    #expect(MIDI2Parser.UniversalMessageType.wordCount(forMessageType: UInt8(messageType)) == count)
  }

  @Test func `Parser skips reserved and unsupported message types`() {
    // Each unsupported message is followed by a MIDI 1 note on; all of the note ons must be delivered.
    let noteOn = UInt32(0x20_90_3C_40)
    packetBuilder.append(UInt32(0x60_00_00_00))
    packetBuilder.append(noteOn)
    packetBuilder.append(UInt32(0x80_00_00_00), UInt32(0x00))
    packetBuilder.append(noteOn)
    packetBuilder.append(UInt32(0xB0_00_00_00), UInt32(0x00), UInt32(0x00))
    packetBuilder.append(noteOn)
    packetBuilder.append(UInt32(0xD0_00_00_00), UInt32(0x00), UInt32(0x00), UInt32(0x00))
    packetBuilder.append(noteOn)
    packetBuilder.append(UInt32(0xE0_00_00_00), UInt32(0x00), UInt32(0x00))
    packetBuilder.append(noteOn)
    packetBuilder.append(UInt32(0xF0_00_00_00), UInt32(0x00), UInt32(0x00), UInt32(0x00))
    packetBuilder.append(noteOn)
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == Array(repeating: .noteOn1(0, 60, 64), count: 6))
  }

  @Test func `Parser handles truncated MIDI 2 message`() {
    packetBuilder.append(UInt32(0x21_81_01_02))
    // MIDI 2 note on is 64 bits but only one word is present
    packetBuilder.append(UInt32(0x41_92_03_04))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOff1(1, 1, 2)])
  }

  @Test func `Parser handles truncated data message`() {
    packetBuilder.append(UInt32(0x21_81_01_02))
    // 128-bit data message with only 3 words present
    packetBuilder.append(UInt32(0x50_00_00_00), UInt32(0x00), UInt32(0x00))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOff1(1, 1, 2)])
  }

  @Test func `Program change bank is 14 bits`() {
    // Bank valid: program 5, bank MSB 1, bank LSB 2 => bank 130
    packetBuilder.append(UInt32(0x40_C3_00_01), UInt32(0x05_00_01_02))
    // Bank valid: program 0, bank MSB 1, bank LSB 0 => bank 128
    packetBuilder.append(UInt32(0x40_C3_00_01), UInt32(0x00_00_01_00))
    // Bank not valid: bank bytes are ignored
    packetBuilder.append(UInt32(0x40_C3_00_00), UInt32(0x07_00_01_02))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    let expected: [MIDIMessage] = [
      .programChange(channel: 3, program: 5, bank: 130),
      .programChange(channel: 3, program: 0, bank: 128),
      .programChange(channel: 3, program: 7, bank: nil)
    ]
    #expect(recorder.messages == expected)
  }

  @Test func `Controller bank and index`() {
    packetBuilder.append(UInt32(0x40_23_01_02), UInt32(0x80_00_00_00))
    packetBuilder.append(UInt32(0x40_34_7F_00), UInt32(0x00_00_00_01))
    packetBuilder.append(UInt32(0x40_45_00_7F), UInt32(0xFF_FF_FF_FF))
    packetBuilder.append(UInt32(0x40_56_03_04), UInt32(0x00_00_00_10))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    let expected: [MIDIMessage] = [
      .registeredController(channel: 3, bank: 1, index: 2, value: .init(midi2: 0x8000_0000)),
      .assignableController(channel: 4, bank: 127, index: 0, value: .init(midi2: 1)),
      .relativeRegisteredController(channel: 5, bank: 0, index: 127, delta: -1),
      .relativeAssignableController(channel: 6, bank: 3, index: 4, delta: 16)
    ]
    #expect(recorder.messages == expected)
  }

  @Test func `Per-note messages report channel`() {
    packetBuilder.append(UInt32(0x40_0A_3C_07), UInt32(0x00_00_00_01))
    packetBuilder.append(UInt32(0x40_1B_3D_08), UInt32(0x00_00_00_02))
    packetBuilder.append(UInt32(0x40_6C_3E_00), UInt32(0x80_00_00_00))
    packetBuilder.append(UInt32(0x40_FD_3F_03), UInt32(0x00))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    let expected: [MIDIMessage] = [
      .registeredPerNoteController(channel: 10, note: 60, controller: 7, value: .init(midi2: 1)),
      .assignablePerNoteController(channel: 11, note: 61, controller: 8, value: .init(midi2: 2)),
      .perNotePitchBend(channel: 12, note: 62, value: .center),
      .perNoteManagement(channel: 13, note: 63, detach: true, reset: true)
    ]
    #expect(recorder.messages == expected)
  }

  @Test func `Channel filter applies to per-note pitch bend`() {
    midi.channelFilter = 2
    packetBuilder.append(UInt32(0x40_61_3C_00), UInt32(0x80_00_00_00))
    packetBuilder.append(UInt32(0x40_62_3C_00), UInt32(0x80_00_00_01))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.perNotePitchBend(channel: 2, note: 60, value: .init(midi2: 0x8000_0001))])
  }

  @Test func `Group is reported`() {
    packetBuilder.append(UInt32(0x23_90_3C_40))                         // MIDI 1 note on, group 3
    packetBuilder.append(UInt32(0x45_90_3C_00), UInt32(0x80_00_00_00))  // MIDI 2 note on, group 5
    packetBuilder.append(UInt32(0x17_F8_00_00))                         // timing clock, group 7
    packetBuilder.append(UInt32(0x4F_C0_00_00), UInt32(0x01_00_00_00))  // MIDI 2 program change, group 15
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOn1(0, 60, 64), .noteOn2(0, 60, 0x8000), .timingClock,
                                  .programChange(channel: 0, program: 1, bank: nil)])
    #expect(recorder.groups == [3, 5, 7, 15])
  }

  @Test func `Group filter applies to system messages`() {
    midi.groupFilter = 2
    packetBuilder.append(UInt32(0x11_F8_00_00))
    packetBuilder.append(UInt32(0x12_F8_00_00))
    packetBuilder.append(UInt32(0x13_FA_00_00))
    packetBuilder.append(UInt32(0x12_F2_03_04))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.timingClock, .songPositionPointer(beats: 515)])
    #expect(recorder.groups == [2, 2])
  }

  @Test func `System messages ignore channel filter`() {
    midi.channelFilter = 5
    packetBuilder.append(UInt32(0x10_F8_00_00))
    packetBuilder.append(UInt32(0x20_93_3C_40))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.timingClock])
  }

  @Test func `System messages do not update endpoint info`() {
    let source: MIDIUniqueID = 789
    packetBuilder.append(UInt32(0x21_93_3C_40))   // group 1, channel 3
    packetBuilder.append(UInt32(0x14_F8_00_00))   // timing clock on group 4 -- low nibble of status is 8
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: source, timestamp: 0, words: pointer.words())
    }
    #expect(recorder.messages == [.noteOn1(3, 60, 64), .timingClock])
    #expect(midi.groups[source] == 1)
    #expect(midi.channels[source] == 3)
  }

  // MARK: - SysEx7 (MT 3)

  /// Encode one SysEx7 message
  func sysEx7(group: UInt8 = 0, status: UInt8, count: UInt8? = nil, _ bytes: [UInt8]) -> [UInt32] {
    let padded = bytes + [UInt8](repeating: 0, count: 6 - bytes.count)
    let numBytes = count ?? UInt8(bytes.count)
    let word0 = UInt32(0x30 | group) << 24 | UInt32(status << 4 | numBytes) << 16 | UInt32(padded[0]) << 8 |
      UInt32(padded[1])
    let word1 = UInt32(padded[2]) << 24 | UInt32(padded[3]) << 16 | UInt32(padded[4]) << 8 | UInt32(padded[5])
    return [word0, word1]
  }

  /// Encode a SysEx payload as a sequence of SysEx7 messages
  func sysEx7(group: UInt8 = 0, payload: [UInt8]) -> [UInt32] {
    let chunks = stride(from: 0, to: max(payload.count, 1), by: 6).map {
      Array(payload[$0..<min($0 + 6, payload.count)])
    }
    if chunks.count == 1 {
      return sysEx7(group: group, status: 0, chunks[0])
    }
    return chunks.enumerated().flatMap { index, chunk in
      sysEx7(group: group, status: index == 0 ? 1 : (index == chunks.count - 1 ? 3 : 2), chunk)
    }
  }

  /// Send words to the parser, using as many packets as necessary (64 words maximum per packet)
  func send(_ words: [UInt32], source: MIDIUniqueID = 456) {
    for start in stride(from: 0, to: words.count, by: 64) {
      let builder = MIDIEventPacket.Builder(maximumNumberMIDIWords: 64)
      builder.timeStamp = 0
      for word in words[start..<min(start + 64, words.count)] {
        builder.append(word)
      }
      builder.withUnsafePointer { pointer in
        parser.parse(source: source, timestamp: 0, words: pointer.words())
      }
    }
  }

  @Test func `SysEx7 complete message`() {
    send(sysEx7(status: 0, [0x7E, 0x7F, 0x06, 0x01]))
    #expect(recorder.messages == [.systemExclusive(data: [0x7E, 0x7F, 0x06, 0x01])])
    #expect(recorder.sysExPayloads == [[0x7E, 0x7F, 0x06, 0x01]])
    #expect(recorder.groups == [0])
    #expect(!parser.isInSysEx(group: 0))
  }

  @Test func `SysEx7 empty complete message`() {
    send(sysEx7(status: 0, []))
    #expect(recorder.sysExPayloads == [[]])
  }

  @Test func `SysEx7 start continue end`() {
    send(sysEx7(status: 1, [1, 2, 3, 4, 5, 6]) +
         sysEx7(status: 2, [7, 8, 9, 10, 11, 12]) +
         sysEx7(status: 3, [13, 14, 15]))
    #expect(recorder.sysExPayloads == [Array(1...15)])
  }

  @Test func `SysEx7 spanning packets`() {
    send(sysEx7(status: 1, [1, 2, 3, 4, 5, 6]))
    #expect(parser.isInSysEx(group: 0))
    send(sysEx7(status: 2, [7, 8]))
    #expect(parser.isInSysEx(group: 0))
    send(sysEx7(status: 3, [9]))
    #expect(!parser.isInSysEx(group: 0))
    #expect(recorder.sysExPayloads == [Array(1...9)])
  }

  @Test func `SysEx7 with other messages interleaved`() {
    send(sysEx7(status: 1, [1, 2]) + [UInt32(0x20_90_3C_40), UInt32(0x10_F8_00_00)] + sysEx7(status: 3, [3]))
    #expect(recorder.messages == [.noteOn1(0, 60, 64), .timingClock, .systemExclusive(data: [1, 2, 3])])
    #expect(recorder.sysExPayloads == [[1, 2, 3]])
  }

  @Test func `SysEx7 groups are independent`() {
    send(sysEx7(group: 1, status: 1, [1, 2]) +
         sysEx7(group: 2, status: 1, [10, 20]) +
         sysEx7(group: 1, status: 3, [3]) +
         sysEx7(group: 2, status: 3, [30]))
    #expect(recorder.sysExPayloads == [[1, 2, 3], [10, 20, 30]])
    #expect(recorder.groups == [1, 2])
  }

  @Test func `SysEx7 continue and end without start are ignored`() {
    send(sysEx7(status: 2, [1, 2]) + sysEx7(status: 3, [3]))
    #expect(recorder.messages.isEmpty)
    #expect(!parser.isInSysEx(group: 0))
  }

  @Test func `SysEx7 start while active drops previous`() {
    send(sysEx7(status: 1, [1]) + sysEx7(status: 1, [2]) + sysEx7(status: 3, [3]))
    #expect(recorder.sysExPayloads == [[2, 3]])
  }

  @Test func `SysEx7 complete while active drops previous`() {
    send(sysEx7(status: 1, [1]) + sysEx7(status: 0, [2]))
    #expect(recorder.sysExPayloads == [[2]])
    #expect(!parser.isInSysEx(group: 0))
  }

  @Test func `SysEx7 invalid byte count drops payload`() {
    send(sysEx7(status: 1, [1, 2]) + sysEx7(status: 2, count: 7, [3, 4, 5, 6, 7, 8]) + sysEx7(status: 3, [9]))
    send(sysEx7(status: 0, count: 15, [1, 2, 3, 4, 5, 6]))
    #expect(recorder.messages.isEmpty)
    // Following payloads are unaffected
    send(sysEx7(status: 0, [1]))
    #expect(recorder.sysExPayloads == [[1]])
  }

  @Test func `SysEx7 invalid status is ignored`() {
    send(sysEx7(status: 4, [1, 2]))
    #expect(recorder.messages.isEmpty)
  }

  @Test func `SysEx7 payload of maximum size is delivered`() {
    let payload = (0..<midi.configuration.maxSysExSize).map { UInt8($0 & 0x7F) }
    send(sysEx7(payload: payload))
    #expect(recorder.sysExPayloads == [payload])
  }

  @Test mutating func `Max SysEx size is configurable`() {
    midi = MIDI(configuration: .init(clientName: "", uniqueId: uniqueId, midiProto: .v2_0, maxSysExSize: 4))
    recorder.attach(to: midi)
    parser = .init(midi: midi)
    send(sysEx7(payload: [1, 2, 3, 4]) + sysEx7(payload: [1, 2, 3, 4, 5]))
    #expect(recorder.sysExPayloads == [[1, 2, 3, 4]])
    send(sysEx8(stream: 1, payload: [5, 6, 7, 8]) + sysEx8(stream: 1, payload: [5, 6, 7, 8, 9]))
    #expect(recorder.sysEx8Payloads == [[5, 6, 7, 8]])
  }

  @Test func `SysEx7 oversized payload is dropped`() {
    let payload = [UInt8](repeating: 0x11, count: midi.configuration.maxSysExSize + 1)
    send(sysEx7(payload: payload) + [UInt32(0x20_90_3C_40)])
    #expect(recorder.messages == [.noteOn1(0, 60, 64)])
    #expect(!parser.isInSysEx(group: 0))
    // The next payload is delivered
    send(sysEx7(payload: [1, 2]))
    #expect(recorder.sysExPayloads == [[1, 2]])
  }

  @Test func `SysEx7 group filter`() {
    midi.groupFilter = 1
    send(sysEx7(group: 0, payload: [1]) + sysEx7(group: 1, payload: [2]))
    #expect(recorder.sysExPayloads == [[2]])
    #expect(recorder.groups == [1])
  }

  @Test func `SysEx7 ignores channel filter`() {
    midi.channelFilter = 5
    send(sysEx7(payload: [1]))
    #expect(recorder.sysExPayloads == [[1]])
  }

  @Test func `SysEx7 state is tracked without consumers`() {
    midi.onEvent = nil
    send(sysEx7(status: 1, [1, 2]))
    #expect(parser.isInSysEx(group: 0))
    recorder.attach(to: midi)
    send(sysEx7(status: 3, [3]))
    #expect(recorder.sysExPayloads == [[1, 2, 3]])
  }

  @Test func `SysEx7 does not update endpoint info`() {
    let source: MIDIUniqueID = 791
    send(sysEx7(group: 4, payload: [1, 2, 3]), source: source)
    #expect(midi.groups[source] == nil)
    #expect(midi.channels[source] == nil)
  }

  // MARK: - SysEx8 (MT 5)

  /// Encode one SysEx8 message. The byte count in the message includes the stream ID.
  func sysEx8(group: UInt8 = 0, stream: UInt8 = 0, status: UInt8, count: UInt8? = nil, _ bytes: [UInt8]) -> [UInt32] {
    let padded = bytes + [UInt8](repeating: 0, count: 13 - bytes.count)
    let numBytes = count ?? UInt8(bytes.count + 1)
    func word(_ offset: Int) -> UInt32 {
      UInt32(padded[offset]) << 24 | UInt32(padded[offset + 1]) << 16 | UInt32(padded[offset + 2]) << 8 |
        UInt32(padded[offset + 3])
    }
    let word0 = UInt32(0x50 | group) << 24 | UInt32(status << 4 | numBytes) << 16 | UInt32(stream) << 8 |
      UInt32(padded[0])
    return [word0, word(1), word(5), word(9)]
  }

  /// Encode a SysEx8 payload as a sequence of SysEx8 messages
  func sysEx8(group: UInt8 = 0, stream: UInt8 = 0, payload: [UInt8]) -> [UInt32] {
    let chunks = stride(from: 0, to: max(payload.count, 1), by: 13).map {
      Array(payload[$0..<min($0 + 13, payload.count)])
    }
    if chunks.count == 1 {
      return sysEx8(group: group, stream: stream, status: 0, chunks[0])
    }
    return chunks.enumerated().flatMap { index, chunk in
      sysEx8(group: group, stream: stream, status: index == 0 ? 1 : (index == chunks.count - 1 ? 3 : 2), chunk)
    }
  }

  @Test func `SysEx8 complete message`() {
    send(sysEx8(stream: 7, status: 0, [0x7E, 0x7F, 0x06, 0x01]))
    #expect(recorder.messages == [.systemExclusive8(streamID: 7, data: [0x7E, 0x7F, 0x06, 0x01])])
    #expect(recorder.sysEx8Payloads == [[0x7E, 0x7F, 0x06, 0x01]])
    #expect(recorder.groups == [0])
    #expect(!parser.isInSysEx8(group: 0, stream: 7))
  }

  @Test func `SysEx8 complete message sizes`() {
    let full = Array(UInt8(1)...UInt8(13))
    send(sysEx8(status: 0, []) + sysEx8(status: 0, [0x42]) + sysEx8(status: 0, full))
    #expect(recorder.sysEx8Payloads == [[], [0x42], full])
  }

  @Test func `SysEx8 passes eight bit data`() {
    let payload: [UInt8] = [0x00, 0x7F, 0x80, 0xAA, 0xFF, 0xF7, 0xF0]
    send(sysEx8(payload: payload))
    #expect(recorder.sysEx8Payloads == [payload])
  }

  @Test func `SysEx8 start continue end`() {
    send(sysEx8(status: 1, Array(1...13)) + sysEx8(status: 2, Array(14...26)) + sysEx8(status: 3, [27, 28]))
    #expect(recorder.sysEx8Payloads == [Array(1...28)])
  }

  @Test func `SysEx8 spanning packets`() {
    send(sysEx8(stream: 3, status: 1, [1, 2]))
    #expect(parser.isInSysEx8(group: 0, stream: 3))
    send(sysEx8(stream: 3, status: 2, [3]))
    #expect(parser.isInSysEx8(group: 0, stream: 3))
    send(sysEx8(stream: 3, status: 3, [4]))
    #expect(!parser.isInSysEx8(group: 0, stream: 3))
    #expect(recorder.sysEx8Payloads == [[1, 2, 3, 4]])
  }

  @Test func `SysEx8 interleaved streams`() {
    send(sysEx8(stream: 1, status: 1, [1]) +
         sysEx8(stream: 2, status: 1, [10]) +
         sysEx8(stream: 1, status: 2, [2]) +
         sysEx8(stream: 2, status: 3, [20]) +
         sysEx8(stream: 1, status: 3, [3]))
    #expect(recorder.messages == [.systemExclusive8(streamID: 2, data: [10, 20]),
                                  .systemExclusive8(streamID: 1, data: [1, 2, 3])])
    #expect(recorder.sysEx8Payloads == [[10, 20], [1, 2, 3]])
  }

  @Test func `SysEx8 same stream on different groups`() {
    send(sysEx8(group: 1, stream: 5, status: 1, [1]) +
         sysEx8(group: 2, stream: 5, status: 1, [10]) +
         sysEx8(group: 1, stream: 5, status: 3, [2]) +
         sysEx8(group: 2, stream: 5, status: 3, [20]))
    #expect(recorder.sysEx8Payloads == [[1, 2], [10, 20]])
    #expect(recorder.groups == [1, 2])
  }

  @Test func `SysEx7 and SysEx8 interleaved`() {
    send(sysEx7(status: 1, [1, 2]) +
         sysEx8(status: 1, [10, 20]) +
         [UInt32(0x20_90_3C_40)] +
         sysEx7(status: 3, [3]) +
         sysEx8(status: 3, [30]))
    #expect(recorder.messages == [.noteOn1(0, 60, 64), .systemExclusive(data: [1, 2, 3]),
                                  .systemExclusive8(streamID: 0, data: [10, 20, 30])])
    #expect(recorder.sysExPayloads == [[1, 2, 3]])
    #expect(recorder.sysEx8Payloads == [[10, 20, 30]])
  }

  @Test func `SysEx8 continue and end without start are ignored`() {
    send(sysEx8(status: 2, [1, 2]) + sysEx8(status: 3, [3]))
    #expect(recorder.messages.isEmpty)
  }

  @Test func `SysEx8 start while active drops previous`() {
    send(sysEx8(status: 1, [1]) + sysEx8(status: 1, [2]) + sysEx8(status: 3, [3]))
    #expect(recorder.sysEx8Payloads == [[2, 3]])
  }

  @Test func `SysEx8 complete while active drops previous`() {
    send(sysEx8(status: 1, [1]) + sysEx8(status: 0, [2]))
    #expect(recorder.sysEx8Payloads == [[2]])
    #expect(!parser.isInSysEx8(group: 0, stream: 0))
  }

  @Test func `SysEx8 invalid byte count drops payload`() {
    // A count of 0 is invalid since the count includes the stream ID
    send(sysEx8(status: 0, count: 0, []))
    // A count of 15 is larger than the 14 bytes available
    send(sysEx8(status: 1, [1]) + sysEx8(status: 2, count: 15, Array(2...14)) + sysEx8(status: 3, [15]))
    #expect(recorder.messages.isEmpty)
    // Following payloads are unaffected
    send(sysEx8(status: 0, [1]))
    #expect(recorder.sysEx8Payloads == [[1]])
  }

  @Test func `SysEx8 invalid status is ignored`() {
    send(sysEx8(status: 4, [1, 2]) + sysEx8(status: 0xF, [3]))
    #expect(recorder.messages.isEmpty)
  }

  @Test func `SysEx8 mixed data set is skipped`() {
    send(sysEx8(status: 8, Array(1...13)) + sysEx8(status: 9, Array(1...13)) + sysEx8(status: 0, [1]))
    #expect(recorder.messages == [.systemExclusive8(streamID: 0, data: [1])])
  }

  @Test func `SysEx8 pool exhaustion drops new payload`() {
    var words = [UInt32]()
    for stream in 0..<UInt8(MIDI.defaultMaxSysEx8PoolSize) {
      words += sysEx8(stream: stream, status: 1, [stream])
    }
    // No free buffer for this one, so its start, continue, and end are dropped
    let extra = UInt8(MIDI.defaultMaxSysEx8PoolSize)
    words += sysEx8(stream: extra, status: 1, [1]) + sysEx8(stream: extra, status: 2, [2]) +
      sysEx8(stream: extra, status: 3, [3])
    send(words)
    #expect(recorder.messages.isEmpty)
    #expect(!parser.isInSysEx8(group: 0, stream: extra))

    // The streams that started are unaffected
    words = []
    for stream in 0..<UInt8(MIDI.defaultMaxSysEx8PoolSize) {
      words += sysEx8(stream: stream, status: 3, [100])
    }
    send(words)
    #expect(recorder.sysEx8Payloads == (0..<UInt8(MIDI.defaultMaxSysEx8PoolSize)).map { [$0, 100] })
  }

  @Test func `SysEx8 freed buffer is reused`() {
    var words = [UInt32]()
    for stream in 0..<UInt8(MIDI.defaultMaxSysEx8PoolSize) {
      words += sysEx8(stream: stream, status: 1, [stream])
    }
    // End one payload, which frees its buffer for a new stream
    words += sysEx8(stream: 0, status: 3, [])
    words += sysEx8(stream: 200, status: 1, [1]) + sysEx8(stream: 200, status: 3, [2])
    send(words)
    #expect(recorder.messages == [.systemExclusive8(streamID: 0, data: [0]),
                                  .systemExclusive8(streamID: 200, data: [1, 2])])
    #expect(recorder.sysEx8Payloads == [[0], [1, 2]])
  }

  @Test func `SysEx8 payload of maximum size is delivered`() {
    let payload = (0..<midi.configuration.maxSysExSize).map { UInt8($0 & 0xFF) }
    send(sysEx8(payload: payload))
    #expect(recorder.sysEx8Payloads == [payload])
  }

  @Test func `SysEx8 oversized payload is dropped`() {
    let payload = [UInt8](repeating: 0x99, count: midi.configuration.maxSysExSize + 1)
    send(sysEx8(stream: 9, payload: payload) + [UInt32(0x20_90_3C_40)])
    #expect(recorder.messages == [.noteOn1(0, 60, 64)])
    #expect(!parser.isInSysEx8(group: 0, stream: 9))
    // The next payload is delivered
    send(sysEx8(stream: 9, payload: [1, 2]))
    #expect(recorder.sysEx8Payloads == [[1, 2]])
  }

  @Test func `SysEx8 group filter`() {
    midi.groupFilter = 1
    send(sysEx8(group: 0, payload: [1]) + sysEx8(group: 1, payload: [2]))
    #expect(recorder.sysEx8Payloads == [[2]])
    #expect(recorder.groups == [1])
  }

  @Test func `SysEx8 ignores channel filter`() {
    midi.channelFilter = 5
    send(sysEx8(payload: [1]))
    #expect(recorder.sysEx8Payloads == [[1]])
  }

  @Test func `SysEx8 state is tracked without consumers`() {
    midi.onEvent = nil
    send(sysEx8(stream: 4, status: 1, [1, 2]))
    #expect(parser.isInSysEx8(group: 0, stream: 4))
    recorder.attach(to: midi)
    send(sysEx8(stream: 4, status: 3, [3]))
    #expect(recorder.sysEx8Payloads == [[1, 2, 3]])
  }

  @Test func `SysEx8 does not update endpoint info`() {
    let source: MIDIUniqueID = 792
    send(sysEx8(group: 4, payload: [1, 2, 3]), source: source)
    #expect(midi.groups[source] == nil)
    #expect(midi.channels[source] == nil)
  }
}
