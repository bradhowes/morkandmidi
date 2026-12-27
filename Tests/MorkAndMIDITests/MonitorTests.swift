// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Observation
import XCTest

class MonitorTests: MIDITestCase {

  override func setUpMIDITest() {
    super.setUpMIDITest()
  }

  override func tearDownMIDITest() {
    super.tearDownMIDITest()
  }

  func testDidInitialize() {
    midi.stop()
    doAndWaitFor(expected: .didInitialize) {
      midi.start()
    }
  }

  func testWillUninitialize() {
    createMIDIWithoutStarting()
    doAndWaitFor(expected: .willUninitialize) {
      midi = nil
    }
  }

  func testDidCreateInputPort() {
    createMIDIWithoutStarting()
    doAndWaitFor(expected: .didCreateInputPort) {
      midi.start()
    }
  }

  func testWIllDeleteInputPort() {
    doAndWaitFor(expected: .willDeleteInputPort) {
      midi.stop()
    }
  }

  func testWillUpdateConnections() throws {
    try requireVirtualSources()
    createSource1()
    checkUntil(elapsed: 10) { midi.activeConnections.contains(source1.uniqueId) }
    doAndWaitFor(expected: .willUpdateConnections) {
      MIDIEndpointDispose(source1)
      source1 = .init()
    }
    checkUntil(elapsed: 10) { !midi.activeConnections.contains(source1.uniqueId) }
  }

  func testConnectionFilter() throws {
    try requireVirtualSources()
    createSource1()
    createSource2()

    midi.stop()
    createMIDIWithoutStarting()

    let allowed = uniqueId + 1
    midi.connectionFilter = { $0 == allowed }

    midi.start()

    checkUntil(elapsed: 5.0) { midi.activeConnections.contains(uniqueId + 1) }
    XCTAssertFalse(midi.activeConnections.contains(uniqueId + 2))
  }

  func testDidSeeOnlyReportsChanges() {
    let monitor = TestMonitor()
    midi.monitor = monitor
    let source: MIDIUniqueID = 5_551_212

    midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 2)
    midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 2)
    midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 3)
    midi.updateEndpointInfo(uniqueId: source, group: 1, channel: 3)

    // Deliveries are queued on the main queue; let them drain.
    checkUntil(elapsed: 5.0) { monitor.didSeeValues.count >= 2 }
    delay(sec: 0.2)
    XCTAssertEqual(monitor.didSeeValues.map(\.channel), [2, 3])
  }

  func testStatusMirrorsState() throws {
    try requireVirtualSources()
    createSource1()
    let source = source1.uniqueId
    checkUntil(elapsed: 5.0) { midi.status.activeConnections.contains(source) }

    midi.updateEndpointInfo(uniqueId: source, group: 4, channel: 5)
    checkUntil(elapsed: 5.0) { midi.status.channels[source] == 5 }
    XCTAssertEqual(midi.status.groups[source], 4)

    midi.stop()
    checkUntil(elapsed: 5.0) { midi.status.activeConnections.isEmpty }
    XCTAssertTrue(midi.status.channels.isEmpty)
    XCTAssertTrue(midi.status.groups.isEmpty)
  }

  func testStatusNotifiesObservers() {
    let changed = expectation(description: "status changed")
    withObservationTracking {
      _ = midi.status.channels
    } onChange: {
      changed.fulfill()
    }
    midi.updateEndpointInfo(uniqueId: 5_551_213, group: 0, channel: 9)
    wait(for: [changed], timeout: 5.0)
  }

  func testSourceConnections() {
//    createSource1()
//    createSource2()
//
//    midi.stop()
//    createMIDIWithoutStarting()
//
//    doAndWaitFor(expected: .didConnectTo) {
//      midi.start()
//    }
//
//    for each in midi.sourceConnections {
//      print(each.uniqueId, each.displayName, each.connected, each.channel ?? -1, each.group ?? -1)
//    }
//
//    doAndWaitFor(expected: .didUpdateConnections) {
//      MIDIEndpointDispose(source1)
//      source1 = .init()
//      MIDIEndpointDispose(source2)
//      source2 = .init()
//    }
//
//    for each in midi.sourceConnections {
//      print(each.uniqueId, each.displayName, each.connected, each.channel ?? -1, each.group ?? -1)
//    }
  }

  func testDidUpdateConnections() throws {
    try requireVirtualSources()
    createSource1()
    doAndWaitFor(expected: .didUpdateConnections) {
      MIDIEndpointDispose(source1)
      source1 = .init()
    }
  }

  func testEmptyClientName() throws {
    try requireVirtualSources()
    midi = .init(clientName: "", uniqueId: 123, midiProto: .legacy)
    midi.start()
    createSource1()
    checkUntil(elapsed: 5.0) { midi.activeConnections.contains(source1.uniqueId) }

    let packetBuilder = MIDIPacketList.Builder(byteSize: MemoryLayout<MIDIPacketList>.size / MemoryLayout<UInt8>.stride)
    packetBuilder.append(timestamp: mach_absolute_time(), data: [UInt8(0x81), UInt8(0x64), UInt8(0x65)])
    packetBuilder.append(timestamp: mach_absolute_time(), data: [UInt8(0x91), UInt8(0x64), UInt8(0x65)])

    XCTAssertTrue(midi.channels.isEmpty)
    _ = packetBuilder.withUnsafePointer {
      MIDIReceived(source1, $0)
    }

    checkUntil(elapsed: 5.0) { midi.channels[source1.uniqueId] != nil }
  }

  final class DummyMonitor: MorkAndMIDI.MonitorWithDefaults {}

  func testMonitorProtocolDefaultStubs() {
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
