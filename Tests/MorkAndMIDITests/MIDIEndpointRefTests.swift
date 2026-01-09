// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import XCTest
@testable import MorkAndMIDI

class MIDIEndpointRefTests: XCTestCase {

  func testBoxingRoundtrip() {
    let endpoint: MIDIEndpointRef = 123
    let refCon = endpoint.boxed
    let unboxed = MIDIEndpointRef.unbox(refCon)
    XCTAssertEqual(unboxed, endpoint)
  }

  func testAsHex() {
    XCTAssertEqual(MIDIEndpointRef(0).asHex,   "0x00000000")
    XCTAssertEqual(MIDIEndpointRef(123).asHex, "0x0000007B")
  }
}
