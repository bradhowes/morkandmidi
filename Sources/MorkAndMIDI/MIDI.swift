// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI
import Foundation
import os

/**
 Connects to any and all MIDI sources, processing all messages it sees. Create an instance and choose one or more ways
 to receive the incoming MIDI traffic as `MIDIEvent` values. Observe `status` or iterate `connectionEvents()` to learn
 about connectivity changes. Incoming messages are delivered in three ways, which may be used together:

 - `onEvent` -- a closure called directly on CoreMIDI's high-priority receive thread, with no thread hop, so latency is
   as low as possible. It must be thread-safe and return quickly.
 - `eventQueue` -- a lock-free queue for a real-time consumer such as an audio render callback. Only present if
   `Configuration.eventQueueCapacity` is positive.
 - `events(bufferingPolicy:)` -- an `AsyncStream` of events for consumers that are not real-time, such as UI or logging.

 Threading model:

 - `MIDI` is `Sendable` and may be used from any thread. Only `start()` is restricted to the main actor; see `start()`
   for why.
 - `status` is an `@Observable` main-actor mirror of the connection state that is suitable for driving UI.
 - `connectionEvents(bufferingPolicy:)` streams connection changes, in the order they occurred, to any task.
 */
public final class MIDI: Sendable {
  /// Default maximum number of SysEx payload bytes that will be collected
  public static let defaultMaxSysExSize = 4096 * 4 // 16K
  /// Default maximum numbe of SysEx8 payload buffers that will be available
  public static let defaultMaxSysEx8PoolSize = 8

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

  /// The settings of this instance. Negative sizes have been replaced with zero.
  public let configuration: Configuration
  /// Lock-free queue of incoming events for a single real-time consumer, such as an audio render callback. Present
  /// only if `Configuration.eventQueueCapacity` is positive.
  public let eventQueue: MIDIEventQueue?
  /// Observable view of the connection state for use on the main actor (e.g. SwiftUI). It is updated asynchronously
  /// shortly after the state changes.
  public let status: MIDIStatus
  /// Snapshot of the last channel found in a MIDI message from each endpoint
  public var channels: [MIDIUniqueID: UInt4] { state.withLock { $0.channels } }
  /// Snapshot of the last UMP group found in a MIDI message from each endpoint. There is no entry for an endpoint whose
  /// last message came from a MIDI 1.0 byte stream, which has no group.
  public var groups: [MIDIUniqueID: UInt4] { state.withLock { $0.groups } }
  /// Snapshot of the unique IDs of the endpoints that are connected to our input port.
  public var activeConnections: Set<MIDIUniqueID> { state.withLock { $0.activeConnections } }

  /// Returns `true` when the MIDI service is running and accepting messages
  public var isRunning: Bool { inputPort != MIDIPortRef() }
  /// The model identifier assigned to the input port
  public var model: String {
    get { inputPort.model }
    set {
      var port = inputPort
      port.model = newValue
    }
  }
  /// The manufacturer identifier assigned to the input port
  public var manufacturer: String {
    get { inputPort.manufacturer }
    set {
      var port = inputPort
      port.manufacturer = newValue
    }
  }
  /// Configure if network connections are allowed
  public var enableNetworkConnections: Bool {
    get { state.withLock { $0.enableNetworkConnections } }
    set {
      state.withLock { $0.enableNetworkConnections = newValue }
      configureNetworkConnections()
    }
  }

  /// The CoreMIDI client. Internal so that clients cannot dispose of it or change it behind the instance's back.
  var client: MIDIClientRef { state.withLock { $0.client } }
  /// The CoreMIDI input port, or an empty reference when not running. Internal for the same reason as `client`; use
  /// `isRunning`, `model`, and `manufacturer` instead.
  var inputPort: MIDIPortRef { state.withLock { $0.inputPort } }
  /// The unique ID of the input port. Valid after `start()`; it differs from `Configuration.uniqueId` if that ID was
  /// already in use.
  public var ourUniqueId: MIDIUniqueID { state.withLock { $0.ourUniqueId } }

