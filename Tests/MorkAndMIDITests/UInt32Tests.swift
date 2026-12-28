// Copyright © 2021-2026 Brad Howes. All rights reserved.

import Testing
@testable import MorkAndMIDI

struct UInt32Tests {

  @Test func bytes() {
    let z = UInt32(0x12_34_56_78)
    #expect(z.byte0 == 0x12)
    #expect(z.byte1 == 0x34)
    #expect(z.byte2 == 0x56)
    #expect(z.byte3 == 0x78)
    let y = UInt32(0x41_A3_FF_FF)
    #expect(y.byte0 == 0x41)
    #expect(y.byte1 == 0xA3)
    #expect(y.byte2 == 0xFF)
    #expect(y.byte3 == 0xFF)
  }

  @Test func shorts() {
    let z = UInt32(0x12_34_56_78)
    #expect(z.word0 == 0x1234)
    #expect(z.word1 == 0x5678)
  }
}
