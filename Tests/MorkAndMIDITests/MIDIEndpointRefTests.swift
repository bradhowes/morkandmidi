// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import XCTest
@testable import MorkAndMIDI

class MIDIEndpointRefTests: XCTestCase {

  func testRefConRoundtrip() throws {
    for endpoint: MIDIEndpointRef in [1, 123, .max] {
      let refCon = try XCTUnwrap(endpoint.refCon)
      XCTAssertEqual(MIDIEndpointRef(refCon: refCon), endpoint)
    }
  }

  func testAsHex() {
    XCTAssertEqual(MIDIEndpointRef(0).asHex,   "0x00000000")
    XCTAssertEqual(MIDIEndpointRef(123).asHex, "0x0000007B")
  }
}