  /// The channel that channel messages must be on to be delivered. When nil (the default), messages from all channels
  /// are delivered.
  public var channelFilter: UInt4? {
    get { state.withLock { $0.channelFilter } }
    set { state.withLock { $0.channelFilter = newValue } }
  }

  /// The UMP group that messages must be in to be delivered. When nil (the default), messages from all groups are
  /// delivered. Messages from MIDI 1.0 byte streams have no group, so they are not affected by this filter.
  public var groupFilter: UInt4? {
    get { state.withLock { $0.groupFilter } }
    set { state.withLock { $0.groupFilter = newValue } }
  }

  /// Optional predicate that decides if a connection should be made to a source endpoint with the given unique ID.
  /// It is called on an internal queue (not the main actor) and must return quickly. When `nil` (the default), all
  /// sources are connected to.
  public var connectionFilter: (@Sendable (MIDIUniqueID) -> Bool)? {
    get { state.withLock { $0.connectionFilter } }
    set { state.withLock { $0.connectionFilter = newValue } }
  }

  /// Closure called with each incoming event, directly on CoreMIDI's high-priority receive thread. It must be
  /// thread-safe, return quickly, and never block. Held strongly.
  public var onEvent: (@Sendable (MIDIEvent) -> Void)? {
    get { state.withLock { $0.onEvent } }
    set { state.withLock { $0.onEvent = newValue } }
  }

  /**
   Obtain a new stream of incoming events, for consumers that are not real-time. Each call returns a new, independent
   stream; the stream ends when the `MIDI` instance goes away, and stops receiving events when its consumer stops
   iterating it.

   - parameter bufferingPolicy: what to do with events that arrive while the consumer is busy. The default keeps the
   newest 1024 events.
   - returns: the new stream
   */
  public func events(
    bufferingPolicy: AsyncStream<MIDIEvent>.Continuation.BufferingPolicy = .bufferingNewest(1024)
  ) -> AsyncStream<MIDIEvent> {
    makeStream(\.eventStreams, bufferingPolicy: bufferingPolicy)
  }

  /**
   A change in the connections of a `MIDI` instance.
   */
  public enum ConnectionEvent: Sendable, Hashable {
    /// A connection was made to the source endpoint with the given unique ID
    case connected(MIDIUniqueID)
    /// The connection to the source endpoint with the given unique ID went away, either because the endpoint
    /// disappeared, `disconnect(from:)` was called, or the `MIDI` instance stopped
    case disconnected(MIDIUniqueID)
    /// The group or channel found in messages from the source endpoint with the given unique ID changed. This is not
    /// sent for every message, only when the values differ from the last ones seen. `group` is nil for messages from
    /// MIDI 1.0 byte streams, which have no group.
    case activity(MIDIUniqueID, group: UInt4?, channel: UInt4)
  }

  /**
   Obtain a new stream of connection changes. Each call returns a new, independent stream; the stream ends when the
   `MIDI` instance goes away, and stops receiving changes when its consumer stops iterating it. Use `status` for the
   current state.

   - parameter bufferingPolicy: what to do with changes that arrive while the consumer is busy. The default keeps the
   newest 1024 changes.
   - returns: the new stream
   */
  public func connectionEvents(
    bufferingPolicy: AsyncStream<ConnectionEvent>.Continuation.BufferingPolicy = .bufferingNewest(1024)
  ) -> AsyncStream<ConnectionEvent> {
    makeStream(\.connectionStreams, bufferingPolicy: bufferingPolicy)
  }

  /**
   Create a stream that stays registered in the given `State` list until it is terminated.

   - parameter streams: the list of streams in `State` to register the stream in
   - parameter bufferingPolicy: the buffering policy of the stream
   - returns: the new stream
   */
  private func makeStream<Element: Sendable>(
    _ streams: WritableKeyPath<State, [StreamEntry<Element>]> & Sendable,
    bufferingPolicy: AsyncStream<Element>.Continuation.BufferingPolicy
  ) -> AsyncStream<Element> {
    let (stream, continuation) = AsyncStream.makeStream(of: Element.self, bufferingPolicy: bufferingPolicy)
    let id = state.withLock { state in
      let id = state.nextStreamId
      state.nextStreamId += 1
      state[keyPath: streams].append(.init(id: id, continuation: continuation))
      return id
    }
    continuation.onTermination = { [weak self] _ in
      self?.state.withLock { $0[keyPath: streams].removeAll { $0.id == id } }
    }
    return stream
  }

