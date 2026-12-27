// Copyright © 2021-2026 Brad Howes. All rights reserved.
import os
@testable import MorkAndMIDI
import CoreMIDI
import XCTest

/// Test monitor. Conforming to `Monitor` makes it `@MainActor`, so its state needs no locking.
internal final class TestMonitor: Monitor {

  typealias Fulfiller = @Sendable () -> Void

  enum ExpectationKind: CustomStringConvertible, Equatable, Hashable {
    case didInitialize
    case willUninitialize
    case didCreateInputPort
    case willDeleteInputPort
    case didStart
    case didStop
    case didConnectTo
    case willUpdateConnections
    case didUpdateConnections
    case didSee

    var description: String {
      switch self {
      case .didInitialize: return "didInitialize"
      case .willUninitialize: return "willUnitialize"
      case .didCreateInputPort: return "didCreateInputPort"
      case .willDeleteInputPort: return "willDeleteInputPort"
      case .didStart: return "didStart"
      case .didStop: return "didStop"
      case .didConnectTo: return "didConnectTo"
      case .willUpdateConnections: return "willUpdateConnections"
      case .didUpdateConnections: return "didUpdateConnections"
      case .didSee: return "didSee"
      }
    }
  }

  let expected: ExpectationKind?
  let fulfiller: Fulfiller?

  private(set) var didConnectToValues = [MIDIUniqueID]()
  private(set) var didSeeValues = [(uniqueId: MIDIUniqueID, group: Int, channel: Int)]()

  init() {
    self.expected = nil
    self.fulfiller = nil
  }

  init(expected: ExpectationKind, fulfiller: @escaping Fulfiller) {
    self.expected = expected
    self.fulfiller = fulfiller
  }

  func fulfill(_ kind: ExpectationKind) { if kind == expected { fulfiller?() } }
}

internal extension TestMonitor {

  func didInitialize() { fulfill(.didInitialize) }

  func willUninitialize() { fulfill(.willUninitialize) }
  func didCreate(inputPort: MIDIPortRef) { fulfill(.didCreateInputPort) }
  func willDelete(inputPort: MIDIPortRef) { fulfill(.willDeleteInputPort) }
  func didStart() { fulfill(.didStart) }
  func didStop() { fulfill(.didStop) }
  func willUpdateConnections() { fulfill(.willUpdateConnections) }

  func didConnect(to uniqueId: MIDIUniqueID) {
    didConnectToValues.append(uniqueId)
    fulfill(.didConnectTo)
  }

  func didUpdateConnections(connected: [MIDIEndpointRef], disappeared: [MIDIUniqueID]) {
    fulfill(.didUpdateConnections)
  }

  func didSee(uniqueId: MIDIUniqueID, group: Int, channel: Int) {
    didSeeValues.append((uniqueId: uniqueId, group: group, channel: channel))
    fulfill(.didSee)
  }
}

extension XCTestCase {

  public func delay(sec timeout: Double) {
    let delayExpectation = XCTestExpectation()
    delayExpectation.isInverted = true
    wait(for: [delayExpectation], timeout: timeout)
  }

  struct Timer {
    let start = Date()
    var elapsed: TimeInterval { start.distance(to: Date()) }
  }

  public func checkUntil(elapsed: TimeInterval, pause: Double = 0.1, _ condition: () -> Bool) {
    let timer = Timer()
    while !condition() && timer.elapsed < elapsed {
      delay(sec: pause)
    }
    XCTAssertTrue(timer.elapsed < elapsed)
  }
}
