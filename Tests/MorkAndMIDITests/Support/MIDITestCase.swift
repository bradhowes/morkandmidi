// Copyright © 2023-2026 Brad Howes. All rights reserved.
import os
@testable import MorkAndMIDI
import CoreMIDI
import XCTest

/**
 Base class for tests that use a `MIDI` instance. It is main-actor isolated because `MIDI.start()` and the `Monitor`
 protocol are. XCTest declares `setUp` and `tearDown` as nonisolated but always runs them on the main thread, so they
 hop onto the main actor with `MainActor.assumeIsolated` and call `setUpMIDITest` / `tearDownMIDITest`, which
 subclasses override instead.
 */
@MainActor
class MIDITestCase: XCTestCase {

  let uniqueId: MIDIUniqueID = 987_654
  var midi: MIDI!
  var client: MIDIClientRef = .init()
  var source1: MIDIEndpointRef = .init()
  var source2: MIDIEndpointRef = .init()
  var receiver: TestReceiver!
  var monitor: TestMonitor!

  /// Subclasses whose tests all need virtual MIDI sources return `true` so that every test is skipped where they
  /// cannot be created (see `requireVirtualSources()`).
  nonisolated class var requiresVirtualSources: Bool { false }

  nonisolated override func setUpWithError() throws {
    try super.setUpWithError()
    // Probe for virtual source support before any `MIDI` instance exists so the probe's temporary source does not
    // trigger connection updates within a test.
    _ = virtualSourcesAllowed
    if Self.requiresVirtualSources { try requireVirtualSources() }
    // XCTest invokes `setUp` on the main thread, so `self` never actually leaves the main actor.
    nonisolated(unsafe) let this = self
    MainActor.assumeIsolated { this.setUpMIDITest() }
  }

  nonisolated override func tearDown() {
    // XCTest invokes `tearDown` on the main thread, so `self` never actually leaves the main actor.
    nonisolated(unsafe) let this = self
    MainActor.assumeIsolated { this.tearDownMIDITest() }
    super.tearDown()
  }

  func setUpMIDITest() {
    client = .init()
    source1 = .init()
    source2 = .init()
    receiver = TestReceiver()
    monitor = TestMonitor()
    createMIDIWithoutStarting()
    doAndWaitFor(expected: .didUpdateConnections) { _, _ in
      self.midi.start()
    }
  }

  func tearDownMIDITest() {
    if client != .init() { MIDIClientDispose(client) }
    if midi != nil {
      midi.stop()
      midi.monitor = nil
      midi.receiver = nil
    }
    midi = nil
    monitor = nil
    receiver = nil
    client = .init()
    source1 = .init()
    source2 = .init()
  }

  func createMIDIWithoutStarting(clientName: String = "MIDITestCase'", midiProto: MIDIProto = .v2_0) {
    if midi != nil {
      midi.stop()
      midi = nil
    }
    midi = MIDI(clientName: clientName, uniqueId: uniqueId, midiProto: midiProto)
    midi.monitor = monitor
    midi.receiver = receiver
  }

  func createClient() {
    guard client == .init() else { return }
    XCTAssertEqual(MIDIClientCreateWithBlock("TestSource" as CFString, &client, nil), noErr)
  }

  func createSource1(midiProtocol: MIDIProtocolID = ._2_0) {
    guard source1 == .init() else { return }
    createClient()
    doAndWaitFor(expected: .didUpdateConnections) { _, _ in
      XCTAssertEqual(MIDISourceCreateWithProtocol(self.client, "Source1" as CFString, midiProtocol,
                                                  &self.source1), noErr)
      source1.uniqueId = self.uniqueId + 1
    }
  }

  func createSource2(midiProtocol: MIDIProtocolID = ._2_0) {
    guard source2 == .init() else { return }
    createClient()
    doAndWaitFor(expected: .didUpdateConnections) { _, _ in
      XCTAssertEqual(MIDISourceCreateWithProtocol(self.client, "Source2" as CFString, midiProtocol,
                                                  &self.source2), noErr)
      source2.uniqueId = self.uniqueId + 2
    }
  }

  @discardableResult
  func doAndWaitFor<T>(expected: TestMonitor.ExpectationKind, duration: Double = 10.0, block: () -> T) -> T {
    let expectation = expectation(description: expected.description)
    let monitor = TestMonitor(expected: expected) { expectation.fulfill() }
    midi.monitor = monitor
    let value = block()
    wait(for: [expectation], timeout: duration)
    return value
  }

  @discardableResult
  func doAndWaitFor<T>(expected: TestMonitor.ExpectationKind, duration: Double = 30.0,
                       block: (TestMonitor, XCTestExpectation) -> T) -> T {
    let expectation = expectation(description: expected.description)
    expectation.assertForOverFulfill = switch expected {
    case .didUpdateConnections, .didSee, .willUpdateConnections: false
    default: true
    }
    let monitor = TestMonitor(expected: expected) {
      expectation.fulfill()
    }
    midi.monitor = monitor
    let value = block(monitor, expectation)
    wait(for: [expectation], timeout: duration)
    return value
  }
}
