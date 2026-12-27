// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI

/**
 Protocol for an object that monitors MIDI connectivity.

 All methods are invoked asynchronously on the main actor, in the order that the events occurred. Because delivery is
 asynchronous, "will" notifications may arrive after the action they describe has started. A type that conforms to
 this protocol in its primary declaration is inferred to be `@MainActor`, so it can update UI state directly.
 */
@MainActor
public protocol Monitor: AnyObject, Sendable {

  /**
   Notification that the MIDI system is initialized and ready to receive messages
   */
  func didInitialize()

  /**
   Notification that the MIDI system has been torn down.
   */
  func willUninitialize()

  /**
   Notification that an MIDI input port has been created.

   - parameter inputPort: the MIDI input port that will be used for all connections
   */
  func didCreate(inputPort: MIDIPortRef)

  /**
   Notification that the existing MIDI input port is being disposed of

   - parameter inputPort: the MIDI input port
   */
  func willDelete(inputPort: MIDIPortRef)

  /**
   Notification that the MIDI instance started up.
   */
  func didStart()

  /**
   Notification that the MIDI instance stopped.
   */
  func didStop()

  /**
   Notification that a given endpoint was connected to

   - parameter uniqueId: the source endpoint of the connection
   */
  func didConnect(to uniqueId: MIDIUniqueID)

  /**
   Notification that active connections will be updated
   */
  func willUpdateConnections()

  /**
   Notification that active connections were updated.

   - parameter connected: collection of endpoints that were newly connected
   - parameter disappeared: collection of unique IDs that no longer exist as sources
   */
  func didUpdateConnections(connected: [MIDIEndpointRef], disappeared: [MIDIUniqueID])

  /**
   Notification that the group or channel found in MIDI messages from an endpoint has changed. This is not sent for
   every incoming message, only when the values differ from the last ones seen from the endpoint.

   - parameter uniqueId: the unique ID of the MIDI endpoint that sent the message
   - parameter group: the MIDI v2 group found in the MIDI message (-1 for MIDI v1 messages)
   - parameter channel: the channel found in the MIDI message
   */
  func didSee(uniqueId: MIDIUniqueID, group: Int, channel: Int)
}

public protocol MonitorWithDefaults: Monitor {}

/// Default implementations of the Monitor protocol
public extension MonitorWithDefaults {
  func didInitialize() {}
  func willUninitialize() {}
  func didCreate(inputPort: MIDIPortRef) {}
  func willDelete(inputPort: MIDIPortRef) {}
  func didStart() {}
  func didStop() {}
  func didConnect(to uniqueId: MIDIUniqueID) {}
  func willUpdateConnections() {}
  func didUpdateConnections(connected: [MIDIEndpointRef], disappeared: [MIDIUniqueID]) {}
  func didSee(uniqueId: MIDIUniqueID, group: Int, channel: Int) {}
}

// Sentinel to flag if there is a spelling mistake between the protocol and the default implementations.
private final class _MonitorCheck: MonitorWithDefaults {}
