// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI
import Foundation

/**
 Connects to any and all MIDI sources, processing all messages it sees. There really is no API right now. Just create
 an instance and set the `receiver` (aka delegate) to receive the incoming MIDI traffic.
 */
public final class MIDI: NSObject, @unchecked Sendable {
  /// The MIDI protocol we are expecting.
  public let midiProto: MIDIProto
  /// Collection of endpoint unique IDs and the last channel ID found in a MIDI message from that endpoint
  @objc dynamic
  public private(set) var channels = [MIDIUniqueID: Int]()
  /// MIDI v2 groups that have been seen
  @objc dynamic
  public private(set) var groups = [MIDIUniqueID: Int]()
  /// Collection of connection IDs that are connected to our input port.
  @objc dynamic
  public private(set) var activeConnections = Set<MIDIUniqueID>()
  /// Returns `true` when the MIDI service is running and accepting messages
  public var isRunning: Bool { inputPort != MIDIPortRef() }
  /// The model identifier assigned to the input port
  public var model: String {
    get { self.inputPort.model }
    set { self.inputPort.model = newValue }
  }
  /// The manufacturer identifier assigned to the input port
  public var manufacturer: String {
    get { self.inputPort.manufacturer }
    set { self.inputPort.manufacturer = newValue }
  }
  /// Configure if network connections are allowed
  public var enableNetworkConnections: Bool = true {
    didSet {
      configureNetworkConnections()
    }
  }

  public private(set) var client: MIDIClientRef = .init()
  public private(set) var inputPort: MIDIPortRef = .init()
  public private(set) var ourUniqueId: MIDIUniqueID

  public let clientName: String
  private lazy var inputPortName = clientName + " In"

  enum Parser {
    case v1(MIDI1Parser)
    case v2(MIDI2Parser)
  }

  struct ConnectionState {
    let parser: Parser
    let refCon: UnsafeMutablePointer<MIDIEndpointRef>
    let quarantineCutoff: ContinuousClock.Instant

    var quarantined: Bool { .now < quarantineCutoff }

    init(parser: Parser, refCon: UnsafeMutablePointer<MIDIEndpointRef>, quarantineDuration: Duration = .zero) {
      self.parser = parser
      self.refCon = refCon
      self.quarantineCutoff = .now + quarantineDuration
    }
  }

  private var connectionState: [MIDIEndpointRef:ConnectionState] = [:]
  private let quarantineDuration: Duration

  /**
   Current state of a MIDI connection to the inputPort
   */
  public struct SourceConnectionState: Equatable {
    /// Unique ID for the device endpoint to connect to
    public let uniqueId: MIDIUniqueID
    /// The display name for the endpoint
    public let displayName: String
    /// True if connected to it and able to receive MIDI commands from endpoint
    public let connected: Bool
    /// Last seen channel in a MIDI message from this device
    public let channel: Int?
    /// Last seen group in a MIDI message from this device
    public let group: Int?

    public init(uniqueId: MIDIUniqueID, displayName: String, connected: Bool, channel: Int? = nil, group: Int? = nil) {
      self.uniqueId = uniqueId
      self.displayName = displayName
      self.connected = connected
      self.channel = channel
      self.group = group
    }
  }

