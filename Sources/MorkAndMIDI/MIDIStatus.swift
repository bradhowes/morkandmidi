// Copyright © 2026 Brad Howes. All rights reserved.

import CoreMIDI
import Observation

/**
 Main-actor, observable mirror of the connection state of a `MIDI` instance, suitable for driving SwiftUI views or
 other UI. Obtain one from `MIDI.status`. Values are updated asynchronously on the main actor shortly after the
 underlying state changes. Properties are only assigned when their values change, so observers are not woken needlessly.
 */
@MainActor
@Observable
public final class MIDIStatus {
  /// The unique IDs of the source endpoints that are connected to the input port.
  public private(set) var activeConnections = Set<MIDIUniqueID>()
  /// The last channel found in a MIDI message from each endpoint.
  public private(set) var channels = [MIDIUniqueID: Int]()
  /// The last MIDI v2 group found in a MIDI message from each endpoint.
  public private(set) var groups = [MIDIUniqueID: Int]()

  nonisolated init() {}

  func update(activeConnections: Set<MIDIUniqueID>, channels: [MIDIUniqueID: Int], groups: [MIDIUniqueID: Int]) {
    if self.activeConnections != activeConnections { self.activeConnections = activeConnections }
    if self.channels != channels { self.channels = channels }
    if self.groups != groups { self.groups = groups }
  }
}
