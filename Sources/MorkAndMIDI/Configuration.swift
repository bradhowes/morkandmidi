// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI
import Foundation
import os

/**
 The settings of a `MIDI` instance, fixed when it is created.
 */
public struct Configuration: Sendable, Equatable {
  /// The name of the MIDI client. It is visible in CoreMIDI queries.
  public var clientName: String
  /// The unique ID to use for the input port of the client
  public var uniqueId: MIDIUniqueID
  /// The Apple MIDI protocol / API to use
  public var midiProto: MIDIProto
  /// How long to ignore traffic from a newly-connected source
  public var quarantineDuration: Duration
  /// The maximum size in bytes of a SysEx payload. Larger payloads are dropped. Negative values are treated as zero,
  /// which disables receiving SysEx payloads. Storage for payloads of this size is reserved up front so that
  /// collecting a payload does not allocate memory: one buffer per connection for `MIDIProto.legacy`, and 16 SysEx7
  /// buffers plus `maxSysEx8PoolSize` SysEx8 buffers per connection otherwise.
  public var maxSysExSize: Int
  /// The maximum number of SysEx8 payloads that may be in progress at the same time per connection. Negative values
  /// are treated as zero.
  public var maxSysEx8PoolSize: Int
  /// The capacity of `MIDI.eventQueue`, rounded up to a power of two. If zero or less (the default), there is no
  /// queue.
  public var eventQueueCapacity: Int

  public init(
    clientName: String,
    uniqueId: MIDIUniqueID,
    midiProto: MIDIProto = .v1_0,
    quarantineDuration: Duration = .zero,
    maxSysExSize: Int = MIDI.defaultMaxSysExSize,
    maxSysEx8PoolSize: Int = MIDI.defaultMaxSysEx8PoolSize,
    eventQueueCapacity: Int = 0
  ) {
    self.clientName = clientName
    self.uniqueId = uniqueId
    self.midiProto = midiProto
    self.quarantineDuration = quarantineDuration
    self.maxSysExSize = maxSysExSize
    self.maxSysEx8PoolSize = maxSysEx8PoolSize
    self.eventQueueCapacity = eventQueueCapacity
  }
}