  /// Send a connection change to all connection event streams
  private func emit(_ event: ConnectionEvent) {
    let streams = state.withLock { $0.connectionStreams }
    for stream in streams {
      stream.continuation.yield(event)
    }
  }

  enum Parser: Sendable {
    case v1(MIDI1Parser)
    case v2(MIDI2Parser)
  }

  struct ConnectionState: Sendable {
    let parser: Parser
    let quarantineCutoff: ContinuousClock.Instant

    var quarantined: Bool { .now < quarantineCutoff }

    init(parser: Parser, quarantineDuration: Duration = .zero) {
      self.parser = parser
      self.quarantineCutoff = .now + quarantineDuration
    }
  }

  /// An `AsyncStream` created by `events(bufferingPolicy:)` or `connectionEvents(bufferingPolicy:)`
  struct StreamEntry<Element: Sendable>: Sendable {
    let id: Int
    let continuation: AsyncStream<Element>.Continuation
  }

  /// Snapshot of what a parser needs to filter and deliver messages. Taken once per packet.
  struct ReceiveContext: Sendable {
    let onEvent: (@Sendable (MIDIEvent) -> Void)?
    let eventQueue: MIDIEventQueue?
    let streams: [StreamEntry<MIDIEvent>]
    let channelFilter: UInt4?
    let groupFilter: UInt4?

    /// True if there is anything to deliver events to. When false, parsers only track state.
    var hasConsumers: Bool { onEvent != nil || eventQueue != nil || !streams.isEmpty }

    /// Deliver an event to all consumers
    func deliver(_ event: MIDIEvent) {
      onEvent?(event)
      eventQueue?.push(event)
      for stream in streams {
        stream.continuation.yield(event)
      }
    }
  }

  /// All mutable state of a MIDI instance. Only accessed while holding the `state` lock.
  struct State: Sendable {
    var channels = [MIDIUniqueID: UInt4]()
    var groups = [MIDIUniqueID: UInt4]()
    var activeConnections = Set<MIDIUniqueID>()
    var connectionState = [MIDIEndpointRef: ConnectionState]()
    var client: MIDIClientRef = .init()
    var inputPort: MIDIPortRef = .init()
    var ourUniqueId: MIDIUniqueID
    var enableNetworkConnections = true
    var channelFilter: UInt4?
    var groupFilter: UInt4?
    var connectionFilter: (@Sendable (MIDIUniqueID) -> Bool)?
    var statusUpdatePending = false
    var onEvent: (@Sendable (MIDIEvent) -> Void)?
    var eventStreams = [StreamEntry<MIDIEvent>]()
    var connectionStreams = [StreamEntry<ConnectionEvent>]()
    var nextStreamId = 0
  }

  /**
   Current state of a MIDI connection to the inputPort
   */
  public struct SourceConnectionState: Equatable, Sendable {
    /// Unique ID for the device endpoint to connect to
    public let uniqueId: MIDIUniqueID
    /// The display name for the endpoint
    public let displayName: String
    /// True if connected to it and able to receive MIDI commands from endpoint
    public let connected: Bool
    /// Last seen channel in a MIDI message from this device
    public let channel: UInt4?
    /// Last seen group in a MIDI message from this device; nil if there is none or if the last message came from a
    /// MIDI 1.0 byte stream
    public let group: UInt4?

    public init(uniqueId: MIDIUniqueID, displayName: String, connected: Bool, channel: UInt4? = nil,
                group: UInt4? = nil) {
      self.uniqueId = uniqueId
      self.displayName = displayName
      self.connected = connected
      self.channel = channel
      self.group = group
    }
  }

