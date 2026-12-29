// Copyright © 2023-2026 Brad Howes. All rights reserved.
@testable import MorkAndMIDI
import CoreMIDI
import Testing

/**
 Parent of every suite that talks to CoreMIDI. Those suites share process-wide CoreMIDI state -- virtual sources, fixed
 unique IDs, and connection notifications that reach every running `MIDI` instance -- so they must not run in parallel
 with each other. `.serialized` applies to all suites and tests nested within this one.
 */
@Suite(.serialized)
struct CoreMIDITests {}

/**
 Per-test CoreMIDI fixture. Creating one builds a `MIDI` instance and starts it. Destroying it disposes of any virtual
 sources and stops the `MIDI` instance.

 It is main-actor isolated because `MIDI.start()` and `MIDI.status` are. CoreMIDI delivers its client notifications on
 the main run loop, and `status` is updated on the main queue, so the waiting methods here suspend rather than block.
 */
@MainActor
final class MIDIHarness {

  let uniqueId: MIDIUniqueID = 987_654
  var midi: MIDI!
  var client: MIDIClientRef = .init()
  var source1: MIDIEndpointRef = .init()
  var source2: MIDIEndpointRef = .init()
  let recorder = EventRecorder()

  init() async {
    // Probe for virtual source support before any `MIDI` instance exists so the probe's temporary source does not
    // trigger connection updates within a test.
    _ = virtualSourcesAllowed
    createMIDIWithoutStarting()
    #expect(throws: Never.self) { try midi.start() }
    await waitUntil(timeout: .seconds(30)) { midi.status.isRunning }
  }

  isolated deinit {
    if client != .init() { MIDIClientDispose(client) }
    if midi != nil {
      midi.stop()
      midi.onEvent = nil
    }
  }

  func createMIDIWithoutStarting(clientName: String = "MIDIHarness", midiProto: MIDIProto = .v2_0) {
    if midi != nil {
      midi.stop()
      midi = nil
    }
    midi = MIDI(configuration: .init(clientName: clientName, uniqueId: uniqueId, midiProto: midiProto))
    recorder.attach(to: midi)
  }

  func createSource1(midiProtocol: MIDIProtocolID = ._2_0) async {
    guard source1 == .init() else { return }
    source1 = await createSource(name: "Source1", uniqueId: uniqueId + 1, midiProtocol: midiProtocol)
  }

  func createSource2(midiProtocol: MIDIProtocolID = ._2_0) async {
    guard source2 == .init() else { return }
    source2 = await createSource(name: "Source2", uniqueId: uniqueId + 2, midiProtocol: midiProtocol)
  }

  /**
   Start watching the connection events of `midi`, run `body`, and then wait until `expected` is seen. Records an issue
   if the event does not arrive within `timeout`.

   - parameter expected: the connection event to wait for
   - parameter timeout: how long to wait for the event
   - parameter body: the action that should cause the event
   - returns: the value returned by `body`
   */
  @discardableResult
  func waitFor<T>(
    _ expected: MIDI.ConnectionEvent,
    timeout: Duration = .seconds(10),
    fileID: String = #fileID,
    filePath: String = #filePath,
    line: Int = #line,
    column: Int = #column,
    _ body: () -> T
  ) async -> T {
    let sourceLocation = SourceLocation(fileID: fileID, filePath: filePath, line: line, column: column)
    let events = midi.connectionEvents()
    let value = body()

    // Race the expected event against the timeout.
    let seen = await withTaskGroup(of: Bool.self) { group in
      group.addTask {
        for await event in events where event == expected { return true }
        return false
      }
      group.addTask {
        try? await Task.sleep(for: timeout)
        return false
      }
      let first = await group.next() ?? false
      group.cancelAll()
      return first
    }

    if !seen {
      Issue.record("Timed out after \(timeout) waiting for \(expected)", sourceLocation: sourceLocation)
    }
    return value
  }

  /**
   Wait until `condition` is true, checking every `pause`. Records an issue if it does not become true within `timeout`.

   - parameter timeout: how long to wait for the condition
   - parameter pause: how long to wait between checks
   - parameter condition: the condition to wait for
   */
  func waitUntil(
    timeout: Duration,
    pause: Duration = .milliseconds(100),
    fileID: String = #fileID,
    filePath: String = #filePath,
    line: Int = #line,
    column: Int = #column,
    _ condition: () -> Bool
  ) async {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
      guard ContinuousClock.now < deadline else {
        Issue.record("Condition not met within \(timeout)",
                     sourceLocation: SourceLocation(fileID: fileID, filePath: filePath, line: line, column: column))
        return
      }
      do {
        try await Task.sleep(for: pause)
      } catch {
        return // cancelled
      }
    }
  }
}

private extension MIDIHarness {

  func createClient() {
    guard client == .init() else { return }
    #expect(MIDIClientCreateWithBlock("TestSource" as CFString, &client, nil) == noErr)
  }

  /// Create a virtual source and wait until `midi` has connected to it
  func createSource(name: String, uniqueId: MIDIUniqueID, midiProtocol: MIDIProtocolID) async -> MIDIEndpointRef {
    createClient()
    var source = MIDIEndpointRef()
    await waitFor(.connected(uniqueId), timeout: .seconds(30)) {
      #expect(MIDISourceCreateWithProtocol(client, name as CFString, midiProtocol, &source) == noErr)
      source.uniqueId = uniqueId
    }
    return source
  }
}

/**
 Adopted by suites that own a `MIDIHarness`. Forwards the harness state and helpers so test bodies can refer to `midi`,
 `source1`, `waitFor(_:)`, etc. directly.
 */
@MainActor
protocol MIDITestSuite {
  var harness: MIDIHarness { get }
}

extension MIDITestSuite {

  var uniqueId: MIDIUniqueID { harness.uniqueId }
  var recorder: EventRecorder { harness.recorder }

  var midi: MIDI! {
    get { harness.midi }
    nonmutating set { harness.midi = newValue }
  }

  var source1: MIDIEndpointRef {
    get { harness.source1 }
    nonmutating set { harness.source1 = newValue }
  }

  var source2: MIDIEndpointRef {
    get { harness.source2 }
    nonmutating set { harness.source2 = newValue }
  }

  func createMIDIWithoutStarting(midiProto: MIDIProto = .v2_0) {
    harness.createMIDIWithoutStarting(midiProto: midiProto)
  }

  func createSource1(midiProtocol: MIDIProtocolID = ._2_0) async {
    await harness.createSource1(midiProtocol: midiProtocol)
  }

  func createSource2(midiProtocol: MIDIProtocolID = ._2_0) async {
    await harness.createSource2(midiProtocol: midiProtocol)
  }

  @discardableResult
  func waitFor<T>(
    _ expected: MIDI.ConnectionEvent,
    timeout: Duration = .seconds(10),
    fileID: String = #fileID,
    filePath: String = #filePath,
    line: Int = #line,
    column: Int = #column,
    _ body: () -> T
  ) async -> T {
    await harness.waitFor(expected, timeout: timeout, fileID: fileID, filePath: filePath, line: line, column: column,
                          body)
  }

  func waitUntil(
    timeout: Duration,
    fileID: String = #fileID,
    filePath: String = #filePath,
    line: Int = #line,
    column: Int = #column,
    _ condition: () -> Bool
  ) async {
    await harness.waitUntil(timeout: timeout, fileID: fileID, filePath: filePath, line: line, column: column,
                            condition)
  }
}
