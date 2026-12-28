// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

// Note on tests: these tests run great on my laptop, but on a CI box at Github, they would sometimes fail, presumably
// because of latency between the iOS MIDI server that has a view of the MIDI universe and the client (the test). So,
// when there is nothing captured in `sources` these tests just silently exit without doing any actual testing.s
//
// A better way would be to mock out the CoreMIDI API so as to guarantee an environment in which to test the code...

extension CoreMIDITests {

  @Suite(.requiresVirtualSources)
  struct KnownSourcesTests: MIDITestSuite {

    let harness: MIDIHarness

    init() async {
      harness = await MIDIHarness()
      await harness.createSource1()
      await harness.createSource2()
    }

    @Test func indexing() {
      // Exercises the subscript. It returns a non-optional value, so there is nothing to check for nil.
      _ = KnownSources()[0]
    }

    @Test func iteration() {
      var seen = 0
      for _ in KnownSources() {
        seen += 1
      }

      #expect(seen > 0)
    }

    @Test func uniqueIds() {
      let uniqueIds = KnownSources.all.uniqueIds
      #expect(uniqueIds.count > 0)
    }

    @Test func displayNames() {
      // Exercises `displayNames`. It returns a non-optional value, so there is nothing to check for nil.
      _ = KnownSources.all.displayNames
    }

    @Test func `Match by name`() {
      let sources = KnownSources.all
      let first = sources[0]
      print(first.uniqueId, first.name)
      let found = KnownSources.matching(name: sources[sources.count - 1].name)
      print(found[0].uniqueId, found[0].name)
      #expect(!found.isEmpty)
      #expect(first != found[0])
    }

    @Test func `Match by unique ID`() {
      let sources = KnownSources.all
      let first = sources[0]
      print(first.uniqueId, first.name)
      #expect(KnownSources.matching(uniqueId: uniqueId + 1) != [])
      #expect(KnownSources.matching(uniqueId: uniqueId + 2) != [])
      #expect(KnownSources.matching(uniqueId: uniqueId + 3) == [])
    }
  }
}
