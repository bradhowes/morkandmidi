// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import Testing
@testable import MorkAndMIDI

struct MIDIEndpointRefTests {

  @Test(arguments: [1, 123, .max] as [MIDIEndpointRef])
  func `refCon round trips`(endpoint: MIDIEndpointRef) throws {
    let refCon = try #require(endpoint.refCon)
    #expect(MIDIEndpointRef(refCon: refCon) == endpoint)
  }

  @Test func asHex() {
    #expect(MIDIEndpointRef(0).asHex == "0x00000000")
    #expect(MIDIEndpointRef(123).asHex == "0x0000007B")
  }
}
