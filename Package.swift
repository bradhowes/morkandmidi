// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
  name: "MorkAndMIDI",
  platforms: [.iOS(.v16), .macOS(.v13)],
  products: [
    .library(name: "MorkAndMIDI", targets: ["MorkAndMIDI"]),
  ],
  dependencies: [],
  targets: [
    .target(
      name: "MorkAndMIDI",
      dependencies: [],
      swiftSettings: [
        .defaultIsolation(nil),
        .enableExperimentalFeature("NonisolatedNonsendingByDefault"),
        .enableExperimentalFeature("StrictConcurrency"),
        .swiftLanguageMode(.v6)
      ]
    ),
    .testTarget(name: "MorkAndMIDITests", dependencies: ["MorkAndMIDI"]),
  ]
)
