// Copyright © 2021-2026 Brad Howes. All rights reserved.
import os
@testable import MorkAndMIDI
import CoreMIDI
import Foundation
import Testing

/// Test monitor. Conforming to `Monitor` makes it `@MainActor`, so its state needs no locking.
internal final class TestMonitor: Monitor {

  typealias Fulfiller = @Sendable () -> Void

  enum ExpectationKind: CustomStringConvertible, Equatable, Hashable {
    case didInitialize
    case willUninitialize
    case didCreateInputPort
    case willDeleteInputPort
    case didStart
    case didStop
    case didConnectTo
    case willUpdateConnections
    case didUpdateConnections
    case didSee

    var description: String {
      switch self {
      case .didInitialize: return "didInitialize"
      case .willUninitialize: return "willUnitialize"
      case .didCreateInputPort: return "didCreateInputPort"
      case .willDeleteInputPort: return "willDeleteInputPort"
      case .didStart: return "didStart"
      case .didStop: return "didStop"
      case .didConnectTo: return "didConnectTo"
      case .willUpdateConnections: return "willUpdateConnections"
      case .didUpdateConnections: return "didUpdateConnections"
      case .didSee: return "didSee"
      }
    }
  }

  let expected: ExpectationKind?
  let fulfiller: Fulfiller?

  private(set) var didConnectToValues = [MIDIUniqueID]()
  private(set) var didSeeValues = [(uniqueId: MIDIUniqueID, group: Int, channel: Int)]()
  /// Number of times the `expected` event has been seen. Used to detect over-fulfillment.
  private(set) var fulfillmentCount = 0

  init() {
    self.expected = nil
    self.fulfiller = nil
  }

  init(expected: ExpectationKind, fulfiller: @escaping Fulfiller) {
    self.expected = expected
    self.fulfiller = fulfiller
  }

  func fulfill(_ kind: ExpectationKind) {
    guard kind == expected else { return }
    fulfillmentCount += 1
    fulfiller?()
  }
}

internal extension TestMonitor {

  func didInitialize() { fulfill(.didInitialize) }

  func willUninitialize() { fulfill(.willUninitialize) }
  func didCreate(inputPort: MIDIPortRef) { fulfill(.didCreateInputPort) }
  func willDelete(inputPort: MIDIPortRef) { fulfill(.willDeleteInputPort) }
  func didStart() { fulfill(.didStart) }
  func didStop() { fulfill(.didStop) }
  func willUpdateConnections() { fulfill(.willUpdateConnections) }

  func didConnect(to uniqueId: MIDIUniqueID) {
    didConnectToValues.append(uniqueId)
    fulfill(.didConnectTo)
  }

  func didUpdateConnections(connected: [MIDIEndpointRef], disappeared: [MIDIUniqueID]) {
    fulfill(.didUpdateConnections)
  }

  func didSee(uniqueId: MIDIUniqueID, group: Int, channel: Int) {
    didSeeValues.append((uniqueId: uniqueId, group: group, channel: channel))
    fulfill(.didSee)
  }
}

/// True if this process may create virtual MIDI sources. On iOS, CoreMIDI only allows that for apps that declare the
/// `audio` background mode; a Swift package test bundle has no Info.plist to declare it, so creation fails with
/// `kMIDINotPermitted`. Evaluated once by probing with a temporary client and source.
///
/// CoreMIDI delivers client notifications on the run loop of the thread that created the *first* client in the process
/// (see `MIDIClientCreate` in MIDIServices.h). This probe is usually that first client, and Swift Testing evaluates
/// trait conditions on a background thread whose run loop never runs -- if the probe ran there, no `MIDI` instance would
/// ever see a setup change. So always probe on the main thread.
let virtualSourcesAllowed: Bool = Thread.isMainThread ? probeVirtualSources() : DispatchQueue.main.sync {
  probeVirtualSources()
}

private func probeVirtualSources() -> Bool {
  var client = MIDIClientRef()
  guard MIDIClientCreateWithBlock("VirtualSourceProbe" as CFString, &client, nil) == noErr else { return false }
  defer { MIDIClientDispose(client) }
  var source = MIDIEndpointRef()
  let err = MIDISourceCreateWithProtocol(client, "VirtualSourceProbe" as CFString, ._2_0, &source)
  if err == noErr { MIDIEndpointDispose(source) }
  return err != kMIDINotPermitted
}

extension Trait where Self == ConditionTrait {

  /// Skip a test or suite if virtual MIDI sources cannot be created (e.g. when running in the iOS simulator).
  static var requiresVirtualSources: Self {
    .enabled(if: virtualSourcesAllowed, """
      Creating virtual MIDI sources is not permitted (kMIDINotPermitted). On iOS this requires the 'audio' \
      background mode, which a Swift package test bundle cannot declare.
      """)
  }
}
