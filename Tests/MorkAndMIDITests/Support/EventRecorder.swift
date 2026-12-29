// Copyright © 2021-2026 Brad Howes. All rights reserved.

import CoreMIDI
import os
@testable import MorkAndMIDI

/**
 Records the events delivered by a `MIDI` instance through its `onEvent` closure. Events arrive on CoreMIDI threads
 while tests read them on another thread, hence the lock.
 */
final class EventRecorder: Sendable {
  private let state = OSAllocatedUnfairLock<[MIDIEvent]>(initialState: [])

  /// The events received, in order
  var events: [MIDIEvent] { state.withLock { $0 } }
  /// The messages of the events received, in order
  var messages: [MIDIMessage] { events.map(\.message) }
  /// The groups of the events received, in order
  var groups: [UInt4] { events.map(\.group) }

  /// The payloads of the SysEx messages received, in order
  var sysExPayloads: [[UInt8]] {
    messages.compactMap {
      if case let .systemExclusive(data) = $0 { data } else { nil }
    }
  }

  /// The payloads of the SysEx8 messages received, in order
  var sysEx8Payloads: [[UInt8]] {
    messages.compactMap {
      if case let .systemExclusive8(_, data) = $0 { data } else { nil }
    }
  }

  /// Closure to install as `MIDI.onEvent`
  var handler: @Sendable (MIDIEvent) -> Void {
    { [self] event in state.withLock { $0.append(event) } }
  }

  /// Install this recorder as the `onEvent` closure of the given `MIDI` instance
  func attach(to midi: MIDI) { midi.onEvent = handler }
}

/// Shorthand for building expected messages in tests
extension MIDIMessage {

  static func noteOff1(_ channel: UInt4, _ note: UInt7, _ velocity: UInt7) -> Self {
    .noteOff(channel: channel, note: note, velocity: .init(midi1: velocity), attribute: nil)
  }

  static func noteOn1(_ channel: UInt4, _ note: UInt7, _ velocity: UInt7) -> Self {
    .noteOn(channel: channel, note: note, velocity: .init(midi1: velocity), attribute: nil)
  }

  static func noteOff2(_ channel: UInt4, _ note: UInt7, _ velocity: UInt16, _ attributeType: UInt8 = 0,
                       _ attributeData: UInt16 = 0) -> Self {
    .noteOff(channel: channel, note: note, velocity: .init(midi2: velocity),
             attribute: .init(type: attributeType, data: attributeData))
  }

  static func noteOn2(_ channel: UInt4, _ note: UInt7, _ velocity: UInt16, _ attributeType: UInt8 = 0,
                      _ attributeData: UInt16 = 0) -> Self {
    .noteOn(channel: channel, note: note, velocity: .init(midi2: velocity),
            attribute: .init(type: attributeType, data: attributeData))
  }

  static func polyPressure1(_ channel: UInt4, _ note: UInt7, _ pressure: UInt7) -> Self {
    .polyphonicKeyPressure(channel: channel, note: note, pressure: .init(midi1: pressure))
  }

  static func controlChange1(_ channel: UInt4, _ controller: UInt7, _ value: UInt7) -> Self {
    .controlChange(channel: channel, controller: controller, value: .init(midi1: value))
  }

  static func programChange1(_ channel: UInt4, _ program: UInt7) -> Self {
    .programChange(channel: channel, program: program, bank: nil)
  }

  static func channelPressure1(_ channel: UInt4, _ pressure: UInt7) -> Self {
    .channelPressure(channel: channel, pressure: .init(midi1: pressure))
  }

  static func pitchBend1(_ channel: UInt4, _ value: UInt14) -> Self {
    .pitchBend(channel: channel, value: .init(midi1: value))
  }
}
