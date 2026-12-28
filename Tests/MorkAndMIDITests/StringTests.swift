// Copyright © 2021-2026 Brad Howes. All rights reserved.

import Testing
@testable import MorkAndMIDI

struct StringTests {

  @Test func onlyAlphanumerics() {
    #expect("abc123XYZ" == "abc123XYZ".onlyAlphaNumerics)
    #expect("abc123XYZ" == "abc1.*23XYZ-".onlyAlphaNumerics)
    #expect("abc123XYZ" == "abc 123 \n\t XYZ".onlyAlphaNumerics)
    #expect("abc123XYZ" == "abc 🥰 123 🧡 XYZ".onlyAlphaNumerics)

    // Diacritics are supported but not symbols
    #expect("abcåbç123XYZ" == "abc åbç 123 ¥ XYZ".onlyAlphaNumerics)
  }
}
