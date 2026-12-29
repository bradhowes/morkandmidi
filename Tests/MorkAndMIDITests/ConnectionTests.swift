// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Observation
import Testing

extension CoreMIDITests {

  /// Tests of `MIDI.status` and `MIDI.connectionEvents()`
  struct ConnectionTests: MIDITestSuite {

    let harness: MIDIHarness

    init() async {
      harness = await MIDIHarness()
    }

    /**
     Collect connection events from a stream until `count` have arrived or `timeout` passes.

     - parameter stream: the stream to read
     - parameter count: the number of events to collect
     - parameter timeout: how long to wait
     - returns: the events collected
     */
    func collect(_ stream: AsyncStream<MIDI.ConnectionEvent>, count: Int,
                 timeout: Duration = .seconds(5)) async -> [MIDI.ConnectionEvent] {
      await withTaskGroup(of: [MIDI.ConnectionEvent]?.self) { group in
        group.addTask {
          var events = [MIDI.ConnectionEvent]()
          for await event in stream {
            events.append(event)
            if events.count == count { break }
          }
          return events
        }
        group.addTask {
          try? await Task.sleep(for: timeout)
          return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first ?? []
      }
    }

    @Test func `Status reports running state`() async throws {
      await waitUntil(timeout: .seconds(5)) { midi.status.isRunning }
      midi.stop()
      await waitUntil(timeout: .seconds(5)) { !midi.status.isRunning }
      try midi.start()
      await waitUntil(timeout: .seconds(5)) { midi.status.isRunning }
    }

    @Test(.requiresVirtualSources)
    func `Connected event when a source appears`() async {
      // `createSource1` waits for the `connected` event itself, and records an issue if it does not arrive.
      await createSource1()
      #expect(midi.activeConnections.contains(source1.uniqueId))
    }

    @Test(.requiresVirtualSources)
    func `Disconnected event when a source goes away`() async {
      await createSource1()
      let uniqueId = source1.uniqueId
      await waitFor(.disconnected(uniqueId)) {
        MIDIEndpointDispose(source1)
        source1 = .init()
      }
      #expect(!midi.activeConnections.contains(uniqueId))
    }

    @Test(.requiresVirtualSources)
    func `Disconnect and connect events`() async {
      await createSource2()
      let uniqueId = source2.uniqueId
      await waitFor(.disconnected(uniqueId)) {
        midi.disconnect(from: uniqueId)
      }
      await waitFor(.connected(uniqueId)) {
        #expect(throws: Never.self) { try midi.connect(to: uniqueId) }
      }
    }

    @Test(.requiresVirtualSources)
    func connectionFilter() async throws {
      await createSource1()
      await createSource2()

      midi.stop()
      createMIDIWithoutStarting()

      let allowed = uniqueId + 1
      midi.connectionFilter = { $0 == allowed }

      try midi.start()

      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(uniqueId + 1) }
      #expect(!midi.activeConnections.contains(uniqueId + 2))
    }

    @Test func `Activity only reports changes`() async {
      let stream = midi.connectionEvents()
      let source: MIDIUniqueID = 5_551_212

      midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 2)
      midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 2)
      midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 3)
      midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 3)
      midi.updateEndpointInfo(uniqueId: source, group: 2, channel: 3)

      let events = await collect(stream, count: 3)
      let expected: [MIDI.ConnectionEvent] = [
        .activity(source, group: 1, channel: 2),
        .activity(source, group: 1, channel: 3),
        .activity(source, group: 2, channel: 3)
      ]
      #expect(events == expected)
    }

    @Test func `Activity without a group`() async {
      let stream = midi.connectionEvents()
      let source: MIDIUniqueID = 5_551_215

      midi.updateEndpointInfo(uniqueId: source, group: 2, channel: 3)
      midi.updateEndpointInfo(uniqueId: source, group: nil, channel: 3)
      midi.updateEndpointInfo(uniqueId: source, group: nil, channel: 3)

      let events = await collect(stream, count: 2)
      let expected: [MIDI.ConnectionEvent] = [
        .activity(source, group: 2, channel: 3),
        .activity(source, group: nil, channel: 3)
      ]
      #expect(events == expected)
      #expect(midi.groups[source] == nil)
      #expect(midi.channels[source] == 3)
    }

    @Test func `Each connection event stream is independent`() async {
      let first = midi.connectionEvents()
      let second = midi.connectionEvents()
      let source: MIDIUniqueID = 5_551_214
      midi.updateEndpointInfo(uniqueId: source, group: 0, channel: 1)
      let expected: [MIDI.ConnectionEvent] = [.activity(source, group: 0, channel: 1)]
      #expect(await collect(first, count: 1) == expected)
      #expect(await collect(second, count: 1) == expected)
    }

    @Test(.requiresVirtualSources)
    func `Connection event streams end when a connected MIDI goes away`() async {
      // With a live connection, this also checks that the connection's parser does not keep the `MIDI` instance alive.
      await createSource1()
      let stream = midi.connectionEvents()
      midi = nil
      let ended = await withTaskGroup(of: Bool.self) { group in
        group.addTask {
          for await _ in stream {}
          return true
        }
        group.addTask {
          try? await Task.sleep(for: .seconds(5))
          return false
        }
        let first = await group.next() ?? false
        group.cancelAll()
        return first
      }
      #expect(ended, "the MIDI instance was not deallocated")
    }

    @Test(.requiresVirtualSources)
    func `Stopping sends disconnected events`() async {
      await createSource1()
      await waitFor(.disconnected(source1.uniqueId)) {
        midi.stop()
      }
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

    @Test(.requiresVirtualSources)
    func `Status lists sources`() async {
      await createSource1()
      let uniqueId = source1.uniqueId
      midi.updateEndpointInfo(uniqueId: uniqueId, group: 3, channel: 7)
      await waitUntil(timeout: .seconds(5)) { midi.status.sources.first { $0.uniqueId == uniqueId }?.channel == 7 }

      let entry = midi.status.sources.first { $0.uniqueId == uniqueId }
      #expect(entry?.displayName == "Source1")
      #expect(entry?.connected == true)
      #expect(entry?.group == 3)

      await waitFor(.disconnected(uniqueId)) {
        midi.disconnect(from: uniqueId)
      }
      await waitUntil(timeout: .seconds(5)) {
        midi.status.sources.first { $0.uniqueId == uniqueId }?.connected == false
      }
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

    @Test(.requiresVirtualSources)
    func emptyClientName() async throws {
      midi = .init(configuration: .init(clientName: "", uniqueId: 123, midiProto: .legacy))
      try midi.start()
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
  }
}