  /// Obtain current state of MIDI connections
  public var sourceConnections: [SourceConnectionState] {
    let snapshot = state.withLock { ($0.activeConnections, $0.groups, $0.channels, $0.connectionState) }
    let (activeConnections, groups, channels, connectionState) = snapshot
    return KnownSources.all.map { endpoint in
      let uniqueId = endpoint.uniqueId
      let displayName = endpoint.displayName
      let connected = activeConnections.contains(uniqueId)
      let group = groups[uniqueId]
      let channel = channels[uniqueId]
      if let state = connectionState[endpoint] {
        log.debug(
        """
SourceConnectionState: endpoint: \(endpoint.asHex) \
uniqueId: \(uniqueId.asHex) \
name: \(displayName) \
connected: \(connected) \
parser: \(state.parser)
"""
        )
      } else {
        log.debug(
        """
SourceConnectionState: endpoint: \(endpoint.asHex) \
uniqueId: \(uniqueId.asHex) \
name: \(displayName) \
connected: \(connected)
"""
        )
      }
      return .init(uniqueId: uniqueId, displayName: displayName, connected: connected, channel: channel, group: group)
    }
  }

  /// Snapshot of the event consumers and filters for use by the parsers.
  var receiveContext: ReceiveContext {
    state.withLock {
      .init(onEvent: $0.onEvent, eventQueue: eventQueue, streams: $0.eventStreams, channelFilter: $0.channelFilter,
            groupFilter: $0.groupFilter)
    }
  }

  private var clientName: String { configuration.clientName }
  private var midiProto: MIDIProto { configuration.midiProto }
  private let inputPortName: String
  /// Serial queue for connection changes
  private let connectionQueue: DispatchQueue
  private let state: OSAllocatedUnfairLock<State>

  /**
   Create new instance. Call `start()` to initialize CoreMIDI and create an input port to receive MIDI traffic.

   - parameter configuration: the settings to use
   */
  public init(configuration: Configuration) {
    var configuration = configuration
    configuration.maxSysExSize = max(0, configuration.maxSysExSize)
    configuration.maxSysEx8PoolSize = max(0, configuration.maxSysEx8PoolSize)
    configuration.eventQueueCapacity = max(0, configuration.eventQueueCapacity)
    self.configuration = configuration
    self.eventQueue = configuration.eventQueueCapacity > 0 ? .init(capacity: configuration.eventQueueCapacity) : nil
    self.status = MIDIStatus()
    self.inputPortName = configuration.clientName + " In"
    self.state = .init(initialState: .init(ourUniqueId: configuration.uniqueId))

    let clientName = configuration.clientName
    let name = clientName.isEmpty ? UUID().uuidString : clientName.onlyAlphaNumerics
    let connectionQueueName = "\(Bundle.main.bundleIdentifier ?? "com.braysoft.MorkAndMIDI").midi.\(name).events"
    self.connectionQueue = DispatchQueue(
      label: connectionQueueName,
      qos: .userInitiated,
      attributes: [],
      autoreleaseFrequency: .workItem,
      target: .global(qos: .userInitiated)
    )
  }

  /**
   Tear down MIDI plumbing.
   */
  deinit {
    let (inputPort, eventStreams, connectionStreams) = state.withLock {
      ($0.inputPort, $0.eventStreams, $0.connectionStreams)
    }
    // Close the input port if `stop()` was not called. Its callbacks hold `self` weakly, so they already do nothing,
    // but the port and its connections would otherwise remain in CoreMIDI.
    if inputPort != MIDIPortRef() {
      MIDIPortDispose(inputPort)
        .wasSuccessful(log, "MIDIPortDispose")
    }
    // End the streams. Their termination handlers hold `self` weakly, so they do nothing now.
    eventStreams.forEach { $0.continuation.finish() }
    connectionStreams.forEach { $0.continuation.finish() }
  }
}

// MARK: - Main actor delivery

extension MIDI {

