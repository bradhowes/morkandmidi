// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import XCTest
@testable import MorkAndMIDI

class MIDIUniqueIDTests: XCTestCase {

  func testAsHex() {
    XCTAssertEqual(MIDIUniqueID(-1).asHex,  "0xFFFFFFFF")
    XCTAssertEqual(MIDIUniqueID(123).asHex, "0x0000007B")
  }
}
