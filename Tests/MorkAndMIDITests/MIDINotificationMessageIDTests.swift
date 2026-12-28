// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

struct MIDINotificationMessageIDTests {

  @Test func names() {
    #expect(MIDINotificationMessageID.msgSetupChanged.tag == "msgSetupChanged")
    #expect(MIDINotificationMessageID.msgObjectAdded.tag == "msgObjectAdded")
    #expect(MIDINotificationMessageID.msgObjectRemoved.tag == "msgObjectRemoved")
    #expect(MIDINotificationMessageID.msgPropertyChanged.tag == "msgPropertyChanged")
    #expect(MIDINotificationMessageID.msgIOError.tag == "msgIOError")
    #expect(MIDINotificationMessageID.msgThruConnectionsChanged.tag == "msgThruConnectionsChanged")
    #expect(MIDINotificationMessageID.msgSerialPortOwnerChanged.tag == "msgSerialPortOwnerChanged")
  }
}
