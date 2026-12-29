// Copyright © 2023-2026 Brad Howes. All rights reserved.

import Testing
@testable import MorkAndMIDI

struct MIDIIntegersTests {

  @Test func ranges() {
    #expect(UInt4.max == 15)
    #expect(UInt7.max == 127)
    #expect(UInt14.max == 0x3FFF)
  }

  @Test func exactly() {
    #expect(UInt7(exactly: 127)?.value == 127)
    #expect(UInt7(exactly: 128) == nil)
    #expect(UInt7(exactly: -1) == nil)
    #expect(UInt4(exactly: 16) == nil)
    #expect(UInt14(exactly: 0x4000) == nil)
  }

  @Test func truncating() {
    #expect(UInt4(truncatingIfNeeded: 0x1F).value == 0x0F)
    #expect(UInt7(truncatingIfNeeded: 0xFF).value == 0x7F)
    #expect(UInt14(truncatingIfNeeded: 0xFFFF).value == 0x3FFF)
  }

  @Test func literalsAndComparison() {
    let a: UInt7 = 10
    let b: UInt7 = 20
    #expect(a < b)
    #expect(a.description == "10")
  }

  @Test func uint14Halves() {
    let value = UInt14(msb: 0x7F, lsb: 0x01)
    #expect(value.value == 0x3F81)
    #expect(value.msb == 0x7F)
    #expect(value.lsb == 0x01)
  }
}

struct MIDIValueTests {

  @Test func velocityScaling() {
    #expect(Velocity(midi1: 0).midi2 == 0)
    #expect(Velocity(midi1: 64).midi2 == 0x8000)
    #expect(Velocity(midi1: 127).midi2 == 0xFFFF)
    for value in 0...127 {
      #expect(Velocity(midi1: UInt7(value)).midi1 == UInt7(value))
    }
  }

  @Test func noteOnVelocityIsNeverZero() {
    #expect(Velocity(midi2: 0).midi1 == 0)
    #expect(Velocity(midi2: 0).midi1NoteOn == 1)
    #expect(Velocity(midi2: 511).midi1NoteOn == 1)
    #expect(Velocity(midi2: 0xFFFF).midi1NoteOn == 127)
  }

  @Test func controlValueScaling() {
    #expect(ControlValue(midi1: 0).midi2 == 0)
    #expect(ControlValue(midi1: 64).midi2 == 0x8000_0000)
    #expect(ControlValue(midi1: 127).midi2 == 0xFFFF_FFFF)
    #expect(ControlValue(midi1: 127).unitInterval == 1.0)
    for value in 0...127 {
      #expect(ControlValue(midi1: UInt7(value)).midi1 == UInt7(value))
    }
  }

  @Test func pitchBendScaling() {
    #expect(PitchBend(midi1: 0x2000) == .center)
    #expect(PitchBend.center.bipolar == 0.0)
    #expect(PitchBend(midi1: 0).bipolar == -1.0)
    #expect(PitchBend(midi1: 0x3FFF).midi2 == 0xFFFF_FFFF)
    var failures = 0
    for value in 0...0x3FFF where PitchBend(midi1: UInt14(value)).midi1 != UInt14(value) {
      failures += 1
    }
    #expect(failures == 0)
  }

  @Test func noteAttribute() {
    #expect(NoteAttribute(type: 0, data: 123) == nil)
    #expect(NoteAttribute(type: 3, data: 123)?.data == 123)
  }
}

struct MIDIMessageTests {

  @Test func channel() {
    #expect(MIDIMessage.noteOn(channel: 3, note: 60, velocity: .init(midi1: 100), attribute: nil).channel == 3)
    #expect(MIDIMessage.perNoteManagement(channel: 9, note: 1, detach: true, reset: false).channel == 9)
    #expect(MIDIMessage.timingClock.channel == nil)
    #expect(MIDIMessage.systemExclusive(data: [1, 2]).channel == nil)
  }

  @Test func isSystemExclusive() {
    #expect(MIDIMessage.systemExclusive(data: []).isSystemExclusive)
    #expect(MIDIMessage.systemExclusive8(streamID: 1, data: []).isSystemExclusive)
    #expect(!MIDIMessage.start.isSystemExclusive)
  }
}
