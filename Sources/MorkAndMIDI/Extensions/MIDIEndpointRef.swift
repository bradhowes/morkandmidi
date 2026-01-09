// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI

extension MIDIEndpointRef {

  var boxed: UnsafeMutablePointer<MIDIEndpointRef> { Boxer<MIDIEndpointRef>.box(self) }

  static func unbox(_ refCon: UnsafeRawPointer) -> Self { Boxer<MIDIEndpointRef>.unbox(refCon) }

  var asHex: String { String(format: "0x%08X", self) }

  var logInfo: String {
    "<MIDIEndpointRef \(self) - uniqueId: \(self.uniqueId.asHex) name: \(self.displayName)>"
  }
}
