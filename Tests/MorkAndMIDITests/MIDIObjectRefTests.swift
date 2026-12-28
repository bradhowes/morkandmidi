// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

extension CoreMIDITests {

  /// A `final class` rather than a `struct` so that `deinit` can dispose of the MIDI client created in `init`.
  final class MIDIObjectRefTests {

    let clientName = "TestClient"
    var client: MIDIClientRef = .init()

    init() {
      let err = MIDIClientCreateWithBlock(clientName as CFString, &client, nil)
      #expect(err == noErr)
    }

    deinit {
      MIDIClientDispose(client)
    }

    @Test func `Unknown properties are empty`() {
      #expect(client.get("blahblahblah" as CFString) == "")
      let endpoint = MIDIEndpointRef()
      #expect(endpoint.name == "")
      #expect(endpoint.displayName == "")
      #expect(endpoint.manufacturer == "")
    }

    @Test func name() {
      #expect(client.name == clientName)
      client.name = "TestClient2"
      #expect(client.name == "TestClient2")
    }

    @Test func model() {
      #expect(client.model == "")
      client.model = "Model T"
      #expect(client.model == "Model T")
    }

    @Test func manufacturer() {
      #expect(client.manufacturer == "")
      client.manufacturer = "ApplePie"
      #expect(client.manufacturer == "ApplePie")
    }

    @Test(.requiresVirtualSources)
    func displayName() {
      let sourceName = "Source1"
      var source = MIDIEndpointRef()
      let err = MIDISourceCreateWithProtocol(client, sourceName as CFString, ._2_0, &source)
      #expect(err == noErr)
      #expect(source.displayName == "Source1")
    }

    @Test(.requiresVirtualSources)
    func `Unique IDs must be unique`() {
      let source1Name = "Source1"
      var source1 = MIDIEndpointRef()
      var err = MIDISourceCreateWithProtocol(client, source1Name as CFString, ._2_0, &source1)
      #expect(err == noErr)
      source1.uniqueId = 1
      #expect(source1.uniqueId == 1)

      let source2Name = "Source2"
      var source2 = MIDIEndpointRef()
      err = MIDISourceCreateWithProtocol(client, source2Name as CFString, ._2_0, &source2)
      #expect(err == noErr)
      source2.uniqueId = 1
      #expect(source2.uniqueId != 1)
      source2.uniqueId = 2
      #expect(source2.uniqueId == 2)
    }

    @Test func visibility() {
      var client = MIDIClientRef()
      let clientName = "TestClient"
      let err = MIDIClientCreateWithBlock(clientName as CFString, &client, nil)
      #expect(err == noErr)
      #expect(client.hidden == false)
      client.hidden = true
      #expect(client.hidden == true)
      client.hidden = false
      #expect(client.hidden == false)
    }
  }
}
