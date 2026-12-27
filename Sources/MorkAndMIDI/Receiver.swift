// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI

/**
 Protocol for an object that processes supported MIDI messages. All methods of the protocol are optional; each has a
 default implementation that does nothing.

 This protocol handles both MIDI v1 and v2 messages but not any SysEx ones.

 Methods are invoked directly on CoreMIDI's high-priority receive thread for the lowest possible latency, which is why
 conforming types must be `Sendable`. Implementations should return quickly and must not block. Use
 `MIDI.channelFilter` and `MIDI.groupFilter` to limit the messages that are delivered.

 Every method receives the `group` (0-15) of the Universal MIDI Packet that carried the message. Messages parsed from
 legacy MIDI 1.0 packet lists have no group and always report group 0. Channel messages also receive the `channel`
 (0-15).

 When using the MIDI 2.0 protocol (`MIDIProto.v2_0`), CoreMIDI translates MIDI 1.0 sources into MIDI 2.0 messages, so
 channel voice messages arrive via the `...2` variants (e.g. `noteOn2`, `programChange2`).
 */
public protocol Receiver: AnyObject, Sendable {

  /**
   Stop playing a note. (MIDI v1)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note to stop (0-127)
   - parameter velocity: the release velocity (0-127)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func noteOff(source: MIDIUniqueID, note: UInt8, velocity: UInt8, group: UInt8, channel: UInt8)

  /**
   Stop playing a note. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note to stop (0-127)
   - parameter velocity: the 16-bit release velocity
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   - parameter attributeType: the type of attribute associated with the note (0 if none)
   - parameter attributeData: the 16-bit attribute value (ignored if `attributeType` is 0)
   */
  func noteOff2(source: MIDIUniqueID, note: UInt8, velocity: UInt16, group: UInt8, channel: UInt8,
                attributeType: UInt8, attributeData: UInt16)

  /**
   Start playing a note. (MIDI v1)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note to play (0-127)
   - parameter velocity: the velocity to use when playing (0-127)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func noteOn(source: MIDIUniqueID, note: UInt8, velocity: UInt8, group: UInt8, channel: UInt8)

  /**
   Start playing a note. (MIDI v2)
   NOTE: unlike the v1 version, a velocity of 0 does *not* translate to a note off.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note to play (0-127)
   - parameter velocity: the 16-bit velocity to use when playing
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   - parameter attributeType: the type of attribute associated with the note (0 if none)
   - parameter attributeData: the 16-bit attribute value (ignored if `attributeType` is 0)
   */
  func noteOn2(source: MIDIUniqueID, note: UInt8, velocity: UInt16, group: UInt8, channel: UInt8,
               attributeType: UInt8, attributeData: UInt16)