  /**
   Schedule an update of `status` on the main actor. Multiple requests made before the update runs are coalesced into
   one, and the update always reads the latest state.
   */
  private func scheduleStatusUpdate() {
    let shouldSchedule = state.withLock { state in
      guard !state.statusUpdatePending else { return false }
      state.statusUpdatePending = true
      return true
    }
    guard shouldSchedule else { return }
    DispatchQueue.main.async { [weak self] in
      MainActor.assumeIsolated { self?.updateStatus() }
    }
  }

  @MainActor
  private func updateStatus() {
    let snapshot = state.withLock { state in
      state.statusUpdatePending = false
      return (state.inputPort != MIDIPortRef(), state.activeConnections, state.channels, state.groups)
    }
    // Querying the source endpoints talks to CoreMIDI, so do it outside of the lock.
    status.update(isRunning: snapshot.0, activeConnections: snapshot.1, channels: snapshot.2, groups: snapshot.3,
                  sources: sourceConnections)
  }
}

extension MIDI {

  /**
   Begin MIDI processing: create the MIDI client and the input port, and connect to the available sources.

   This must run on the main actor because it creates the CoreMIDI client. CoreMIDI delivers client notifications --
   such as sources appearing and disappearing -- on the run loop of the thread that created the first client in the
   process (see `MIDIClientCreate`). A client created on a thread whose run loop never runs, such as a Swift concurrency
   thread, would never be told about new sources, and the instance would silently stay connected to only the sources
   that existed at start. The main run loop always runs, so the main actor guarantees the notifications arrive.

   - throws: `MIDIError.alreadyRunning` if already running, `MIDIError.clientCreationFailed` or
   `MIDIError.inputPortCreationFailed` if CoreMIDI fails
   */
  @MainActor
  public func start() throws(MIDIError) {
    guard inputPort == MIDIPortRef() else { throw .alreadyRunning }
    try createClient()
    try createInputPort()
    initializeInputPort()
    configureNetworkConnections()
    scheduleStatusUpdate()
    self.connectionQueue.async { [weak self] in
      self?.updateConnections()
    }
  }

  /**
   End MIDI processing.
   */
  public func stop() {
    let inputPort = state.withLock { state in
      let inputPort = state.inputPort
      state.inputPort = MIDIPortRef()
      return inputPort
    }

    if inputPort != MIDIPortRef() {
      MIDIPortDispose(inputPort)
        .wasSuccessful(log, "MIDIPortDispose")

      // NOTE: according to note about MIDIClientDispose this should not be called since it could leave the app without
      // MIDI connectivity. All will be cleaned up upon app exit.
      // MIDIClientDispose(client)
      //  .wasSuccessful(log, "MIDIClientDispose")
    }

    let dropped = state.withLock { state in
      let dropped = state.activeConnections
      state.channels.removeAll()
      state.groups.removeAll()
      state.activeConnections.removeAll()
      state.connectionState.removeAll()
      return dropped
    }
    scheduleStatusUpdate()
    dropped.sorted().forEach { emit(.disconnected($0)) }
  }

  /**
   Associate a channel number with the unique ID of a connection endpoint. Called by a parser to convey what group/channel is
   currenty being sent from a connection. An `activity` connection event is only sent when the values change.

   - parameter uniqueId: the uniqueId of the endpoints
   - parameter group: the group number, or nil for a message from a MIDI 1.0 byte stream
   - parameter channel: the channel number
   */
  func updateEndpointInfo(uniqueId: MIDIUniqueID, group: UInt4?, channel: UInt4) {
    let changed = state.withLock { state in
      guard state.groups[uniqueId] != group || state.channels[uniqueId] != channel else { return false }
      state.groups[uniqueId] = group
      state.channels[uniqueId] = channel
      return true
    }
    guard changed else { return }

    log.debug(
      "updateEndpointInfo - uniqueId: \(uniqueId.asHex) group: \(String(describing: group)) channel: \(channel.value)"
    )
    scheduleStatusUpdate()
    emit(.activity(uniqueId, group: group, channel: channel))
  }

