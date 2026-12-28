// Copyright © 2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

/// A fixed set of entities so that `KnownEntityCollection` can be tested without CoreMIDI, and so without any
/// dependence on what MIDI devices exist or how quickly the MIDI server reports them.
private enum FakeProvider: KnownEntityProvider {

  struct Entity {
    let endpoint: MIDIEndpointRef
    let uniqueId: MIDIUniqueID
    let name: String
    let displayName: String
  }

  static let entities: [Entity] = [
    .init(endpoint: 0x1001, uniqueId: 101, name: "Keys", displayName: "Studio Keys"),
    .init(endpoint: 0x1002, uniqueId: 102, name: "Pads", displayName: "Drum Pads"),
    .init(endpoint: 0x1003, uniqueId: 103, name: "Keys", displayName: "Stage Keys"),
  ]

  static var count: Int { entities.count }
  static func get(at index: Int) -> MIDIEndpointRef { entities[index].endpoint }
  static func uniqueId(of endpoint: MIDIEndpointRef) -> MIDIUniqueID { entity(endpoint).uniqueId }
  static func name(of endpoint: MIDIEndpointRef) -> String { entity(endpoint).name }
  static func displayName(of endpoint: MIDIEndpointRef) -> String { entity(endpoint).displayName }

  private static func entity(_ endpoint: MIDIEndpointRef) -> Entity {
    // Only endpoints from `entities` are ever handed back to the provider.
    entities.first { $0.endpoint == endpoint }!
  }
}

/// A provider with no entities.
private enum EmptyProvider: KnownEntityProvider {
  static var count: Int { 0 }
  static func get(at index: Int) -> MIDIEndpointRef { fatalError("EmptyProvider has no entities") }
}

private typealias FakeEntities = KnownEntityCollection<FakeProvider>
private typealias NoEntities = KnownEntityCollection<EmptyProvider>

struct KnownEntityCollectionTests {

  @Test func indexing() {
    let entities = FakeEntities()
    #expect(entities.startIndex == 0)
    #expect(entities.endIndex == 3)
    #expect(entities[0] == 0x1001)
    #expect(entities[2] == 0x1003)
  }

  @Test func iteration() {
    #expect(Array(FakeEntities()) == [0x1001, 0x1002, 0x1003])
    #expect(FakeEntities().count == 3)
  }

  @Test func all() {
    #expect(FakeEntities.all == [0x1001, 0x1002, 0x1003])
  }

  @Test func uniqueIds() {
    #expect(FakeEntities().uniqueIds == [101, 102, 103])
  }

  @Test func displayNames() {
    #expect(FakeEntities().displayNames == ["Studio Keys", "Drum Pads", "Stage Keys"])
  }

  @Test func `Match by name returns every entity with that name`() {
    #expect(FakeEntities.matching(name: "Keys") == [0x1001, 0x1003])
    #expect(FakeEntities.matching(name: "Pads") == [0x1002])
  }

  @Test func `Match by name does not use display name`() {
    #expect(FakeEntities.matching(name: "Drum Pads").isEmpty)
  }

  @Test func `Match by unique ID`() {
    #expect(FakeEntities.matching(uniqueId: 102) == [0x1002])
    #expect(FakeEntities.matching(uniqueId: 104).isEmpty)
  }

  @Test func `Empty collection`() {
    let entities = NoEntities()
    #expect(entities.isEmpty)
    #expect(Array(entities).isEmpty)
    #expect(NoEntities.all.isEmpty)
    #expect(entities.uniqueIds.isEmpty)
    #expect(entities.displayNames.isEmpty)
    #expect(NoEntities.matching(name: "Keys").isEmpty)
    #expect(NoEntities.matching(uniqueId: 101).isEmpty)
  }
}
