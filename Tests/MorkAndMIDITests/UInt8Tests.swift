// Copyright © 2021-2026 Brad Howes. All rights reserved.

import Testing
@testable import MorkAndMIDI

struct UInt8Tests {

  @Test func nibbles() {
    let z = UInt8(0x3C)
    #expect(z.highNibble == 0x03)
    #expect(z.lowNibble == 0x0C)
  }

  @Test func bitAccess() {
    let z = UInt8(0xA5)
    #expect(z[0])
    #expect(!z[1])
    #expect(z[2])
    #expect(!z[3])
    #expect(!z[4])
    #expect(z[5])
    #expect(!z[6])
    #expect(z[7])
  }

  @Test func hexRepresentation() {
    #expect(UInt8(0).hex == "0x00")
    #expect(UInt8(255).hex == "0xFF")
    #expect(UInt8(128).hex == "0x80")
  }
}