  /**
   Establish a connection to the endpoint with the given unique ID

   - parameter uniqueId: the unique ID of the endpoint
   - parameter unchecked: if `true` then do not consult the `connectionFilter`
   - throws: `MIDIError` describing why the connection was not made
   */
  public func connect(to uniqueId: MIDIUniqueID, unchecked: Bool = false) throws(MIDIError) {
    guard isRunning else { throw .notRunning }
    let endpoints = KnownSources.matching(uniqueId: uniqueId)
    guard !endpoints.isEmpty else { throw .unknownSource(uniqueId) }
    guard endpoints.count == 1 else {
      log.info("connect - multiple endpoints: \(endpoints.map(\.logInfo))")
      throw .ambiguousSource(uniqueId)
    }
    let result: Result<MIDIEndpointRef, MIDIError> = connectionQueue.sync {
      Result { () throws(MIDIError) in try self.connectSource(endpoint: endpoints[0], unchecked: unchecked) }
    }
    _ = try result.get()
  }

  /**
   Remove a connection from the endpoint with the given unique ID

   - parameter uniqueId: the unique ID of the endpoint
   */
  public func disconnect(from uniqueId: MIDIUniqueID) {
    connectionQueue.sync {
      _ = self.disconnectSource(uniqueId: uniqueId)
    }
  }
}

extension MIDI {

  /**
   Create a virtual output port to use for testing MIDI package delivery and parsing.

   - parameter uniqueId: the unique ID to assign to the output port
   - returns: the MIDIEndpointRef of the new output port
   */
  func createOutputPort(uniqueId: MIDIUniqueID, midiProtocol: MIDIProtocolID = ._2_0) -> MIDIEndpointRef {
    var outputPort: MIDIEndpointRef = .init()
    let outputPortName = clientName + " Output"
    MIDISourceCreateWithProtocol(client, outputPortName as CFString, midiProtocol, &outputPort)
      .wasSuccessful(log, "MIDISourceCreateWithProtocol")
    outputPort.uniqueId = uniqueId
    return outputPort
  }

  /**
   Create a new MIDI client to host all of the MIDI connections.
   */
  func createClient() throws(MIDIError) {
    var client: MIDIClientRef = .init()
    let result = MIDIClientCreateWithBlock(clientName as CFString, &client) { [weak self] notificationPointer in
      guard let self = self else { return }
      let notification = notificationPointer.pointee
      let messageID = notification.messageID
      log.debug("client callback: \(messageID.tag)")

      // See if an endpoint is being removed and disconnect from the source if so.
      if messageID == .msgObjectRemoved {
        notificationPointer.withMemoryRebound(to: MIDIObjectAddRemoveNotification.self, capacity: 1) {
          for (obj, type) in [($0.pointee.child, $0.pointee.childType), ($0.pointee.parent, $0.pointee.parentType)] {
            if type == .source && obj != 0 {
              _ = self.disconnectSource(uniqueId: obj.uniqueId)
            }
          }
        }
      }
      else if messageID == .msgSetupChanged {
        self.connectionQueue.async {
          self.updateConnections()
        }
      }
    }

    state.withLock { [client] in $0.client = client }
    guard result.wasSuccessful(log, "MIDIClientCreateWithBlock") else { throw .clientCreationFailed(result) }
  }

