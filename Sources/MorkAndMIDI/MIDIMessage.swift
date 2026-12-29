// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI

/**
 A MIDI message received from a source, along with where and when it was received.
 */
public struct MIDIEvent: Sendable, Hashable {
  /// The endpoint that sent the message
  public let source: MIDISource
  /// The host time at which the message was received, from the timestamp of its CoreMIDI packet. Compare against
  /// `mach_absolute_time()` or the render timestamp of an audio unit to schedule the message.
  public let timestamp: MIDITimeStamp
  /// The UMP group that carried the message. Always 0 for messages from legacy MIDI 1.0 packet lists.
  public let group: UInt4
  /// The message itself
  public let message: MIDIMessage

  public init(source: MIDISource, timestamp: MIDITimeStamp, group: UInt4, message: MIDIMessage) {
    self.source = source
    self.timestamp = timestamp
    self.group = group
    self.message = message
  }
}

/**
 Identifies the MIDI endpoint that sent a message. This is deliberately just the endpoint's unique ID: looking up
 properties such as the name is too costly for CoreMIDI's receive thread. Use `MIDIStatus` for those.
 */
public struct MIDISource: Sendable, Hashable {
  public let uniqueID: MIDIUniqueID

  public init(uniqueID: MIDIUniqueID) { self.uniqueID = uniqueID }
}

/**
 A MIDI message. There is one case per kind of message, whether it arrived as a MIDI 1.0 or a MIDI 2.0 message. Values
 with different resolutions in the two protocols (velocity, controller values, pitch bend) use types that hold the
 MIDI 2.0 resolution and offer a MIDI 1.0 view, converted with the scaling rules of the MIDI 2.0 specification
 (M2-115-U), so a MIDI 1.0 value converted to MIDI 2.0 and back is unchanged.

 Cases marked "MIDI 2.0 only" are never produced from MIDI 1.0 sources.
 */
public enum MIDIMessage: Sendable, Hashable {

  // MARK: - Channel voice messages

  /// Stop playing a note. `attribute` is always nil for MIDI 1.0 messages. A MIDI 1.0 note-on with a velocity of 0 is
  /// delivered as a `noteOff` with a velocity of 0.
  case noteOff(channel: UInt4, note: UInt7, velocity: Velocity, attribute: NoteAttribute?)

  /// Start playing a note. `attribute` is always nil for MIDI 1.0 messages. Unlike MIDI 1.0, a MIDI 2.0 velocity of 0
  /// does not mean note off, so use `velocity.midi1NoteOn` rather than `velocity.midi1` when passing the velocity to a
  /// MIDI 1.0 consumer.
  case noteOn(channel: UInt4, note: UInt7, velocity: Velocity, attribute: NoteAttribute?)

  /// Change the pressure of a playing note (polyphonic aftertouch)
  case polyphonicKeyPressure(channel: UInt4, note: UInt7, pressure: ControlValue)

  /// Change a controller value
  case controlChange(channel: UInt4, controller: UInt7, value: ControlValue)

  /// Change the program, and possibly the bank. `bank` is `(bankMSB << 7) | bankLSB` -- the same encoding as MIDI 1.0
  /// CC 0 and CC 32. It is nil for MIDI 1.0 messages and for MIDI 2.0 messages without the "bank valid" flag, in which
  /// case the current bank should remain unchanged.
  case programChange(channel: UInt4, program: UInt7, bank: UInt14?)

  /// Change the pressure of the whole channel (channel aftertouch)
  case channelPressure(channel: UInt4, pressure: ControlValue)

  /// Change the pitch bend of the whole channel
  case pitchBend(channel: UInt4, value: PitchBend)

  /// Change the pitch bend of a single note (MIDI 2.0 only)
  case perNotePitchBend(channel: UInt4, note: UInt7, value: PitchBend)

  /// Change a registered per-note controller (MIDI 2.0 only)
  case registeredPerNoteController(channel: UInt4, note: UInt7, controller: UInt8, value: ControlValue)

  /// Change an assignable per-note controller (MIDI 2.0 only)
  case assignablePerNoteController(channel: UInt4, note: UInt7, controller: UInt8, value: ControlValue)

  /// Change a registered controller (RPN). `bank` and `index` correspond to the MIDI 1.0 RPN MSB and LSB.
  /// (MIDI 2.0 only)
  case registeredController(channel: UInt4, bank: UInt7, index: UInt7, value: ControlValue)