  /// Obtain current state of MIDI connections
  public var sourceConnections: [SourceConnectionState] {
    KnownSources.all.map { endpoint in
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
parser: \(state.parser) \
refCon: \(state.refCon)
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

  /// Delegate which will receive incoming MIDI messages
  public weak var receiver: Receiver?

  /// Delegate which will receive notification about MIDI connectivity
  public weak var monitor: Monitor?
  private lazy var eventQueue: DispatchQueue = {
    let name = clientName.isEmpty ? UUID().uuidString : clientName.onlyAlphaNumerics
    let eventQueueName = "\(Bundle.main.bundleIdentifier ?? "com.braysoft.MorkAndMIDI").midi.\(name).events"
    return DispatchQueue(
      label: eventQueueName,
      qos: .userInitiated,
      attributes: [],
      autoreleaseFrequency: .workItem,
      target: .global(qos: .userInitiated)
    )
  }()

  /**
   Create new instance. Initializes CoreMIDI and creates an input port to receive MIDI traffic.

   - parameter clientName: the name for the MIDI client. This will be visible to in CoreMIDI queries
   - parameter uniqueId: the unique ID to use for the input port of the client
   - parameter midiProto: the Apple MIDI protocol / API to use
   */
  public init(clientName: String, uniqueId: MIDIUniqueID, midiProto: MIDIProto = .v1_0, quarantineDuration: Duration = .zero) {
    self.midiProto = midiProto
    self.clientName = clientName
    self.ourUniqueId = uniqueId
    self.quarantineDuration = quarantineDuration
    super.init()
  }

  /**
   Tear down MIDI plumbing.
   */
  deinit {
    monitor?.willUninitialize()
  }
}

extension MIDI {

  /**
   Begin MIDI processing.
   */
  @discardableResult
  public func start() -> Bool {
    guard Thread.isMainThread else { fatalError("MIDI must start on the main thread for proper operation.") }
    guard inputPort == MIDIPortRef() else { return false }
    guard createClient() else { return false }
    monitor?.didInitialize()

    guard createInputPort() else { return false }
    initializeInputPort()
    monitor?.didCreate(inputPort: inputPort)

    configureNetworkConnections()
    self.eventQueue.async { [weak self] in
      self?.updateConnections()
    }

    monitor?.didStart()
    return true
  }

  /**
   End MIDI processing.
   */
  public func stop() {
    if inputPort != MIDIPortRef() {
      monitor?.willDelete(inputPort: inputPort)
      MIDIPortDispose(inputPort)
        .wasSuccessful(log, "MIDIPortDispose")
      inputPort = MIDIPortRef()

      // NOTE: according to note about MIDIClientDispose this should not be called since it could leave the app without
      // MIDI connectivity. All will be cleaned up upon app exit.
      // MIDIClientDispose(client)
      //  .wasSuccessful(log, "MIDIClientDispose")
    }

    channels.removeAll()
    groups.removeAll()
    activeConnections.removeAll()
    _ = connectionState.map { $0.1.refCon.deallocate() }
    connectionState.removeAll()

    monitor?.didStop()
  }

  /**
   Associate a channel number with the unique ID of a connection endpoint. Called by a parser to convey what group/channel is
   currenty being sent from a connection.

   - parameter uniqueId: the uniqueId of the endpoints
   - parameter channel: the channel number
   */
  public func updateEndpointInfo(uniqueId: MIDIUniqueID, group: Int, channel: Int) {
    log.debug("updateEndpointInfo - uniqueId: \(uniqueId.asHex) group: \(group) channel: \(channel)")
    groups[uniqueId] = group
    channels[uniqueId] = channel
    monitor?.didSee(uniqueId: uniqueId, group: group, channel: channel)
  }

  /**
   Establish a connection to the endpoint with the given unique ID

   - parameter uniqueId: the unique ID of the endpoint
   - parameter unchecked: if `true` then do not ask a `monitor` to validate the connection
   - returns: true if established
   */
  public func connect(to uniqueId: MIDIUniqueID, unchecked: Bool = false) -> Bool {
    let endpoints = KnownSources.matching(uniqueId: uniqueId)
    guard endpoints.count == 1 else {
      log.info("connect - invalid endpoints: \(endpoints.map(\.logInfo))")
      return false
    }
    return eventQueue.sync {
      guard self.connectSource(endpoint: endpoints[0], unchecked: unchecked) != nil else { return false }
      self.activeConnections.insert(uniqueId)
      return true
    }
  }

  /**
   Remove a connection from the endpoint with the given unique ID

   - parameter uniqueId: the unique ID of the endpoint
   - returns: true if disconnected
   */
  public func disconnect(from uniqueId: MIDIUniqueID) {
    eventQueue.sync {
      _ = self.disconnectSource(uniqueId: uniqueId)
      self.activeConnections.remove(uniqueId)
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
  func createClient() -> Bool {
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
        self.eventQueue.async {
          self.updateConnections()
        }
      }
    }

    return result.wasSuccessful(log, "MIDIClientCreateWithBlock")
  }

  func createInputPort() -> Bool {
    guard inputPort == MIDIEndpointRef() else { return false }
    let inputPortName = inputPortName as CFString
    let result: OSStatus
    if let midiProtocol = midiProto.midiProtocolId {
      log.debug("creating input port with protocol \(midiProtocol.rawValue) (event lists)")
      result = MIDIInputPortCreateWithProtocol(client, inputPortName, midiProtocol, &inputPort) { [weak self] eventList, refCon in
        guard let self, let refCon else { return }
        let endpoint = MIDIEndpointRef.unbox(refCon)

        guard let state = self.connectionState[endpoint],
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
        let endpoint = MIDIEndpointRef.unbox(refCon)

        guard let state = self.connectionState[endpoint],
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

    return result.wasSuccessful(log, "MIDIInputPortCreateWithProtocol")
  }
}

extension MIDI {

  private func processPacketList(packetList: UnsafePointer<MIDIPacketList>, uniqueId: MIDIUniqueID, parser: MIDI1Parser) {
    log.debug("processPacketList - \(uniqueId.asHex)")
    for packet in packetList.unsafeSequence() {
      parser.parse(source: uniqueId, bytes: MIDIPacket.ByteCollection(packet))
    }
  }

  private func processEventList(eventList: UnsafePointer<MIDIEventList>, uniqueId: MIDIUniqueID, parser: MIDI2Parser) {
    log.debug("processEventList - \(uniqueId.asHex)")
    eventList.unsafeSequence().forEach { eventPacket in
      parser.parse(source: uniqueId, words: eventPacket.words())
    }
  }

  private func updateConnections() {
    log.info("updateConnections - BEGIN")
    monitor?.willUpdateConnections()

    // Doing this just to dump the current state
    _ = self.sourceConnections

    let sources = KnownSources.all.filter { $0.uniqueId != ourUniqueId }
    let added = sources.compactMap { connectSource(endpoint: $0) }

    let disappeared = activeConnections.subtracting(sources.uniqueIds)
    let removed = disappeared.flatMap { disconnectSource(uniqueId: $0) }

    activeConnections.formUnion(added.map { $0.uniqueId })
    activeConnections.subtract(removed.map { $0.uniqueId })

    log.debug("activeConnections: \(activeConnections.map(\.asHex))")

    monitor?.didUpdateConnections(connected: added, disappeared: disappeared.map { $0 })
  }

  private func connectSource(endpoint: MIDIEndpointRef, unchecked: Bool = false) -> MIDIEndpointRef? {
    log.info("connectSource BEGIN - \(endpoint.logInfo)")

    let uniqueId = endpoint.uniqueId
    guard uniqueId != ourUniqueId else { return nil }

    guard !activeConnections.contains(uniqueId) else {
      log.debug("connectSource END - endpoint \(endpoint.asHex) already connected")
      return nil
    }

    guard unchecked || (monitor?.shouldConnect(to: uniqueId) ?? true) else {
      log.info("connectSource END - blocked by monitor")
      return nil
    }

    log.info("connecting endpoint - \(endpoint.logInfo)")

    if let state = connectionState.removeValue(forKey: endpoint) {
      state.refCon.deallocate()
    }

    let refCon = endpoint.boxed
    let parser: Parser = self.midiProto == .legacy ? .v1(.init(midi: self)) : .v2(.init(midi: self))
    connectionState[endpoint] = .init(parser: parser, refCon: refCon, quarantineDuration: quarantineDuration)

    let success = MIDIPortConnectSource(inputPort, endpoint, endpoint.boxed)
      .wasSuccessful(log, "MIDIPortConnectSource")
    if success {
      // Legacy only supports MIDI v1 messages so we need MIDI1Parser. Otherwsise, use the MIDI2Parser which supports v1 and v2.
      monitor?.didConnect(to: endpoint.uniqueId)
    }

    log.info("connectSource END - \(endpoint.logInfo): success: \(success)")
    return success ? endpoint : nil
  }

  private func disconnectSource(uniqueId: MIDIUniqueID) -> [MIDIEndpointRef] {
    log.info("disconnectSource BEGIN - \(uniqueId.asHex)")

    activeConnections.remove(uniqueId)
    groups.removeValue(forKey: uniqueId)
    channels.removeValue(forKey: uniqueId)

    // Scan the known connections for endpoints that have the give uniqueId value.
    // Disconnect from the endpoint and clean up their connection state.
    // Return the collection of endpoint values that were affected.
    let found = connectionState.filter { $0.0.uniqueId == uniqueId }
    return found.map { endpoint, state in
      _ = MIDIPortDisconnectSource(inputPort, endpoint)
        .wasSuccessful(log, "MIDIPortDisconnectSource")
      state.refCon.deallocate()
      connectionState.removeValue(forKey: endpoint)
      return endpoint
    }
  }

  private func initializeInputPort() {
    log.debug("initializeInputPort BEGIN")

    if KnownDestinations.matching(uniqueId: ourUniqueId).isEmpty {
      ourUniqueId = inputPort.uniqueId
    } else {
      inputPort.uniqueId = ourUniqueId
    }

    inputPort.set(kMIDIPropertyManufacturer, to: manufacturer)
    inputPort.set(kMIDIPropertyModel, to: model)
    inputPort.set(kMIDIPropertyDisplayName, to: inputPort.name)
    log.debug("initializeInputPort END")
  }

  private func configureNetworkConnections() {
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
