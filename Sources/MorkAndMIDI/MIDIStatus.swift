// Copyright © 2026 Brad Howes. All rights reserved.

import CoreMIDI
import Observation

/**
 Main-actor, observable mirror of the connection state of a `MIDI` instance, suitable for driving SwiftUI views or
 other UI. Obtain one from `MIDI.status`. Values are updated asynchronously on the main actor shortly after the
 underlying state changes. Properties are only assigned when their values change, so observers are not woken needlessly.

 For a record of each change as it happens, use `MIDI.connectionEvents()`.
 */
@MainActor
@Observable
public final class MIDIStatus {
  /// True while the `MIDI` instance is started and accepting messages.
  public private(set) var isRunning = false
  /// Every source endpoint known to CoreMIDI, with its name, whether it is connected, and the last channel and group
  /// found in its messages.
  public private(set) var sources = [MIDI.SourceConnectionState]()
  /// The unique IDs of the source endpoints that are connected to the input port.
  public private(set) var activeConnections = Set<MIDIUniqueID>()
  /// The last channel found in a MIDI message from each endpoint.
  public private(set) var channels = [MIDIUniqueID: UInt4]()
  /// The last MIDI v2 group found in a MIDI message from each endpoint.
  public private(set) var groups = [MIDIUniqueID: UInt4]()

  nonisolated init() {}

  func update(isRunning: Bool, activeConnections: Set<MIDIUniqueID>, channels: [MIDIUniqueID: UInt4],
              groups: [MIDIUniqueID: UInt4], sources: [MIDI.SourceConnectionState]) {
    if self.isRunning != isRunning { self.isRunning = isRunning }
    if self.activeConnections != activeConnections { self.activeConnections = activeConnections }
    if self.channels != channels { self.channels = channels }
    if self.groups != groups { self.groups = groups }
    if self.sources != sources { self.sources = sources }
  }
}
