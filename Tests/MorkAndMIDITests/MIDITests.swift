// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

#if os(macOS)
extension CoreMIDITests {

  struct MIDITests: MIDITestSuite {

    let harness: MIDIHarness

    init() async {
      harness = await MIDIHarness()
    }

    @Test func `Empty client name`() {
      midi = MIDI(configuration: .init(clientName: "", uniqueId: uniqueId, midiProto: .legacy))
      #expect(midi.configuration.clientName.isEmpty)
    }

    @Test func `Initial state before start`() {
      createMIDIWithoutStarting()
      #expect(midi.channels.isEmpty)
      #expect(midi.groups.isEmpty)
      #expect(midi.activeConnections.isEmpty)
      #expect(midi.sourceConnections.allSatisfy { !$0.connected })
      #expect(!midi.isRunning)
      #expect(midi.model == "")
      #expect(midi.manufacturer == "")
      #expect(midi.enableNetworkConnections)
    }

    @Test func `Initial state after start`() async {
      midi.stop()
      #expect(!midi.isRunning)
      midi.start()
      #expect(midi.inputPort != MIDIPortRef())
      #expect(midi.channels.isEmpty)
      #expect(midi.groups.isEmpty)
      #expect(midi.isRunning)
    }

    @Test func `Start stop start succeeds`() async {
      _ = midi.createClient()
      _ = midi.createInputPort()
      midi.stop()
      #expect(!midi.isRunning)
      await waitUntil(timeout: .seconds(5)) { !midi.status.isRunning }
      #expect(midi.start())
      #expect(midi.isRunning)
      await waitUntil(timeout: .seconds(5)) { midi.status.isRunning }
    }

    @Test func `Creating client once`() {
      _ = midi.createClient()
      #expect(midi.isRunning)
    }

    @Test func `Creating input port once`() {
      _ = midi.createInputPort()
      #expect(midi.isRunning)
    }

    @Test func manufacturerProperty() {
      midi.manufacturer = "B-Ray Software"
      #expect(midi.manufacturer == "B-Ray Software")
      #expect(midi.inputPort.manufacturer == midi.manufacturer)
    }

    @Test func modelProperty() {
      midi.model = "SoundFonts"
      #expect(midi.model == "SoundFonts")
      #expect(midi.inputPort.model == midi.model)
    }

    @Test func enableNetworkConnections() {
      let mns = MIDINetworkSession.default()
      // As a package, this test has no effect on MIDINetworkSession.
      midi.enableNetworkConnections = true
      #expect(mns.connectionPolicy == .noOne)
      midi.enableNetworkConnections = false
      #expect(mns.connectionPolicy == .noOne)
    }

    @Test func `Stop resets state`() async {
      let outputUniqueId: MIDIUniqueID = 998871

      let outputPort = midi.createOutputPort(uniqueId: outputUniqueId)
      await waitUntil(timeout: .seconds(10)) { midi.activeConnections.contains(outputUniqueId) }

      #expect(midi.activeConnections.contains(outputUniqueId))
      #expect(midi.sourceConnections.filter { $0.connected == true && $0.uniqueId == outputUniqueId }.count == 1)

      let packetBuilder = MIDIEventList.Builder(inProtocol: ._2_0,
                                                wordSize: MemoryLayout<MIDIEventList>.size / MemoryLayout<UInt32>.stride)
      packetBuilder.append(timestamp: mach_absolute_time(), words: [UInt32(0x21_91_60_7F)])
      packetBuilder.append(timestamp: mach_absolute_time(), words: [UInt32(0x21_81_60_00)])

      _ = packetBuilder.withUnsafePointer {
        MIDIReceivedEventList(outputPort, $0)
      }

      await waitUntil(timeout: .seconds(10)) { !midi.channels.isEmpty }

      #expect(midi.channels != [:])
      #expect(midi.groups != [:])

      // Stopping drops every connection
      await waitFor(.disconnected(outputUniqueId)) {
        midi.stop()
      }

      #expect(midi.activeConnections.isEmpty)
      #expect(midi.sourceConnections.allSatisfy { !$0.connected })
      #expect(midi.channels.isEmpty)
      #expect(midi.groups.isEmpty)
    }

    @Test func `Disconnect when source goes away`() async {
      await createSource1()
      await createSource2()

      await waitUntil(timeout: .seconds(10)) { midi.activeConnections.contains(source1.uniqueId) }
      await waitUntil(timeout: .seconds(10)) { midi.activeConnections.contains(source2.uniqueId) }
      let connected = midi.sourceConnections.filter { $0.connected }.count
      #expect(connected >= 2)

      MIDIEndpointDispose(source1)
      await waitUntil(timeout: .seconds(10)) { !midi.activeConnections.contains(source1.uniqueId) }
      #expect(midi.sourceConnections.filter { $0.connected }.count == connected - 1)
      midi.disconnect(from: source1.uniqueId)

      midi.disconnect(from: source2.uniqueId)
      MIDIEndpointDispose(source2)
      await waitUntil(timeout: .seconds(10)) { !midi.activeConnections.contains(source2.uniqueId) }
      #expect(midi.sourceConnections.filter { $0.connected }.count == connected - 2)
    }

    @Test func `Connect to and disconnect from`() async {
      await createSource2()
      let uniqueId = source2.uniqueId
      await waitUntil(timeout: .seconds(10)) { midi.activeConnections.contains(uniqueId) }
      midi.disconnect(from: uniqueId)
      await waitUntil(timeout: .seconds(10)) { !midi.activeConnections.contains(uniqueId) }
      #expect(midi.connect(to: uniqueId))
      await waitUntil(timeout: .seconds(10)) { midi.activeConnections.contains(uniqueId) }
    }

    @Test func `Starting multiple times is OK`() async {
      midi.start()
      midi.start()
      await createSource2()
      let uniqueId = source2.uniqueId
      await waitUntil(timeout: .seconds(10)) { midi.activeConnections.contains(uniqueId) }
    }

    @Test func `Connecting twice fails`() async {
      midi.start()
      await createSource2()
      let uniqueId = source2.uniqueId
      await waitUntil(timeout: .seconds(10)) { midi.activeConnections.contains(uniqueId) }
      #expect(!midi.connect(to: uniqueId))
    }

    @Test func `Connect ignores unknown unique ID`() {
      let uniqueId = source2.uniqueId + 12123838
      #expect(!midi.connect(to: uniqueId))
    }

    @Test func `Disconnect ignores unknown unique ID`() async {
      await createSource2()
      await waitUntil(timeout: .seconds(10)) { midi.activeConnections.contains(source2.uniqueId) }
      midi.disconnect(from: source2.uniqueId)
      midi.disconnect(from: source2.uniqueId)
    }
  }
}
#endif
