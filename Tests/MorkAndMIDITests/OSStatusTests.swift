// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

struct OSStatusTests {

  @Test func names() {
    #expect(noErr.tag == "OK")
    #expect(kMIDIInvalidClient.tag == "kMIDIInvalidClient")
    #expect(kMIDIInvalidPort.tag == "kMIDIInvalidPort")
    #expect(kMIDIWrongEndpointType.tag == "kMIDIWrongEndpointType")
    #expect(kMIDINoConnection.tag == "kMIDINoConnection")
    #expect(kMIDIUnknownEndpoint.tag == "kMIDIUnknownEndpoint")
    #expect(kMIDIUnknownProperty.tag == "kMIDIUnknownProperty")
    #expect(kMIDIWrongPropertyType.tag == "kMIDIWrongPropertyType")
    #expect(kMIDINoCurrentSetup.tag == "kMIDINoCurrentSetup")
    #expect(kMIDIMessageSendErr.tag == "kMIDIMessageSendErr")
    #expect(kMIDIServerStartErr.tag == "kMIDIServerStartErr")
    #expect(kMIDISetupFormatErr.tag == "kMIDISetupFormatErr")
    #expect(kMIDIWrongThread.tag == "kMIDIWrongThread")
    #expect(kMIDIObjectNotFound.tag == "kMIDIObjectNotFound")
    #expect(kMIDIIDNotUnique.tag == "kMIDIIDNotUnique")
    #expect(kMIDINotPermitted.tag == "kMIDINotPermitted")
    #expect(kMIDIMessageSendErr.tag == "kMIDIMessageSendErr")
    #expect(kMIDIUnknownError.tag == "???")
  }

  @Test func wasSuccessful() {
    #expect(noErr.wasSuccessful(log, "hello"))
    #expect(!kMIDIInvalidPort.wasSuccessful(log, "hello"))
  }
}

private let log: Logger = .init(category: "OSStatusTests")
