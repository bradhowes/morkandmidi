// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Observation
import Testing

extension CoreMIDITests {

  struct MonitorTests: MIDITestSuite {

    let harness: MIDIHarness

    init() async {
      harness = await MIDIHarness()
    }

    @Test func didInitialize() async {
      midi.stop()
      await waitFor(.didInitialize) {
        midi.start()
      }
    }

    @Test func willUninitialize() async {
      createMIDIWithoutStarting()
      await waitFor(.willUninitialize) {
        midi = nil
      }
    }

    @Test func didCreateInputPort() async {
      createMIDIWithoutStarting()
      await waitFor(.didCreateInputPort) {
        midi.start()
      }
    }

    @Test func willDeleteInputPort() async {
      await waitFor(.willDeleteInputPort) {
        midi.stop()
      }
    }

    @Test(.requiresVirtualSources)
    func willUpdateConnections() async {
      await createSource1()
      await waitUntil(timeout: .seconds(10)) { midi.activeConnections.contains(source1.uniqueId) }
      await waitFor(.willUpdateConnections) {
        MIDIEndpointDispose(source1)
        source1 = .init()
      }
      await waitUntil(timeout: .seconds(10)) { !midi.activeConnections.contains(source1.uniqueId) }
    }

    @Test(.requiresVirtualSources)
    func connectionFilter() async {
      await createSource1()
      await createSource2()

      midi.stop()
      createMIDIWithoutStarting()

      let allowed = uniqueId + 1
      midi.connectionFilter = { $0 == allowed }

      midi.start()

      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(uniqueId + 1) }
      #expect(!midi.activeConnections.contains(uniqueId + 2))
    }

    @Test func `didSee only reports changes`() async throws {
      let monitor = TestMonitor()
      midi.monitor = monitor
      let source: MIDIUniqueID = 5_551_212

      midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 2)
      midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 2)
      midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 3)
      midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 3)

      // Deliveries are queued on the main queue; let them drain.
      await waitUntil(timeout: .seconds(5)) { monitor.didSeeValues.count >= 2 }
      try await Task.sleep(for: .milliseconds(200))
      #expect(monitor.didSeeValues.map(\.channel) == [2, 3])
    }

    @Test(.requiresVirtualSources)
    func `Status mirrors state`() async {
      await createSource1()
      let source = source1.uniqueId
      await waitUntil(timeout: .seconds(5)) { midi.status.activeConnections.contains(source) }

      midi.updateEndpointInfo(uniqueId: source, group: 4, channel: 5)
      await waitUntil(timeout: .seconds(5)) { midi.status.channels[source] == 5 }
      #expect(midi.status.groups[source] == 4)

      midi.stop()
      await waitUntil(timeout: .seconds(5)) { midi.status.activeConnections.isEmpty }
      #expect(midi.status.channels.isEmpty)
      #expect(midi.status.groups.isEmpty)
    }

    @Test func `Status notifies observers`() async {
      let source: MIDIUniqueID = 5_551_213
      await confirmation("status changed") { changed in
        withObservationTracking {
          _ = midi.status.channels
        } onChange: {
          changed()
        }
        midi.updateEndpointInfo(uniqueId: source, group: 0, channel: 9)
        // `status` is updated asynchronously on the main actor, so wait for it before the confirmation is checked.
        await waitUntil(timeout: .seconds(5)) { midi.status.channels[source] == 9 }
      }
    }

    @Test func sourceConnections() {
//      createSource1()
//      createSource2()
//
//      midi.stop()
//      createMIDIWithoutStarting()
//
//      doAndWaitFor(expected: .didConnectTo) {
//        midi.start()
//      }
//
//      for each in midi.sourceConnections {
//        print(each.uniqueId, each.displayName, each.connected, each.channel ?? -1, each.group ?? -1)
//      }
//
//      doAndWaitFor(expected: .didUpdateConnections) {
//        MIDIEndpointDispose(source1)
//        source1 = .init()
//        MIDIEndpointDispose(source2)
//        source2 = .init()
//      }
//
//      for each in midi.sourceConnections {
//        print(each.uniqueId, each.displayName, each.connected, each.channel ?? -1, each.group ?? -1)
//      }
    }

    @Test(.requiresVirtualSources)
    func didUpdateConnections() async {
      await createSource1()
      await waitFor(.didUpdateConnections) {
        MIDIEndpointDispose(source1)
        source1 = .init()
      }
    }

    @Test(.requiresVirtualSources)
    func emptyClientName() async {
      midi = .init(configuration: .init(clientName: "", uniqueId: 123, midiProto: .legacy))
      midi.start()
      await createSource1()
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }

      let packetBuilder = MIDIPacketList.Builder(byteSize: MemoryLayout<MIDIPacketList>.size /
                                                 MemoryLayout<UInt8>.stride)
      packetBuilder.append(timestamp: mach_absolute_time(), data: [UInt8(0x81), UInt8(0x64), UInt8(0x65)])
      packetBuilder.append(timestamp: mach_absolute_time(), data: [UInt8(0x91), UInt8(0x64), UInt8(0x65)])

      #expect(midi.channels.isEmpty)
      _ = packetBuilder.withUnsafePointer {
        MIDIReceived(source1, $0)
      }

      await waitUntil(timeout: .seconds(5)) { midi.channels[source1.uniqueId] != nil }
    }

    final class DummyMonitor: MorkAndMIDI.MonitorWithDefaults {}

    @Test func `Monitor protocol default stubs`() {
      let dummy = DummyMonitor()
      dummy.didConnect(to: .init())
      dummy.didCreate(inputPort: .init())
      dummy.didInitialize()
      dummy.didSee(uniqueId: 1_234, group: 2, channel: 3)
      dummy.willDelete(inputPort: .init())
      dummy.willUninitialize()
      dummy.willUpdateConnections()
      dummy.didStart()
      dummy.didStop()
      dummy.didUpdateConnections(connected: [], disappeared: [])
    }
  }
}