  /**
   Update the key pressure of a playing note. (MIDI v1)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note that was previously started (0-127)
   - parameter pressure: the new pressure to use (0-127)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func polyphonicKeyPressure(source: MIDIUniqueID, note: UInt8, pressure: UInt8, group: UInt8, channel: UInt8)

  /**
   Update the key pressure of a playing note. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note that was previously started (0-127)
   - parameter pressure: the new 32-bit pressure to use
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func polyphonicKeyPressure2(source: MIDIUniqueID, note: UInt8, pressure: UInt32, group: UInt8, channel: UInt8)

  /**
   Change a controller value. (MIDI v1)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter controller: the controller to change (0-127)
   - parameter value: the value to use (0-127)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func controlChange(source: MIDIUniqueID, controller: UInt8, value: UInt8, group: UInt8, channel: UInt8)

  /**
   Change a controller value. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter controller: the controller to change (0-127)
   - parameter value: the 32-bit value to use
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func controlChange2(source: MIDIUniqueID, controller: UInt8, value: UInt32, group: UInt8, channel: UInt8)

  /**
   Change the program/preset. (MIDI v1)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter program: the new program to use (0-127)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func programChange(source: MIDIUniqueID, program: UInt8, group: UInt8, channel: UInt8)

  /**
   Change the program/preset and optionally the bank. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter program: the new program to use (0-127)
   - parameter bank: the new bank to use as a 14-bit value: `(bankMSB << 7) | bankLSB`, the same encoding as
   MIDI v1 CC 0 (bank select MSB) and CC 32 (bank select LSB). This is `nil` when the message's "bank valid" flag is
   not set, in which case the current bank should remain unchanged.
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func programChange2(source: MIDIUniqueID, program: UInt8, bank: UInt16?, group: UInt8, channel: UInt8)

  /**
   Change the whole pressure for the channel. Affects all playing notes. (MIDI v1)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter pressure: the new pressure to use (0-127)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func channelPressure(source: MIDIUniqueID, pressure: UInt8, group: UInt8, channel: UInt8)

  /**
   Change the whole pressure for the channel. Affects all playing notes. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter pressure: the new 32-bit pressure to use
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func channelPressure2(source: MIDIUniqueID, pressure: UInt32, group: UInt8, channel: UInt8)

  /**
   Update the pitch-bend controller to a new value. (MIDI v1)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter value: the new 14-bit pitch-bend value to use (0x2000 is center)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func pitchBendChange(source: MIDIUniqueID, value: UInt16, group: UInt8, channel: UInt8)

  /**
   Update the pitch-bend controller to a new value. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter value: the new 32-bit pitch-bend value to use (0x80000000 is center)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func pitchBendChange2(source: MIDIUniqueID, value: UInt32, group: UInt8, channel: UInt8)

  /**
   Update the pitch-bend of a specific note. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note to adjust (0-127)
   - parameter value: the new 32-bit pitch-bend value to use (0x80000000 is center)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func perNotePitchBendChange(source: MIDIUniqueID, note: UInt8, value: UInt32, group: UInt8, channel: UInt8)

  // MARK: - MIDI v1 and v2 system common and real-time messages

  /**
   MIDI time code quarter frame message.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter value: the message type (bits 4-6) and value (bits 0-3)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func timeCodeQuarterFrame(source: MIDIUniqueID, value: UInt8, group: UInt8)

  /**
   Song position pointer message.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter value: the 14-bit number of MIDI beats (1 beat = 6 MIDI clocks) since the start of the song
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func songPositionPointer(source: MIDIUniqueID, value: UInt16, group: UInt8)

  /**
   Song select message.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter value: the song or sequence to play (0-127)
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func songSelect(source: MIDIUniqueID, value: UInt8, group: UInt8)

  /**
   Tune request message.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func tuneRequest(source: MIDIUniqueID, group: UInt8)

  /**
   Timing clock message (24 per quarter note).

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func timingClock(source: MIDIUniqueID, group: UInt8)

  /**
   Start the current sequence from the beginning.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func startCurrentSequence(source: MIDIUniqueID, group: UInt8)

  /**
   Continue the current sequence from where it was stopped.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func continueCurrentSequence(source: MIDIUniqueID, group: UInt8)

  /**
   Stop the current sequence.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func stopCurrentSequence(source: MIDIUniqueID, group: UInt8)

  /**
   Active sensing message.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func activeSensing(source: MIDIUniqueID, group: UInt8)

  /**
   System reset message.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func systemReset(source: MIDIUniqueID, group: UInt8)

  /**
   System exclusive (SysEx) message.

   The `data` array is only copied if the receiver keeps it beyond the call, so implementations that just inspect the
   bytes do not cause any allocations.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter data: the SysEx payload, starting with the manufacturer ID. For MIDI 1.0 byte streams, these are the
   bytes between the 0xF0 and 0xF7 markers. For Universal MIDI Packets, these are the data bytes of the SysEx7 (MT 3)
   messages that make up the payload.
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   */
  func systemExclusive(source: MIDIUniqueID, data: [UInt8], group: UInt8)

