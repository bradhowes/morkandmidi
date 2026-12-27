// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI

extension MIDIEndpointRef {

  /// The endpoint value encoded as a CoreMIDI `connRefCon` pointer. The pointer is never dereferenced; it just carries
  /// the endpoint's bits, so there is no allocation to manage and nothing non-`Sendable` to share across threads.
  var refCon: UnsafeMutableRawPointer? { UnsafeMutableRawPointer(bitPattern: UInt(self)) }

  /**
   Recover an endpoint value from a `connRefCon` pointer created by `refCon`.

   - parameter refCon: the pointer given to a CoreMIDI read block
   */
  init(refCon: UnsafeRawPointer) { self.init(truncatingIfNeeded: UInt(bitPattern: refCon)) }

  var asHex: String { String(format: "0x%08X", self) }

  var logInfo: String {
    "<MIDIEndpointRef \(self) - uniqueId: \(self.uniqueId.asHex) name: \(self.displayName)>"
  }
}
