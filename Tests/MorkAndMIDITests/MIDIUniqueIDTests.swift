// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import Testing
@testable import MorkAndMIDI

struct MIDIUniqueIDTests {

  @Test func asHex() {
    #expect(MIDIUniqueID(-1).asHex == "0xFFFFFFFF")
    #expect(MIDIUniqueID(123).asHex == "0x0000007B")
  }
}
