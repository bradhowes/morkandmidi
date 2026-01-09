// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI

extension MIDIUniqueID {

  var asHex: String { String(format: "0x%08X", UInt32(bitPattern: self)) }
}

