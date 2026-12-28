// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import XCTest
@testable import MorkAndMIDI

class MIDI2ParserTests: MIDITestCase {

  var parser: MIDI2Parser!
  var packetBuilder: MIDIEventPacket.Builder!
  let sourceUniqueId: MIDIUniqueID = 10101

  override func setUpMIDITest() {
    super.setUpMIDITest()
    receiver = .init()
    midi.receiver = receiver
    parser = .init(midi: midi)
    packetBuilder = MIDIEventPacket.Builder(maximumNumberMIDIWords: 64)
    packetBuilder.timeStamp = 0
  }

  override func tearDownMIDITest() {
    midi.receiver = nil
    receiver = nil
    super.tearDownMIDITest()
  }

  func testUniversalMessageType() {
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x01_23_45_67)), .utility)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x11_23_45_67)), .systemCommonAndRealTime)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x21_23_45_67)), .midi1ChannelVoice)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x31_23_45_67)), .data64bit)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x41_23_45_67)), .midi2ChannelVoice)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x51_23_45_67)), .data128bit)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x61_23_45_67)), nil)
  }

  func testUniversalMessageTypeWordCount() {
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x01_23_45_67))?.wordCount, 1)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x11_23_45_67))?.wordCount, 1)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x21_23_45_67))?.wordCount, 1)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x31_23_45_67))?.wordCount, 2)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x41_23_45_67))?.wordCount, 2)
    XCTAssertEqual(MIDI2Parser.UniversalMessageType.from(word: UInt32(0x51_23_45_67))?.wordCount, 4)
  }

  func testChanneVoiceMessage() {
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_03_45_67)), .registeredPerNoteControllerChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_13_45_67)), .assignablePerNoteControllerChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_23_45_67)), .registeredControllerChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_33_45_67)), .assignableControllerChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_43_45_67)), .relativeRegisteredControllerChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_53_45_67)), .relativeAssignableControllerChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_63_45_67)), .perNotePitchBendChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_73_45_67)), nil)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_83_45_67)), .noteOff)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_93_45_67)), .noteOn)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_A3_45_67)), .polyphonicKeyPressure)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_B3_45_67)), .controlChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_C3_45_67)), .programChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_D3_45_67)), .channelPressure)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_E3_45_67)), .pitchBendChange)
    XCTAssertEqual(MIDI2Parser.ChannelVoiceMessage.from(word: UInt32(0x01_F3_45_67)), .perNoteManagement)
  }

  func testSystemCommonAndRealTimeMessage() {
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F0_45_67)), nil)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F1_45_67)), .timeCodeQuarterFrame)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F2_45_67)), .songPositionPointer)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F3_45_67)), .songSelect)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F4_45_67)), nil)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F5_45_67)), nil)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F6_45_67)), .tuneRequest)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F7_45_67)), nil)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F8_45_67)), .timingClock)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_F9_45_67)), nil)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FA_45_67)), .startCurrentSequence)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FB_45_67)), .continueCurrentSequence)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FC_45_67)), .stopCurrentSequence)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FD_45_67)), nil)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FE_45_67)), .activeSensing)
    XCTAssertEqual(MIDI2Parser.SystemCommonAndRealTimeMessage.from(word: UInt32(0x01_FF_45_67)), .reset)
  }

  func testParserIgnoresUnsupportedMessageTypes() {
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
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received.count, 1)
  }

  func testParsingMIDI1ChannelVoiceMessages() {
    packetBuilder.append(UInt32(0x21_81_01_02))
    packetBuilder.append(UInt32(0x21_92_03_04))
    packetBuilder.append(UInt32(0x21_A3_05_06))
    packetBuilder.append(UInt32(0x21_B4_07_08))
    packetBuilder.append(UInt32(0x21_C5_09_0A))
    packetBuilder.append(UInt32(0x21_D6_0B_0C))
    packetBuilder.append(UInt32(0x21_E7_0D_0E))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(7, receiver.received.count)
    XCTAssertEqual(receiver.received[0], "noteOff 1 2")
    XCTAssertEqual(receiver.received[1], "noteOn 3 4")
    XCTAssertEqual(receiver.received[2], "polyphonicKeyPressure 5 6")
    XCTAssertEqual(receiver.received[3], "controlChange 7 8")
    XCTAssertEqual(receiver.received[4], "programChange 9")
    XCTAssertEqual(receiver.received[5], "channelPressure 11")
    XCTAssertEqual(receiver.received[6], "pitchBendChange 1805")
  }

  func testParserIgnoresMessageIfGroupMismatch() {
    midi.groupFilter = 1
    packetBuilder.append(UInt32(0x21_81_01_02))
    packetBuilder.append(UInt32(0x11_92_01_02))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(1, receiver.received.count)
    XCTAssertEqual(receiver.received[0], "noteOff 1 2")
  }

  func testParserIgnoresMessageIfChannelMismatch() {
    midi.channelFilter = 1
    packetBuilder.append(UInt32(0x21_81_01_02))
    packetBuilder.append(UInt32(0x21_92_01_02))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(1, receiver.received.count)
    XCTAssertEqual(receiver.received[0], "noteOff 1 2")
  }

  func testParsingMIDI1SystemMessages() {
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
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(10, receiver.received.count)
    XCTAssertEqual(receiver.received[0], "timeCodeQuarterFrame 1")
    XCTAssertEqual(receiver.received[1], "songPositionPointer 515")
    XCTAssertEqual(receiver.received[2], "songSelect 5")
    XCTAssertEqual(receiver.received[3], "tuneRequest")
    XCTAssertEqual(receiver.received[4], "timingClock")
    XCTAssertEqual(receiver.received[5], "startCurrentSequence")
    XCTAssertEqual(receiver.received[6], "continueCurrentSequence")
    XCTAssertEqual(receiver.received[7], "stopCurrentSequence")
    XCTAssertEqual(receiver.received[8], "activeSensing")
    XCTAssertEqual(receiver.received[9], "systemReset")
  }

  func testParsingMIDI2ChannelVoiceMessages() {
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
      parser.parse(source: 456, words: pointer.words())
    }

    XCTAssertEqual(14, receiver.received.count)
    XCTAssertEqual(receiver.received[0], "noteOff2 1 4660 2 22136")
    XCTAssertEqual(receiver.received[1], "noteOn2 3 9029 4 26505")
    XCTAssertEqual(receiver.received[2], "polyphonicKeyPressure2 4 4294967295")
    XCTAssertEqual(receiver.received[3], "controlChange2 5 305419896")
    XCTAssertEqual(receiver.received[4], "programChange2 127 16383")
    XCTAssertEqual(receiver.received[5], "programChange2 127 nil")
    XCTAssertEqual(receiver.received[6], "channelPressure2 305419896")
    XCTAssertEqual(receiver.received[7], "pitchBendChange2 7")

    XCTAssertEqual(receiver.received[8], "registeredPerNoteControllerChange 13 14 7 ch 8")
    XCTAssertEqual(receiver.received[9], "assignablePerNoteControllerChange 13 14 7 ch 8")
    XCTAssertEqual(receiver.received[10], "registeredControllerChange 13 14 7 ch 8")
    XCTAssertEqual(receiver.received[11], "assignableControllerChange 13 14 7 ch 8")
    XCTAssertEqual(receiver.received[12], "relativeRegisteredControllerChange 13 14 7 ch 8")
    XCTAssertEqual(receiver.received[13], "relativeAssignableControllerChange 13 14 -15584249 ch 8")
  }

  func testPerNoteManagement() {
    packetBuilder.append(UInt32(0x41_F0_11_32), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_12_33), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_13_34), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_14_35), UInt32(0x56_78_9A_BC))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received[0], "perNoteManagement 17 true false ch 0")
    XCTAssertEqual(receiver.received[1], "perNoteManagement 18 true true ch 0")
    XCTAssertEqual(receiver.received[2], "perNoteManagement 19 false false ch 0")
    XCTAssertEqual(receiver.received[3], "perNoteManagement 20 false true ch 0")
  }

  func testParserWithoutReceiver() {
    midi.receiver = nil
    packetBuilder.append(UInt32(0x41_F0_11_32), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_12_33), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_13_34), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_14_35), UInt32(0x56_78_9A_BC))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertTrue(receiver.received.isEmpty)
  }

  func testParserIgnoresUnknownUniversalMessageType() {
    packetBuilder.append(UInt32(0xF1_F0_11_32), UInt32(0x56_78_9A_BC))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertTrue(receiver.received.isEmpty)
  }

  func testWordCountForAllMessageTypes() {
    let expected = [1, 1, 1, 2, 2, 4, 1, 1, 2, 2, 2, 3, 3, 4, 3, 4]
    for (messageType, count) in expected.enumerated() {
      XCTAssertEqual(MIDI2Parser.UniversalMessageType.wordCount(forMessageType: UInt8(messageType)), count,
                     "MT \(messageType)")
    }
  }

  func testParserSkipsReservedAndUnsupportedMessageTypes() {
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
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, Array(repeating: "noteOn 60 64", count: 6))
  }

  func testParserHandlesTruncatedMIDI2Message() {
    packetBuilder.append(UInt32(0x21_81_01_02))
    // MIDI 2 note on is 64 bits but only one word is present
    packetBuilder.append(UInt32(0x41_92_03_04))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, ["noteOff 1 2"])
  }

  func testParserHandlesTruncatedDataMessage() {
    packetBuilder.append(UInt32(0x21_81_01_02))
    // 128-bit data message with only 3 words present
    packetBuilder.append(UInt32(0x50_00_00_00), UInt32(0x00), UInt32(0x00))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, ["noteOff 1 2"])
  }

  func testProgramChangeBankIs14Bit() {
    // Bank valid: program 5, bank MSB 1, bank LSB 2 => bank 130
    packetBuilder.append(UInt32(0x40_C3_00_01), UInt32(0x05_00_01_02))
    // Bank valid: program 0, bank MSB 1, bank LSB 0 => bank 128
    packetBuilder.append(UInt32(0x40_C3_00_01), UInt32(0x00_00_01_00))
    // Bank not valid: bank bytes are ignored
    packetBuilder.append(UInt32(0x40_C3_00_00), UInt32(0x07_00_01_02))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, ["programChange2 5 130", "programChange2 0 128", "programChange2 7 nil"])
  }

  func testControllerBankAndIndex() {
    packetBuilder.append(UInt32(0x40_23_01_02), UInt32(0x80_00_00_00))
    packetBuilder.append(UInt32(0x40_34_7F_00), UInt32(0x00_00_00_01))
    packetBuilder.append(UInt32(0x40_45_00_7F), UInt32(0xFF_FF_FF_FF))
    packetBuilder.append(UInt32(0x40_56_03_04), UInt32(0x00_00_00_10))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, [
      "registeredControllerChange 1 2 2147483648 ch 3",
      "assignableControllerChange 127 0 1 ch 4",
      "relativeRegisteredControllerChange 0 127 -1 ch 5",
      "relativeAssignableControllerChange 3 4 16 ch 6"
    ])
  }

  func testPerNoteMessagesReportChannel() {
    packetBuilder.append(UInt32(0x40_0A_3C_07), UInt32(0x00_00_00_01))
    packetBuilder.append(UInt32(0x40_1B_3D_08), UInt32(0x00_00_00_02))
    packetBuilder.append(UInt32(0x40_6C_3E_00), UInt32(0x80_00_00_00))
    packetBuilder.append(UInt32(0x40_FD_3F_03), UInt32(0x00))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, [
      "registeredPerNoteControllerChange 60 7 1 ch 10",
      "assignablePerNoteControllerChange 61 8 2 ch 11",
      "perNotePitchBendChange 62 2147483648 ch 12",
      "perNoteManagement 63 true true ch 13"
    ])
  }

  func testChannelFilterAppliesToPerNotePitchBend() {
    midi.channelFilter = 2
    packetBuilder.append(UInt32(0x40_61_3C_00), UInt32(0x80_00_00_00))
    packetBuilder.append(UInt32(0x40_62_3C_00), UInt32(0x80_00_00_01))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, ["perNotePitchBendChange 60 2147483649 ch 2"])
  }

  func testGroupIsReported() {
    packetBuilder.append(UInt32(0x23_90_3C_40))                         // MIDI 1 note on, group 3
    packetBuilder.append(UInt32(0x45_90_3C_00), UInt32(0x80_00_00_00))  // MIDI 2 note on, group 5
    packetBuilder.append(UInt32(0x17_F8_00_00))                         // timing clock, group 7
    packetBuilder.append(UInt32(0x4F_C0_00_00), UInt32(0x01_00_00_00))  // MIDI 2 program change, group 15
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, ["noteOn 60 64", "noteOn2 60 32768 0 0", "timingClock", "programChange2 1 nil"])
    XCTAssertEqual(receiver.receivedGroups, [3, 5, 7, 15])
  }

  func testGroupFilterAppliesToSystemMessages() {
    midi.groupFilter = 2
    packetBuilder.append(UInt32(0x11_F8_00_00))
    packetBuilder.append(UInt32(0x12_F8_00_00))
    packetBuilder.append(UInt32(0x13_FA_00_00))
    packetBuilder.append(UInt32(0x12_F2_03_04))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, ["timingClock", "songPositionPointer 515"])
    XCTAssertEqual(receiver.receivedGroups, [2, 2])
  }

  func testSystemMessagesIgnoreChannelFilter() {
    midi.channelFilter = 5
    packetBuilder.append(UInt32(0x10_F8_00_00))
    packetBuilder.append(UInt32(0x20_93_3C_40))
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, ["timingClock"])
  }

  func testSystemMessagesDoNotUpdateEndpointInfo() {
    let source: MIDIUniqueID = 789
    packetBuilder.append(UInt32(0x21_93_3C_40))   // group 1, channel 3
    packetBuilder.append(UInt32(0x14_F8_00_00))   // timing clock on group 4 -- low nibble of status is 8
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: source, words: pointer.words())
    }
    XCTAssertEqual(receiver.received, ["noteOn 60 64", "timingClock"])
    XCTAssertEqual(midi.groups[source], 1)
    XCTAssertEqual(midi.channels[source], 3)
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
        parser.parse(source: source, words: pointer.words())
      }
    }
  }

  func testSysEx7CompleteMessage() {
    send(sysEx7(status: 0, [0x7E, 0x7F, 0x06, 0x01]))
    XCTAssertEqual(receiver.received, ["systemExclusive 4"])
    XCTAssertEqual(receiver.sysExPayloads, [[0x7E, 0x7F, 0x06, 0x01]])
    XCTAssertEqual(receiver.receivedGroups, [0])
    XCTAssertFalse(parser.isInSysEx(group: 0))
  }

  func testSysEx7EmptyCompleteMessage() {
    send(sysEx7(status: 0, []))
    XCTAssertEqual(receiver.sysExPayloads, [[]])
  }

  func testSysEx7StartContinueEnd() {
    send(sysEx7(status: 1, [1, 2, 3, 4, 5, 6]) +
         sysEx7(status: 2, [7, 8, 9, 10, 11, 12]) +
         sysEx7(status: 3, [13, 14, 15]))
    XCTAssertEqual(receiver.sysExPayloads, [Array(1...15)])
  }

  func testSysEx7SpanningPackets() {
    send(sysEx7(status: 1, [1, 2, 3, 4, 5, 6]))
    XCTAssertTrue(parser.isInSysEx(group: 0))
    send(sysEx7(status: 2, [7, 8]))
    XCTAssertTrue(parser.isInSysEx(group: 0))
    send(sysEx7(status: 3, [9]))
    XCTAssertFalse(parser.isInSysEx(group: 0))
    XCTAssertEqual(receiver.sysExPayloads, [Array(1...9)])
  }

  func testSysEx7WithOtherMessagesInterleaved() {
    send(sysEx7(status: 1, [1, 2]) + [UInt32(0x20_90_3C_40), UInt32(0x10_F8_00_00)] + sysEx7(status: 3, [3]))
    XCTAssertEqual(receiver.received, ["noteOn 60 64", "timingClock", "systemExclusive 3"])
    XCTAssertEqual(receiver.sysExPayloads, [[1, 2, 3]])
  }

  func testSysEx7GroupsAreIndependent() {
    send(sysEx7(group: 1, status: 1, [1, 2]) +
         sysEx7(group: 2, status: 1, [10, 20]) +
         sysEx7(group: 1, status: 3, [3]) +
         sysEx7(group: 2, status: 3, [30]))
    XCTAssertEqual(receiver.sysExPayloads, [[1, 2, 3], [10, 20, 30]])
    XCTAssertEqual(receiver.receivedGroups, [1, 2])
  }

  func testSysEx7ContinueAndEndWithoutStartAreIgnored() {
    send(sysEx7(status: 2, [1, 2]) + sysEx7(status: 3, [3]))
    XCTAssertTrue(receiver.received.isEmpty)
    XCTAssertFalse(parser.isInSysEx(group: 0))
  }

  func testSysEx7StartWhileActiveDropsPrevious() {
    send(sysEx7(status: 1, [1]) + sysEx7(status: 1, [2]) + sysEx7(status: 3, [3]))
    XCTAssertEqual(receiver.sysExPayloads, [[2, 3]])
  }

  func testSysEx7CompleteWhileActiveDropsPrevious() {
    send(sysEx7(status: 1, [1]) + sysEx7(status: 0, [2]))
    XCTAssertEqual(receiver.sysExPayloads, [[2]])
    XCTAssertFalse(parser.isInSysEx(group: 0))
  }

  func testSysEx7InvalidByteCountDropsPayload() {
    send(sysEx7(status: 1, [1, 2]) + sysEx7(status: 2, count: 7, [3, 4, 5, 6, 7, 8]) + sysEx7(status: 3, [9]))
    send(sysEx7(status: 0, count: 15, [1, 2, 3, 4, 5, 6]))
    XCTAssertTrue(receiver.received.isEmpty)
    // Following payloads are unaffected
    send(sysEx7(status: 0, [1]))
    XCTAssertEqual(receiver.sysExPayloads, [[1]])
  }

  func testSysEx7InvalidStatusIsIgnored() {
    send(sysEx7(status: 4, [1, 2]))
    XCTAssertTrue(receiver.received.isEmpty)
  }

  func testSysEx7PayloadOfMaximumSizeIsDelivered() {
    let payload = (0..<midi.maxSysExSize).map { UInt8($0 & 0x7F) }
    send(sysEx7(payload: payload))
    XCTAssertEqual(receiver.sysExPayloads, [payload])
  }

  func testMaxSysExSizeIsConfigurable() {
    midi = MIDI(clientName: "", uniqueId: uniqueId, midiProto: .v2_0, maxSysExSize: 4)
    midi.receiver = receiver
    parser = .init(midi: midi)
    send(sysEx7(payload: [1, 2, 3, 4]) + sysEx7(payload: [1, 2, 3, 4, 5]))
    XCTAssertEqual(receiver.sysExPayloads, [[1, 2, 3, 4]])
    send(sysEx8(stream: 1, payload: [5, 6, 7, 8]) + sysEx8(stream: 1, payload: [5, 6, 7, 8, 9]))
    XCTAssertEqual(receiver.sysEx8Payloads, [[5, 6, 7, 8]])
  }

  func testSysEx7OversizedPayloadIsDropped() {
    let payload = [UInt8](repeating: 0x11, count: midi.maxSysExSize + 1)
    send(sysEx7(payload: payload) + [UInt32(0x20_90_3C_40)])
    XCTAssertEqual(receiver.received, ["noteOn 60 64"])
    XCTAssertFalse(parser.isInSysEx(group: 0))
    // The next payload is delivered
    send(sysEx7(payload: [1, 2]))
    XCTAssertEqual(receiver.sysExPayloads, [[1, 2]])
  }

  func testSysEx7GroupFilter() {
    midi.groupFilter = 1
    send(sysEx7(group: 0, payload: [1]) + sysEx7(group: 1, payload: [2]))
    XCTAssertEqual(receiver.sysExPayloads, [[2]])
    XCTAssertEqual(receiver.receivedGroups, [1])
  }

  func testSysEx7IgnoresChannelFilter() {
    midi.channelFilter = 5
    send(sysEx7(payload: [1]))
    XCTAssertEqual(receiver.sysExPayloads, [[1]])
  }

  func testSysEx7StateIsTrackedWithoutReceiver() {
    midi.receiver = nil
    send(sysEx7(status: 1, [1, 2]))
    XCTAssertTrue(parser.isInSysEx(group: 0))
    midi.receiver = receiver
    send(sysEx7(status: 3, [3]))
    XCTAssertEqual(receiver.sysExPayloads, [[1, 2, 3]])
  }

  func testSysEx7DoesNotUpdateEndpointInfo() {
    let source: MIDIUniqueID = 791
    send(sysEx7(group: 4, payload: [1, 2, 3]), source: source)
    XCTAssertNil(midi.groups[source])
    XCTAssertNil(midi.channels[source])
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

  func testSysEx8CompleteMessage() {
    send(sysEx8(stream: 7, status: 0, [0x7E, 0x7F, 0x06, 0x01]))
    XCTAssertEqual(receiver.received, ["systemExclusive8 4 stream 7"])
    XCTAssertEqual(receiver.sysEx8Payloads, [[0x7E, 0x7F, 0x06, 0x01]])
    XCTAssertEqual(receiver.receivedGroups, [0])
    XCTAssertFalse(parser.isInSysEx8(group: 0, stream: 7))
  }

  func testSysEx8CompleteMessageSizes() {
    let full = Array(UInt8(1)...UInt8(13))
    send(sysEx8(status: 0, []) + sysEx8(status: 0, [0x42]) + sysEx8(status: 0, full))
    XCTAssertEqual(receiver.sysEx8Payloads, [[], [0x42], full])
  }

  func testSysEx8PassesEightBitData() {
    let payload: [UInt8] = [0x00, 0x7F, 0x80, 0xAA, 0xFF, 0xF7, 0xF0]
    send(sysEx8(payload: payload))
    XCTAssertEqual(receiver.sysEx8Payloads, [payload])
  }

  func testSysEx8StartContinueEnd() {
    send(sysEx8(status: 1, Array(1...13)) + sysEx8(status: 2, Array(14...26)) + sysEx8(status: 3, [27, 28]))
    XCTAssertEqual(receiver.sysEx8Payloads, [Array(1...28)])
  }

  func testSysEx8SpanningPackets() {
    send(sysEx8(stream: 3, status: 1, [1, 2]))
    XCTAssertTrue(parser.isInSysEx8(group: 0, stream: 3))
    send(sysEx8(stream: 3, status: 2, [3]))
    XCTAssertTrue(parser.isInSysEx8(group: 0, stream: 3))
    send(sysEx8(stream: 3, status: 3, [4]))
    XCTAssertFalse(parser.isInSysEx8(group: 0, stream: 3))
    XCTAssertEqual(receiver.sysEx8Payloads, [[1, 2, 3, 4]])
  }

  func testSysEx8InterleavedStreams() {
    send(sysEx8(stream: 1, status: 1, [1]) +
         sysEx8(stream: 2, status: 1, [10]) +
         sysEx8(stream: 1, status: 2, [2]) +
         sysEx8(stream: 2, status: 3, [20]) +
         sysEx8(stream: 1, status: 3, [3]))
    XCTAssertEqual(receiver.received, ["systemExclusive8 2 stream 2", "systemExclusive8 3 stream 1"])
    XCTAssertEqual(receiver.sysEx8Payloads, [[10, 20], [1, 2, 3]])
  }

  func testSysEx8SameStreamOnDifferentGroups() {
    send(sysEx8(group: 1, stream: 5, status: 1, [1]) +
         sysEx8(group: 2, stream: 5, status: 1, [10]) +
         sysEx8(group: 1, stream: 5, status: 3, [2]) +
         sysEx8(group: 2, stream: 5, status: 3, [20]))
    XCTAssertEqual(receiver.sysEx8Payloads, [[1, 2], [10, 20]])
    XCTAssertEqual(receiver.receivedGroups, [1, 2])
  }

  func testSysEx7AndSysEx8Interleaved() {
    send(sysEx7(status: 1, [1, 2]) +
         sysEx8(status: 1, [10, 20]) +
         [UInt32(0x20_90_3C_40)] +
         sysEx7(status: 3, [3]) +
         sysEx8(status: 3, [30]))
    XCTAssertEqual(receiver.received, ["noteOn 60 64", "systemExclusive 3", "systemExclusive8 3 stream 0"])
    XCTAssertEqual(receiver.sysExPayloads, [[1, 2, 3]])
    XCTAssertEqual(receiver.sysEx8Payloads, [[10, 20, 30]])
  }

  func testSysEx8ContinueAndEndWithoutStartAreIgnored() {
    send(sysEx8(status: 2, [1, 2]) + sysEx8(status: 3, [3]))
    XCTAssertTrue(receiver.received.isEmpty)
  }

  func testSysEx8StartWhileActiveDropsPrevious() {
    send(sysEx8(status: 1, [1]) + sysEx8(status: 1, [2]) + sysEx8(status: 3, [3]))
    XCTAssertEqual(receiver.sysEx8Payloads, [[2, 3]])
  }

  func testSysEx8CompleteWhileActiveDropsPrevious() {
    send(sysEx8(status: 1, [1]) + sysEx8(status: 0, [2]))
    XCTAssertEqual(receiver.sysEx8Payloads, [[2]])
    XCTAssertFalse(parser.isInSysEx8(group: 0, stream: 0))
  }

  func testSysEx8InvalidByteCountDropsPayload() {
    // A count of 0 is invalid since the count includes the stream ID
    send(sysEx8(status: 0, count: 0, []))
    // A count of 15 is larger than the 14 bytes available
    send(sysEx8(status: 1, [1]) + sysEx8(status: 2, count: 15, Array(2...14)) + sysEx8(status: 3, [15]))
    XCTAssertTrue(receiver.received.isEmpty)
    // Following payloads are unaffected
    send(sysEx8(status: 0, [1]))
    XCTAssertEqual(receiver.sysEx8Payloads, [[1]])
  }

  func testSysEx8InvalidStatusIsIgnored() {
    send(sysEx8(status: 4, [1, 2]) + sysEx8(status: 0xF, [3]))
    XCTAssertTrue(receiver.received.isEmpty)
  }

  func testSysEx8MixedDataSetIsSkipped() {
    send(sysEx8(status: 8, Array(1...13)) + sysEx8(status: 9, Array(1...13)) + sysEx8(status: 0, [1]))
    XCTAssertEqual(receiver.received, ["systemExclusive8 1 stream 0"])
  }

  func testSysEx8PoolExhaustionDropsNewPayload() {
    var words = [UInt32]()
    for stream in 0..<UInt8(MIDI.defaultMaxSysEx8PoolSize) {
      words += sysEx8(stream: stream, status: 1, [stream])
    }
    // No free buffer for this one, so its start, continue, and end are dropped
    let extra = UInt8(MIDI.defaultMaxSysEx8PoolSize)
    words += sysEx8(stream: extra, status: 1, [1]) + sysEx8(stream: extra, status: 2, [2]) +
      sysEx8(stream: extra, status: 3, [3])
    send(words)
    XCTAssertTrue(receiver.received.isEmpty)
    XCTAssertFalse(parser.isInSysEx8(group: 0, stream: extra))

    // The streams that started are unaffected
    words = []
    for stream in 0..<UInt8(MIDI.defaultMaxSysEx8PoolSize) {
      words += sysEx8(stream: stream, status: 3, [100])
    }
    send(words)
    XCTAssertEqual(receiver.sysEx8Payloads, (0..<UInt8(MIDI.defaultMaxSysEx8PoolSize)).map { [$0, 100] })
  }

  func testSysEx8FreedBufferIsReused() {
    var words = [UInt32]()
    for stream in 0..<UInt8(MIDI.defaultMaxSysEx8PoolSize) {
      words += sysEx8(stream: stream, status: 1, [stream])
    }
    // End one payload, which frees its buffer for a new stream
    words += sysEx8(stream: 0, status: 3, [])
    words += sysEx8(stream: 200, status: 1, [1]) + sysEx8(stream: 200, status: 3, [2])
    send(words)
    XCTAssertEqual(receiver.received, ["systemExclusive8 1 stream 0", "systemExclusive8 2 stream 200"])
    XCTAssertEqual(receiver.sysEx8Payloads, [[0], [1, 2]])
  }

  func testSysEx8PayloadOfMaximumSizeIsDelivered() {
    let payload = (0..<midi.maxSysExSize).map { UInt8($0 & 0xFF) }
    send(sysEx8(payload: payload))
    XCTAssertEqual(receiver.sysEx8Payloads, [payload])
  }

  func testSysEx8OversizedPayloadIsDropped() {
    let payload = [UInt8](repeating: 0x99, count: midi.maxSysExSize + 1)
    send(sysEx8(stream: 9, payload: payload) + [UInt32(0x20_90_3C_40)])
    XCTAssertEqual(receiver.received, ["noteOn 60 64"])
    XCTAssertFalse(parser.isInSysEx8(group: 0, stream: 9))
    // The next payload is delivered
    send(sysEx8(stream: 9, payload: [1, 2]))
    XCTAssertEqual(receiver.sysEx8Payloads, [[1, 2]])
  }

  func testSysEx8GroupFilter() {
    midi.groupFilter = 1
    send(sysEx8(group: 0, payload: [1]) + sysEx8(group: 1, payload: [2]))
    XCTAssertEqual(receiver.sysEx8Payloads, [[2]])
    XCTAssertEqual(receiver.receivedGroups, [1])
  }

  func testSysEx8IgnoresChannelFilter() {
    midi.channelFilter = 5
    send(sysEx8(payload: [1]))
    XCTAssertEqual(receiver.sysEx8Payloads, [[1]])
  }

  func testSysEx8StateIsTrackedWithoutReceiver() {
    midi.receiver = nil
    send(sysEx8(stream: 4, status: 1, [1, 2]))
    XCTAssertTrue(parser.isInSysEx8(group: 0, stream: 4))
    midi.receiver = receiver
    send(sysEx8(stream: 4, status: 3, [3]))
    XCTAssertEqual(receiver.sysEx8Payloads, [[1, 2, 3]])
  }

  func testSysEx8DoesNotUpdateEndpointInfo() {
    let source: MIDIUniqueID = 792
    send(sysEx8(group: 4, payload: [1, 2, 3]), source: source)
    XCTAssertNil(midi.groups[source])
    XCTAssertNil(midi.channels[source])
  }

  final class DummyReceiver: MorkAndMIDI.ReceiverWithDefaults {}

  func testReceiverProtocolDefaultStubs() {
    let dummy = DummyReceiver()
    midi.receiver = dummy
    // MIDI 1 channel voice msgs
    packetBuilder.append(UInt32(0x21_81_01_02))
    packetBuilder.append(UInt32(0x21_92_03_04))
    packetBuilder.append(UInt32(0x21_A3_05_06))
    packetBuilder.append(UInt32(0x21_B4_07_08))
    packetBuilder.append(UInt32(0x21_C5_09_0A))
    packetBuilder.append(UInt32(0x21_D6_0B_0C))
    packetBuilder.append(UInt32(0x21_E7_0D_0E))

    // MIDI 1 system msgs
    packetBuilder.append(UInt32(0x10_F1_01_02))
    packetBuilder.append(UInt32(0x10_F2_03_04))
    packetBuilder.append(UInt32(0x10_F3_05_06))
    packetBuilder.append(UInt32(0x10_F6_07_08))
    packetBuilder.append(UInt32(0x10_F8_09_0A))
    packetBuilder.append(UInt32(0x10_FA_0B_0C))
    packetBuilder.append(UInt32(0x10_FB_0D_0E))
    packetBuilder.append(UInt32(0x10_FC_0F_10))
    packetBuilder.append(UInt32(0x10_FE_11_12))
    packetBuilder.append(UInt32(0x10_FF_13_14))

    // MIDI 2 channel voice msgs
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
    packetBuilder.append(UInt32(0x41_68_0D_0E), UInt32(0xFF_12_34_07))

    // MIDI 2 per-note management
    packetBuilder.append(UInt32(0x41_F0_11_32), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_12_33), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_13_34), UInt32(0x56_78_9A_BC))
    packetBuilder.append(UInt32(0x41_F0_14_35), UInt32(0x56_78_9A_BC))
    
    packetBuilder.withUnsafePointer { pointer in
      parser.parse(source: 456, words: pointer.words())
    }
  }
}