  /// Change an assignable controller (NRPN). `bank` and `index` correspond to the MIDI 1.0 NRPN MSB and LSB.
  /// (MIDI 2.0 only)
  case assignableController(channel: UInt4, bank: UInt7, index: UInt7, value: ControlValue)

  /// Add a signed amount to a registered controller (RPN) (MIDI 2.0 only)
  case relativeRegisteredController(channel: UInt4, bank: UInt7, index: UInt7, delta: Int32)

  /// Add a signed amount to an assignable controller (NRPN) (MIDI 2.0 only)
  case relativeAssignableController(channel: UInt4, bank: UInt7, index: UInt7, delta: Int32)

  /// Manage the per-note controllers of a note. `detach` detaches them from previously received notes with the same
  /// number; `reset` resets them to their default values. (MIDI 2.0 only)
  case perNoteManagement(channel: UInt4, note: UInt7, detach: Bool, reset: Bool)

  // MARK: - System common messages

  /// MIDI time code quarter frame. Bits 4-6 of `value` hold the message type and bits 0-3 hold the value.
  case timeCodeQuarterFrame(value: UInt7)

  /// The number of MIDI beats (1 beat = 6 MIDI clocks) since the start of the song
  case songPositionPointer(beats: UInt14)

  /// Select the song or sequence to play
  case songSelect(song: UInt7)

  /// Ask analog synthesizers to tune their oscillators
  case tuneRequest

  // MARK: - System real-time messages

  /// Timing clock (24 per quarter note)
  case timingClock

  /// Start the current sequence from the beginning
  case start

  /// Continue the current sequence from where it was stopped
  case `continue`

  /// Stop the current sequence
  case stop

  /// Active sensing
  case activeSensing

  /// Reset the receiver to its power-up state
  case systemReset

  // MARK: - System exclusive messages

  /// A 7-bit SysEx payload, starting with the manufacturer ID. For MIDI 1.0 byte streams these are the bytes between
  /// the 0xF0 and 0xF7 markers; for Universal MIDI Packets they are the data bytes of the SysEx7 (MT 3) messages.
  case systemExclusive(data: [UInt8])

  /// An 8-bit SysEx payload from the SysEx8 (MT 5) messages of a stream, starting with the manufacturer ID.
  /// (MIDI 2.0 only)
  case systemExclusive8(streamID: UInt8, data: [UInt8])
}

public extension MIDIMessage {

  /// The channel of a channel voice message, or nil for system messages
  var channel: UInt4? {
    switch self {
    case let .noteOff(channel, _, _, _), let .noteOn(channel, _, _, _),
      let .polyphonicKeyPressure(channel, _, _), let .controlChange(channel, _, _),
      let .programChange(channel, _, _), let .channelPressure(channel, _), let .pitchBend(channel, _),
      let .perNotePitchBend(channel, _, _), let .registeredPerNoteController(channel, _, _, _),
      let .assignablePerNoteController(channel, _, _, _), let .registeredController(channel, _, _, _),
      let .assignableController(channel, _, _, _), let .relativeRegisteredController(channel, _, _, _),
      let .relativeAssignableController(channel, _, _, _), let .perNoteManagement(channel, _, _, _):
      return channel
    case .timeCodeQuarterFrame, .songPositionPointer, .songSelect, .tuneRequest, .timingClock, .start, .continue,
        .stop, .activeSensing, .systemReset, .systemExclusive, .systemExclusive8:
      return nil
    }
  }
}

// MARK: - Values

/// A note velocity: 16 bits in MIDI 2.0, 7 bits in MIDI 1.0.
public struct Velocity: Sendable, Hashable, Comparable {
  /// The MIDI 2.0 value
  public let midi2: UInt16

  public init(midi2: UInt16) { self.midi2 = midi2 }

  public init(midi1: UInt7) {
    self.midi2 = UInt16(MIDIScaling.up(UInt32(midi1.value), from: 7, to: 16))
  }

  /// The MIDI 1.0 value
  public var midi1: UInt7 { .init(truncatingIfNeeded: UInt8(truncatingIfNeeded: midi2 >> 9)) }

  /// The MIDI 1.0 value of a note-on velocity. Per the MIDI 2.0 specification (M2-115-U), this is never less than 1,
  /// since MIDI 1.0 treats a note-on with velocity 0 as a note-off.
  public var midi1NoteOn: UInt7 { Swift.max(midi1, 1) }

  /// The value in the range 0.0...1.0
  public var unitInterval: Double { Double(midi2) / Double(UInt16.max) }