  func createInputPort() throws(MIDIError) {
    guard inputPort == MIDIEndpointRef() else { throw .alreadyRunning }
    let client = self.client
    let inputPortName = inputPortName as CFString
    var inputPort: MIDIPortRef = .init()
    let result: OSStatus
    if let midiProtocol = midiProto.midiProtocolId {
      log.debug("creating input port with protocol \(midiProtocol.rawValue) (event lists)")
      result = MIDIInputPortCreateWithProtocol(client, inputPortName, midiProtocol, &inputPort) { [weak self] eventList, refCon in
        guard let self, let refCon else { return }
        let endpoint = MIDIEndpointRef(refCon: refCon)

        guard let state = self.state.withLock({ $0.connectionState[endpoint] }),
              case let Parser.v2(parser) = state.parser else {
          log.info("MIDIInputPortCreateWithProtocol incomiing traffic - unknown connection \(endpoint.asHex)")
          return
        }

        guard !state.quarantined else {
          log.info("MIDIInputPortCreateWithProtocol ignoring incomiing traffic due to quarantine")
          return
        }

        self.processEventList(eventList: eventList, uniqueId: endpoint.uniqueId, parser: parser)
      }
    } else {
      log.debug("creating legacy input port (packet lists)")
      result = MIDIInputPortCreateWithBlock(client, inputPortName, &inputPort) { [weak self] packetList, refCon in
        guard let self, let refCon else { return }
        let endpoint = MIDIEndpointRef(refCon: refCon)

        guard let state = self.state.withLock({ $0.connectionState[endpoint] }),
              case let Parser.v1(parser) = state.parser else {
          log.info("MIDIInputPortCreateWithBlock incoming traffic - unknown connection \(endpoint.asHex)")
          return
        }

        guard !state.quarantined else {
          log.info("MIDIInputPortCreateWithProtocol ignoring incomiing traffic due to quarantine")
          return
        }

        self.processPacketList(packetList: packetList, uniqueId: endpoint.uniqueId, parser: parser)
      }
    }

    guard result.wasSuccessful(log, "MIDIInputPortCreateWithProtocol") else { throw .inputPortCreationFailed(result) }
    state.withLock { [inputPort] in $0.inputPort = inputPort }
  }
}

extension MIDI {

  private func processPacketList(packetList: UnsafePointer<MIDIPacketList>, uniqueId: MIDIUniqueID, parser: MIDI1Parser) {
    log.debug("processPacketList - \(uniqueId.asHex)")
    for packet in packetList.unsafeSequence() {
      parser.parse(source: uniqueId, timestamp: packet.pointee.timeStamp, bytes: MIDIPacket.ByteCollection(packet))
    }
  }

  private func processEventList(eventList: UnsafePointer<MIDIEventList>, uniqueId: MIDIUniqueID, parser: MIDI2Parser) {
    log.debug("processEventList - \(uniqueId.asHex)")
    eventList.unsafeSequence().forEach { eventPacket in
      parser.parse(source: uniqueId, timestamp: eventPacket.pointee.timeStamp, words: eventPacket.words())
    }
  }

  private func updateConnections() {
    log.info("updateConnections - BEGIN")

    // Doing this just to dump the current state
    _ = self.sourceConnections

    let ourUniqueId = self.ourUniqueId
    let sources = KnownSources.all.filter { $0.uniqueId != ourUniqueId }
    // Sources that are already connected or rejected by the connection filter are skipped.
    let added = sources.compactMap { try? connectSource(endpoint: $0) }

    let disappeared = Array(activeConnections.subtracting(sources.uniqueIds))
    let removed = disappeared.flatMap { disconnectSource(uniqueId: $0) }

    let addedIds = added.map { $0.uniqueId }
    let removedIds = removed.map { $0.uniqueId }
    let activeConnections = state.withLock { state in
      state.activeConnections.formUnion(addedIds)
      state.activeConnections.subtract(removedIds)
      return state.activeConnections
    }
    scheduleStatusUpdate()

    log.debug("activeConnections: \(activeConnections.map(\.asHex))")
  }