  /**
   8-bit system exclusive (SysEx8) message. (MIDI v2)

   SysEx8 payloads carry 8-bit data bytes and a stream ID, which lets a source interleave multiple SysEx8 payloads on
   the same group. As with `systemExclusive`, the `data` array is only copied if the receiver keeps it beyond the call.

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter data: the SysEx8 payload -- the data bytes of the SysEx8 (MT 5) messages that make up the payload,
   starting with the manufacturer ID
   - parameter streamId: the stream ID (0-255) of the payload
   - parameter group: the UMP group (0-15) that carried the message
   */
  func systemExclusive8(source: MIDIUniqueID, data: [UInt8], streamId: UInt8, group: UInt8)

  // MARK: - MIDI v2 only messages

  /**
   Change a registered per-note controller value. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note to affect (0-127)
   - parameter controller: the registered per-note controller index (0-255)
   - parameter value: the new 32-bit controller value
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func registeredPerNoteControllerChange(source: MIDIUniqueID, note: UInt8, controller: UInt8, value: UInt32,
                                         group: UInt8, channel: UInt8)

  /**
   Change an assignable per-note controller value. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note to affect (0-127)
   - parameter controller: the assignable per-note controller index (0-255)
   - parameter value: the new 32-bit controller value
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func assignablePerNoteControllerChange(source: MIDIUniqueID, note: UInt8, controller: UInt8, value: UInt32,
                                         group: UInt8, channel: UInt8)

  /**
   Change a registered controller (RPN) value. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter bank: the RPN bank (MIDI v1 RPN MSB, 0-127)
   - parameter index: the RPN index within the bank (MIDI v1 RPN LSB, 0-127)
   - parameter value: the new 32-bit controller value
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func registeredControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: UInt32, group: UInt8,
                                  channel: UInt8)

  /**
   Change an assignable controller (NRPN) value. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter bank: the NRPN bank (MIDI v1 NRPN MSB, 0-127)
   - parameter index: the NRPN index within the bank (MIDI v1 NRPN LSB, 0-127)
   - parameter value: the new 32-bit controller value
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func assignableControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: UInt32, group: UInt8,
                                  channel: UInt8)

  /**
   Apply a relative change to a registered controller (RPN). (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter bank: the RPN bank (0-127)
   - parameter index: the RPN index within the bank (0-127)
   - parameter value: the signed amount to add to the current value
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func relativeRegisteredControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: Int32, group: UInt8,
                                          channel: UInt8)

  /**
   Apply a relative change to an assignable controller (NRPN). (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter bank: the NRPN bank (0-127)
   - parameter index: the NRPN index within the bank (0-127)
   - parameter value: the signed amount to add to the current value
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func relativeAssignableControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: Int32, group: UInt8,
                                          channel: UInt8)

  /**
   Per-note management message. (MIDI v2)

   - parameter source: the unique ID of the MIDI endpoint that sent the message
   - parameter note: the MIDI note to affect (0-127)
   - parameter detach: if true, detach per-note controllers from previously received notes with the same number
   - parameter reset: if true, reset per-note controllers to their default values
   - parameter group: the UMP group (0-15) that carried the message (always 0 for legacy MIDI 1.0 packets)
   - parameter channel: the MIDI channel (0-15) of the message
   */
  func perNoteManagement(source: MIDIUniqueID, note: UInt8, detach: Bool, reset: Bool, group: UInt8, channel: UInt8)
}

// MARK: - Default implementations of Receiver protocol

public protocol ReceiverWithDefaults: Receiver {}

public extension ReceiverWithDefaults {

