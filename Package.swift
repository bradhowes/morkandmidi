// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
  name: "MorkAndMIDI",
  platforms: [.iOS(.v17), .macOS(.v14)],
  products: [
    .library(name: "MorkAndMIDI", targets: ["MorkAndMIDI"]),
  ],
  dependencies: [],
  targets: [
    .target(
      name: "MorkAndMIDI",
      dependencies: [],
      swiftSettings: swiftSettings
    ),
    .testTarget(
      name: "MorkAndMIDITests",
      dependencies: ["MorkAndMIDI"],
      swiftSettings: swiftSettings
    ),
  ]
)

// Swift 6 language mode enables complete strict concurrency checking.
var swiftSettings: [SwiftSetting] {
  [
    .defaultIsolation(nil),
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .swiftLanguageMode(.v6)
  ]
}