  /**
   Connect to a source endpoint. Must be called on `connectionQueue`.

   - parameter endpoint: the endpoint to connect to
   - parameter unchecked: if `true` then do not consult the `connectionFilter`
   - returns: the endpoint
   - throws: `MIDIError` describing why the connection was not made
   */
  private func connectSource(endpoint: MIDIEndpointRef, unchecked: Bool = false) throws(MIDIError) -> MIDIEndpointRef {
    log.info("connectSource BEGIN - \(endpoint.logInfo)")

    let uniqueId = endpoint.uniqueId
    guard uniqueId != ourUniqueId else { throw .ownEndpoint(uniqueId) }

    guard !activeConnections.contains(uniqueId) else {
      log.debug("connectSource END - endpoint \(endpoint.asHex) already connected")
      throw .alreadyConnected(uniqueId)
    }

    guard unchecked || (connectionFilter?(uniqueId) ?? true) else {
      log.info("connectSource END - blocked by connectionFilter")
      throw .rejectedByConnectionFilter(uniqueId)
    }

    log.info("connecting endpoint - \(endpoint.logInfo)")

    // Legacy only supports MIDI v1 messages so we need MIDI1Parser. Otherwsise, use the MIDI2Parser which supports v1 and v2.
    let parser: Parser = self.midiProto == .legacy ? .v1(.init(midi: self)) : .v2(.init(midi: self))
    let connectionState = ConnectionState(parser: parser, quarantineDuration: configuration.quarantineDuration)
    state.withLock { $0.connectionState[endpoint] = connectionState }

    let status = MIDIPortConnectSource(inputPort, endpoint, endpoint.refCon)
    let success = status.wasSuccessful(log, "MIDIPortConnectSource")
    if success {
      // Record the connection before announcing it, so that `activeConnections` already holds it for consumers of the
      // event.
      state.withLock { _ = $0.activeConnections.insert(uniqueId) }
      scheduleStatusUpdate()
      emit(.connected(uniqueId))
    } else {
      state.withLock { _ = $0.connectionState.removeValue(forKey: endpoint) }
    }

    log.info("connectSource END - \(endpoint.logInfo): success: \(success)")
    guard success else { throw .connectionFailed(uniqueId, status) }
    return endpoint
  }

  private func disconnectSource(uniqueId: MIDIUniqueID) -> [MIDIEndpointRef] {
    log.info("disconnectSource BEGIN - \(uniqueId.asHex)")

    // Scan the known connections for endpoints that have the give uniqueId value and clean up their connection state.
    let (found, inputPort, wasConnected) = state.withLock { state in
      let wasConnected = state.activeConnections.remove(uniqueId) != nil
      state.groups.removeValue(forKey: uniqueId)
      state.channels.removeValue(forKey: uniqueId)
      let found = state.connectionState.keys.filter { $0.uniqueId == uniqueId }
      found.forEach { state.connectionState.removeValue(forKey: $0) }
      return (found, state.inputPort, wasConnected)
    }
    scheduleStatusUpdate()
    if wasConnected {
      emit(.disconnected(uniqueId))
    }

    // Disconnect from the endpoints outside of the lock. Return the collection of endpoint values that were affected.
    for endpoint in found {
      _ = MIDIPortDisconnectSource(inputPort, endpoint)
        .wasSuccessful(log, "MIDIPortDisconnectSource")
    }

    return Array(found)
  }

  private func initializeInputPort() {
    log.debug("initializeInputPort BEGIN")

    var inputPort = self.inputPort
    if KnownDestinations.matching(uniqueId: ourUniqueId).isEmpty {
      let uniqueId = inputPort.uniqueId
      state.withLock { $0.ourUniqueId = uniqueId }
    } else {
      inputPort.uniqueId = ourUniqueId
    }

    inputPort.set(kMIDIPropertyManufacturer, to: manufacturer)
    inputPort.set(kMIDIPropertyModel, to: model)
    inputPort.set(kMIDIPropertyDisplayName, to: inputPort.name)
    log.debug("initializeInputPort END")
  }

  private func configureNetworkConnections() {
    let enableNetworkConnections = self.enableNetworkConnections
    let mns = MIDINetworkSession.default()
    mns.isEnabled = enableNetworkConnections
    mns.connectionPolicy = enableNetworkConnections ? .anyone : .noOne

    log.debug("clientName: \(clientName)")
    log.debug("net session enabled: \(mns.isEnabled)")
    log.debug("net session networkPort: \(mns.networkPort)")
    log.debug("net session networkName: \(mns.networkName)")
    log.debug("net session localName: \(mns.localName)")
  }
}

private let log: Logger = .init(category: "MIDI")