  func noteOff(source: MIDIUniqueID, note: UInt8, velocity: UInt8, group: UInt8, channel: UInt8) {}
  func noteOff2(source: MIDIUniqueID, note: UInt8, velocity: UInt16, group: UInt8, channel: UInt8,
                attributeType: UInt8, attributeData: UInt16) {}
  func noteOn(source: MIDIUniqueID, note: UInt8, velocity: UInt8, group: UInt8, channel: UInt8) {}
  func noteOn2(source: MIDIUniqueID, note: UInt8, velocity: UInt16, group: UInt8, channel: UInt8,
               attributeType: UInt8, attributeData: UInt16) {}
  func polyphonicKeyPressure(source: MIDIUniqueID, note: UInt8, pressure: UInt8, group: UInt8, channel: UInt8) {}
  func polyphonicKeyPressure2(source: MIDIUniqueID, note: UInt8, pressure: UInt32, group: UInt8, channel: UInt8) {}
  func controlChange(source: MIDIUniqueID, controller: UInt8, value: UInt8, group: UInt8, channel: UInt8) {}
  func controlChange2(source: MIDIUniqueID, controller: UInt8, value: UInt32, group: UInt8, channel: UInt8) {}
  func programChange(source: MIDIUniqueID, program: UInt8, group: UInt8, channel: UInt8) {}
  func programChange2(source: MIDIUniqueID, program: UInt8, bank: UInt16?, group: UInt8, channel: UInt8) {}
  func channelPressure(source: MIDIUniqueID, pressure: UInt8, group: UInt8, channel: UInt8) {}
  func channelPressure2(source: MIDIUniqueID, pressure: UInt32, group: UInt8, channel: UInt8) {}
  func pitchBendChange(source: MIDIUniqueID, value: UInt16, group: UInt8, channel: UInt8) {}
  func pitchBendChange2(source: MIDIUniqueID, value: UInt32, group: UInt8, channel: UInt8) {}
  func perNotePitchBendChange(source: MIDIUniqueID, note: UInt8, value: UInt32, group: UInt8, channel: UInt8) {}
  func timeCodeQuarterFrame(source: MIDIUniqueID, value: UInt8, group: UInt8) {}
  func songPositionPointer(source: MIDIUniqueID, value: UInt16, group: UInt8) {}
  func songSelect(source: MIDIUniqueID, value: UInt8, group: UInt8) {}
  func tuneRequest(source: MIDIUniqueID, group: UInt8) {}
  func timingClock(source: MIDIUniqueID, group: UInt8) {}
  func startCurrentSequence(source: MIDIUniqueID, group: UInt8) {}
  func continueCurrentSequence(source: MIDIUniqueID, group: UInt8) {}
  func stopCurrentSequence(source: MIDIUniqueID, group: UInt8) {}
  func activeSensing(source: MIDIUniqueID, group: UInt8) {}
  func systemReset(source: MIDIUniqueID, group: UInt8) {}
  func systemExclusive(source: MIDIUniqueID, data: [UInt8], group: UInt8) {}
  func systemExclusive8(source: MIDIUniqueID, data: [UInt8], streamId: UInt8, group: UInt8) {}

  func registeredPerNoteControllerChange(source: MIDIUniqueID, note: UInt8, controller: UInt8, value: UInt32,
                                         group: UInt8, channel: UInt8) {}
  func assignablePerNoteControllerChange(source: MIDIUniqueID, note: UInt8, controller: UInt8, value: UInt32,
                                         group: UInt8, channel: UInt8) {}
  func registeredControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: UInt32, group: UInt8,
                                  channel: UInt8) {}
  func assignableControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: UInt32, group: UInt8,
                                  channel: UInt8) {}
  func relativeRegisteredControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: Int32, group: UInt8,
                                          channel: UInt8) {}
  func relativeAssignableControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: Int32, group: UInt8,
                                          channel: UInt8) {}
  func perNoteManagement(source: MIDIUniqueID, note: UInt8, detach: Bool, reset: Bool, group: UInt8, channel: UInt8) {}
}

// Sentinel to flag if there is a spelling mistake between the protocol and the default implementations.
private final class _ReceiverCheck: ReceiverWithDefaults {}
