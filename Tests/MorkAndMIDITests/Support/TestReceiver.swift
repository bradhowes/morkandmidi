// Copyright © 2021-2026 Brad Howes. All rights reserved.
import os
@testable import MorkAndMIDI
import CoreMIDI
import XCTest

internal final class TestReceiver: Receiver {
  typealias Fulfiller = @Sendable () -> Void

  enum ExpectationKind: String {
    case noteOff
    case noteOn
  }

  // Receiver methods are called on CoreMIDI threads while tests read the results on the main thread.
  private let state = OSAllocatedUnfairLock(initialState: [String]())

  var received: [String] { state.withLock { $0 } }

  private func record(_ message: String) { state.withLock { $0.append(message) } }

  let expected: ExpectationKind?
  let fulfiller: Fulfiller?

  init() {
    self.expected = nil
    self.fulfiller = nil
  }

  init(expected: ExpectationKind, fulfiller: @escaping Fulfiller) {
    self.expected = expected
    self.fulfiller = fulfiller
  }

  func fulfill(_ kind: ExpectationKind) { if kind == expected { fulfiller?() } }

  func noteOff(source: MIDIUniqueID, note: UInt8, velocity: UInt8, channel: UInt8) {
    record("noteOff \(note) \(velocity)")
    fulfill(.noteOff)
  }
  func noteOff2(source: MIDIUniqueID, note: UInt8, velocity: UInt16, channel: UInt8, attributeType: UInt8,
                attributeData: UInt16) {
    record("noteOff2 \(note) \(velocity) \(attributeType) \(attributeData)")
    fulfill(.noteOff)
  }
  func noteOn(source: MIDIUniqueID, note: UInt8, velocity: UInt8, channel: UInt8) {
    record("noteOn \(note) \(velocity)")
    fulfill(.noteOn)
  }
  func noteOn2(source: MIDIUniqueID, note: UInt8, velocity: UInt16, channel: UInt8, attributeType: UInt8,
               attributeData: UInt16) {
    record("noteOn2 \(note) \(velocity) \(attributeType) \(attributeData)")
    fulfill(.noteOn)
  }
  func polyphonicKeyPressure(source: MIDIUniqueID, note: UInt8, pressure: UInt8, channel: UInt8) {
    record("polyphonicKeyPressure \(note) \(pressure)")
  }
  func polyphonicKeyPressure2(source: MIDIUniqueID, note: UInt8, pressure: UInt32, channel: UInt8) {
    record("polyphonicKeyPressure2 \(note) \(pressure)")
  }
  func controlChange(source: MIDIUniqueID, controller: UInt8, value: UInt8, channel: UInt8) {
    record("controlChange \(controller) \(value)")
  }
  func controlChange2(source: MIDIUniqueID, controller: UInt8, value: UInt32, channel: UInt8) {
    record("controlChange2 \(controller) \(value)")
  }
  func programChange(source: MIDIUniqueID, program: UInt8, channel: UInt8) {
    record("programChange \(program)")
  }
  func programChange2(source: MIDIUniqueID, program: UInt8, bank: UInt16, channel: UInt8) {
    record("programChange2 \(program) \(bank)")
  }
  func channelPressure(source: MIDIUniqueID, pressure: UInt8, channel: UInt8) {
    record("channelPressure \(pressure)")
  }
  func channelPressure2(source: MIDIUniqueID, pressure: UInt32, channel: UInt8) {
    record("channelPressure2 \(pressure)")
  }
  func pitchBendChange(source: MIDIUniqueID, value: UInt16, channel: UInt8) {
    record("pitchBendChange \(value)")
  }
  func pitchBendChange2(source: MIDIUniqueID, value: UInt32, channel: UInt8) {
    record("pitchBendChange2 \(value)")
  }
  func timeCodeQuarterFrame(source: MIDIUniqueID, value: UInt8) {
    record("timeCodeQuarterFrame \(value)")
  }
  func songPositionPointer(source: MIDIUniqueID, value: UInt16) {
    record("songPositionPointer \(value)")
  }
  func songSelect(source: MIDIUniqueID, value: UInt8) {
    record("songSelect \(value)")
  }
  func tuneRequest(source: MIDIUniqueID) {
    record("tuneRequest")
  }
  func timingClock(source: MIDIUniqueID) {
    record("timingClock")
  }
  func startCurrentSequence(source: MIDIUniqueID) {
    record("startCurrentSequence")
  }
  func continueCurrentSequence(source: MIDIUniqueID) {
    record("continueCurrentSequence")
  }
  func stopCurrentSequence(source: MIDIUniqueID) {
    record("stopCurrentSequence")
  }
  func activeSensing(source: MIDIUniqueID) {
    record("activeSensing")
  }
  func systemReset(source: MIDIUniqueID) {
    record("systemReset")
  }
  func registeredPerNoteControllerChange(source: MIDIUniqueID, note: UInt8, controller: UInt8, value: UInt32) {
    record("registeredPerNoteControllerChange \(note) \(controller) \(value)")
  }
  func assignablePerNoteControllerChange(source: MIDIUniqueID, note: UInt8, controller: UInt8, value: UInt32) {
    record("assignablePerNoteControllerChange \(note) \(controller) \(value)")
  }
  func registeredControllerChange(source: MIDIUniqueID, controller: UInt16, value: UInt32) {
    record("registeredControllerChange \(controller) \(value)")
  }
  func assignableControllerChange(source: MIDIUniqueID, controller: UInt16, value: UInt32) {
    record("assignableControllerChange \(controller) \(value)")
  }
  func relativeRegisteredControllerChange(source: MIDIUniqueID, controller: UInt16, value: Int32) {
    record("relativeRegisteredControllerChange \(controller) \(value)")
  }
  func relativeAssignableControllerChange(source: MIDIUniqueID, controller: UInt16, value: Int32) {
    record("relativeAssignableControllerChange \(controller) \(value)")
  }
  func perNoteManagement(source: MIDIUniqueID, note: UInt8, detach: Bool, reset: Bool) {
    record("perNoteManagement \(note) \(detach) \(reset)")
  }
  func perNotePitchBendChange(source: MIDIUniqueID, note: UInt8, value: UInt32) {
    record("perNotePitchBendChange \(note) \(value)")
  }
}
