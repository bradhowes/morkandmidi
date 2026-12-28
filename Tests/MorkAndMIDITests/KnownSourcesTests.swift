// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

// The behavior of `KnownEntityCollection` is covered deterministically in `KnownEntityCollectionTests` using a fake
// provider. This suite only checks that the CoreMIDI-backed `KnownSources` sees real virtual sources. The harness does
// not finish creating a source until CoreMIDI has reported the setup change, so the sources are visible by the time a
// test runs.

extension CoreMIDITests {

  @Suite(.requiresVirtualSources)
  struct KnownSourcesTests: MIDITestSuite {

    let harness: MIDIHarness

    init() async {
      harness = await MIDIHarness()
      await harness.createSource1()
      await harness.createSource2()
    }

    @Test func `Known sources include virtual sources`() throws {
      let sources = Array(KnownSources())
      #expect(sources.contains(source1))
      #expect(sources.contains(source2))
      #expect(KnownSources.all == sources)

      let byUniqueId = KnownSources.matching(uniqueId: uniqueId + 1)
      #expect(byUniqueId == [source1])
      #expect(KnownSources.matching(uniqueId: uniqueId + 2) == [source2])
      #expect(KnownSources.matching(uniqueId: uniqueId + 3).isEmpty)

      #expect(KnownSources.matching(name: "Source1").contains(source1))
      let index = try #require(sources.firstIndex(of: source2))
      #expect(KnownSources().uniqueIds[index] == uniqueId + 2)
      #expect(KnownSources().displayNames[index] == source2.displayName)
    }
  }
}
