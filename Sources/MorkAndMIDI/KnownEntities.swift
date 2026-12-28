// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI

/**
 Swift collection that dynamically produces known MIDIEndpointRef values depending on the given provider.
 */
struct KnownEntityCollection<Provider: KnownEntityProvider>: Collection {
  typealias Index = Int
  typealias Element = MIDIEndpointRef

  var startIndex: Index { 0 }
  var endIndex: Index { Provider.count }

  func index(after index: Index) -> Index { index + 1 }
  subscript (index: Index) -> Element { Provider.get(at: index) }

  /// The display names of the entities, in order. Properties are looked up through `Provider`.
  var displayNames: [String] { map { Provider.displayName(of: $0) } }
  /// The unique IDs of the entities, in order. Properties are looked up through `Provider`.
  var uniqueIds: [MIDIUniqueID] { map { Provider.uniqueId(of: $0) } }

  static var all: [MIDIEndpointRef] { (0..<Provider.count).map { Provider.get(at: $0) } }
  static func matching(name: String) -> [MIDIEndpointRef] { all.filter { Provider.name(of: $0) == name } }
  static func matching(uniqueId: MIDIUniqueID) -> [MIDIEndpointRef] {
    all.filter { Provider.uniqueId(of: $0) == uniqueId }
  }
}

extension Collection where Element == MIDIEndpointRef {
  var uniqueIds: [MIDIUniqueID] { map { $0.uniqueId } }
}

typealias KnownSources = KnownEntityCollection<KnownSourcesProvider>
typealias KnownDestinations = KnownEntityCollection<KnownDestinationsProvider>

/**
 Source of the entities for a `KnownEntityCollection`. The property lookups default to querying CoreMIDI; tests can
 supply their own provider to get a fixed, deterministic set of entities.
 */
protocol KnownEntityProvider {
  static var count: Int { get }
  static func get(at index: Int) -> MIDIEndpointRef
  static func uniqueId(of endpoint: MIDIEndpointRef) -> MIDIUniqueID
  static func name(of endpoint: MIDIEndpointRef) -> String
  static func displayName(of endpoint: MIDIEndpointRef) -> String
}

extension KnownEntityProvider {
  static func uniqueId(of endpoint: MIDIEndpointRef) -> MIDIUniqueID { endpoint.uniqueId }
  static func name(of endpoint: MIDIEndpointRef) -> String { endpoint.name }
  static func displayName(of endpoint: MIDIEndpointRef) -> String { endpoint.displayName }
}

internal struct KnownSourcesProvider: KnownEntityProvider {
  static var count: Int { MIDIGetNumberOfSources() }
  static func get(at index: Int) -> MIDIEndpointRef { MIDIGetSource(index)}
}

internal struct KnownDestinationsProvider: KnownEntityProvider {
  static var count: Int { MIDIGetNumberOfDestinations() }
  static func get(at index: Int) -> MIDIEndpointRef { MIDIGetDestination(index)}
}
