// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI

extension MIDINotificationMessageID {

  /// String representations of MIDINotificationMessageID enum values
  public var tag: String {
    switch self {
    case .msgSetupChanged: "msgSetupChanged"
    case .msgObjectAdded: "msgObjectAdded"
    case .msgObjectRemoved: "msgObjectRemoved"
    case .msgPropertyChanged: "msgPropertyChanged"
    case .msgIOError: "msgIOError"
    case .msgThruConnectionsChanged: "msgThruConnectionsChanged"
    case .msgSerialPortOwnerChanged: "msgSerialPortOwnerChanged"
    case .msgInternalStart: "msgInternalStart"
    @unknown default: "?"
    }
  }
}