  public static func < (lhs: Self, rhs: Self) -> Bool { lhs.midi2 < rhs.midi2 }
}

/// A controller or pressure value: 32 bits in MIDI 2.0, 7 bits in MIDI 1.0.
public struct ControlValue: Sendable, Hashable, Comparable {
  /// The MIDI 2.0 value
  public let midi2: UInt32

  public init(midi2: UInt32) { self.midi2 = midi2 }

  public init(midi1: UInt7) { self.midi2 = MIDIScaling.up(UInt32(midi1.value), from: 7, to: 32) }

  /// The MIDI 1.0 value
  public var midi1: UInt7 { .init(truncatingIfNeeded: UInt8(truncatingIfNeeded: midi2 >> 25)) }

  /// The value in the range 0.0...1.0
  public var unitInterval: Double { Double(midi2) / Double(UInt32.max) }

  public static func < (lhs: Self, rhs: Self) -> Bool { lhs.midi2 < rhs.midi2 }
}

/// A pitch bend value: 32 bits in MIDI 2.0, 14 bits in MIDI 1.0. Both have no bend at the center of their range.
public struct PitchBend: Sendable, Hashable, Comparable {
  /// The value with no bend
  public static let center = PitchBend(midi2: 0x8000_0000)

  /// The MIDI 2.0 value
  public let midi2: UInt32

  public init(midi2: UInt32) { self.midi2 = midi2 }

  public init(midi1: UInt14) { self.midi2 = MIDIScaling.up(UInt32(midi1.value), from: 14, to: 32) }

  /// The MIDI 1.0 value
  public var midi1: UInt14 { .init(truncatingIfNeeded: UInt16(truncatingIfNeeded: midi2 >> 18)) }

  /// The bend in the range -1.0..<1.0, where 0.0 is no bend
  public var bipolar: Double { (Double(midi2) - Double(Self.center.midi2)) / Double(Self.center.midi2) }

  public static func < (lhs: Self, rhs: Self) -> Bool { lhs.midi2 < rhs.midi2 }
}

/// The attribute of a MIDI 2.0 note-on or note-off message.
public struct NoteAttribute: Sendable, Hashable {
  /// The attribute type (1 = manufacturer specific, 2 = profile specific, 3 = pitch 7.9). Never 0, which means "no
  /// attribute" and is reported as a nil `NoteAttribute`.
  public let type: UInt8
  /// The attribute value
  public let data: UInt16

  /**
   Create a new attribute, or nil if `type` is 0 (no attribute).

   - parameter type: the attribute type
   - parameter data: the attribute value
   */
  public init?(type: UInt8, data: UInt16) {
    guard type != 0 else { return nil }
    self.type = type
    self.data = data
  }
}

// MARK: - Scaling

/// Conversions between MIDI 1.0 and MIDI 2.0 value resolutions, per the MIDI 2.0 specification (M2-115-U).
enum MIDIScaling {

  /**
   Convert a value to a higher resolution with the "min-center-max" algorithm: the minimum, center, and maximum of
   the source range map exactly to the minimum, center, and maximum of the destination range, and scaling back down
   with `down(_:from:to:)` restores the original value.

   - parameter value: the value to convert
   - parameter srcBits: the number of bits of `value`
   - parameter dstBits: the number of bits of the result (at most 32)
   - returns: the converted value
   */
  static func up(_ value: UInt32, from srcBits: Int, to dstBits: Int) -> UInt32 {
    let scaleBits = dstBits - srcBits
    var result = value << scaleBits
    let center: UInt32 = 1 << (srcBits - 1)
    // Values at or below the center are a plain shift.
    guard value > center else { return result }
    // Values above the center fill the low bits with repetitions of the bits below the source's top bit.
    let repeatBits = srcBits - 1
    var repeatValue = value & ((1 << repeatBits) - 1)
    if scaleBits > repeatBits {
      repeatValue <<= scaleBits - repeatBits
    } else {
      repeatValue >>= repeatBits - scaleBits
    }
    while repeatValue != 0 {
      result |= repeatValue
      repeatValue >>= repeatBits
    }
    return result
  }

  /**
   Convert a value to a lower resolution by dropping its least-significant bits.

   - parameter value: the value to convert
   - parameter srcBits: the number of bits of `value`
   - parameter dstBits: the number of bits of the result
   - returns: the converted value
   */
  static func down(_ value: UInt32, from srcBits: Int, to dstBits: Int) -> UInt32 { value >> (srcBits - dstBits) }
}
