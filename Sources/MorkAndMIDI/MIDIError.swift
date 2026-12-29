// Copyright © 2026 Brad Howes. All rights reserved.

import CoreMIDI

/**
 Errors thrown by `MIDI.start()` and `MIDI.connect(to:unchecked:)`.
 */
public enum MIDIError: Error, Equatable, Sendable {
  /// `start()` was called while the `MIDI` instance was already running
  case alreadyRunning
  /// CoreMIDI could not create the MIDI client (`MIDIClientCreateWithBlock` failed with the given status)
  case clientCreationFailed(OSStatus)
  /// CoreMIDI could not create the input port (`MIDIInputPortCreateWithProtocol` or `MIDIInputPortCreateWithBlock`
  /// failed with the given status)
  case inputPortCreationFailed(OSStatus)
  /// `connect(to:unchecked:)` was called while the `MIDI` instance was not running
  case notRunning
  /// There is no source endpoint with the given unique ID
  case unknownSource(MIDIUniqueID)
  /// More than one source endpoint has the given unique ID
  case ambiguousSource(MIDIUniqueID)
  /// The source endpoint with the given unique ID belongs to this `MIDI` instance
  case ownEndpoint(MIDIUniqueID)
  /// The source endpoint with the given unique ID is already connected
  case alreadyConnected(MIDIUniqueID)
  /// `MIDI.connectionFilter` rejected the source endpoint with the given unique ID
  case rejectedByConnectionFilter(MIDIUniqueID)
  /// CoreMIDI could not connect to the source endpoint with the given unique ID (`MIDIPortConnectSource` failed with
  /// the given status)
  case connectionFailed(MIDIUniqueID, OSStatus)
}
