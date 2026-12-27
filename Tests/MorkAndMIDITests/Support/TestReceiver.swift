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
  private struct State {
    var messages: [String] = []
    var groups: [UInt8] = []
    var sysExPayloads: [[UInt8]] = []
    var sysEx8Payloads: [[UInt8]] = []
  }

  private let state = OSAllocatedUnfairLock(initialState: State())

  /// Description of each message received, in order
  var received: [String] { state.withLock { $0.messages } }
  /// The group reported with each message received, in order (parallel to `received`)
  var receivedGroups: [UInt8] { state.withLock { $0.groups } }
  /// The payloads of the SysEx messages received, in order
  var sysExPayloads: [[UInt8]] { state.withLock { $0.sysExPayloads } }
  /// The payloads of the SysEx8 messages received, in order
  var sysEx8Payloads: [[UInt8]] { state.withLock { $0.sysEx8Payloads } }

  private func record(_ message: String, group: UInt8) {
    state.withLock {
      $0.messages.append(message)
      $0.groups.append(group)
    }
  }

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

  func noteOff(source: MIDIUniqueID, note: UInt8, velocity: UInt8, group: UInt8, channel: UInt8) {
    record("noteOff \(note) \(velocity)", group: group)
    fulfill(.noteOff)
  }
  func noteOff2(source: MIDIUniqueID, note: UInt8, velocity: UInt16, group: UInt8, channel: UInt8,
                attributeType: UInt8, attributeData: UInt16) {
    record("noteOff2 \(note) \(velocity) \(attributeType) \(attributeData)", group: group)
    fulfill(.noteOff)
  }
  func noteOn(source: MIDIUniqueID, note: UInt8, velocity: UInt8, group: UInt8, channel: UInt8) {
    record("noteOn \(note) \(velocity)", group: group)
    fulfill(.noteOn)
  }
  func noteOn2(source: MIDIUniqueID, note: UInt8, velocity: UInt16, group: UInt8, channel: UInt8,
               attributeType: UInt8, attributeData: UInt16) {
    record("noteOn2 \(note) \(velocity) \(attributeType) \(attributeData)", group: group)
    fulfill(.noteOn)
  }
  func polyphonicKeyPressure(source: MIDIUniqueID, note: UInt8, pressure: UInt8, group: UInt8, channel: UInt8) {
    record("polyphonicKeyPressure \(note) \(pressure)", group: group)
  }
  func polyphonicKeyPressure2(source: MIDIUniqueID, note: UInt8, pressure: UInt32, group: UInt8, channel: UInt8) {
    record("polyphonicKeyPressure2 \(note) \(pressure)", group: group)
  }
  func controlChange(source: MIDIUniqueID, controller: UInt8, value: UInt8, group: UInt8, channel: UInt8) {
    record("controlChange \(controller) \(value)", group: group)
  }
  func controlChange2(source: MIDIUniqueID, controller: UInt8, value: UInt32, group: UInt8, channel: UInt8) {
    record("controlChange2 \(controller) \(value)", group: group)
  }
  func programChange(source: MIDIUniqueID, program: UInt8, group: UInt8, channel: UInt8) {
    record("programChange \(program)", group: group)
  }
  func programChange2(source: MIDIUniqueID, program: UInt8, bank: UInt16?, group: UInt8, channel: UInt8) {
    record("programChange2 \(program) \(bank.map { String($0) } ?? "nil")", group: group)
  }
  func channelPressure(source: MIDIUniqueID, pressure: UInt8, group: UInt8, channel: UInt8) {
    record("channelPressure \(pressure)", group: group)
  }
  func channelPressure2(source: MIDIUniqueID, pressure: UInt32, group: UInt8, channel: UInt8) {
    record("channelPressure2 \(pressure)", group: group)
  }
  func pitchBendChange(source: MIDIUniqueID, value: UInt16, group: UInt8, channel: UInt8) {
    record("pitchBendChange \(value)", group: group)
  }
  func pitchBendChange2(source: MIDIUniqueID, value: UInt32, group: UInt8, channel: UInt8) {
    record("pitchBendChange2 \(value)", group: group)
  }
  func timeCodeQuarterFrame(source: MIDIUniqueID, value: UInt8, group: UInt8) {
    record("timeCodeQuarterFrame \(value)", group: group)
  }
  func songPositionPointer(source: MIDIUniqueID, value: UInt16, group: UInt8) {
    record("songPositionPointer \(value)", group: group)
  }
  func songSelect(source: MIDIUniqueID, value: UInt8, group: UInt8) {
    record("songSelect \(value)", group: group)
  }
  func tuneRequest(source: MIDIUniqueID, group: UInt8) {
    record("tuneRequest", group: group)
  }
  func timingClock(source: MIDIUniqueID, group: UInt8) {
    record("timingClock", group: group)
  }
  func startCurrentSequence(source: MIDIUniqueID, group: UInt8) {
    record("startCurrentSequence", group: group)
  }
  func continueCurrentSequence(source: MIDIUniqueID, group: UInt8) {
    record("continueCurrentSequence", group: group)
  }
  func stopCurrentSequence(source: MIDIUniqueID, group: UInt8) {
    record("stopCurrentSequence", group: group)
  }
  func activeSensing(source: MIDIUniqueID, group: UInt8) {
    record("activeSensing", group: group)
  }
  func systemReset(source: MIDIUniqueID, group: UInt8) {
    record("systemReset", group: group)
  }
  func systemExclusive(source: MIDIUniqueID, data: [UInt8], group: UInt8) {
    state.withLock { $0.sysExPayloads.append(data) }
    record("systemExclusive \(data.count)", group: group)
  }
  func systemExclusive8(source: MIDIUniqueID, data: [UInt8], streamId: UInt8, group: UInt8) {
    state.withLock { $0.sysEx8Payloads.append(data) }
    record("systemExclusive8 \(data.count) stream \(streamId)", group: group)
  }
  func registeredPerNoteControllerChange(source: MIDIUniqueID, note: UInt8, controller: UInt8, value: UInt32,
                                         group: UInt8, channel: UInt8) {
    record("registeredPerNoteControllerChange \(note) \(controller) \(value) ch \(channel)", group: group)
  }
  func assignablePerNoteControllerChange(source: MIDIUniqueID, note: UInt8, controller: UInt8, value: UInt32,
                                         group: UInt8, channel: UInt8) {
    record("assignablePerNoteControllerChange \(note) \(controller) \(value) ch \(channel)", group: group)
  }
  func registeredControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: UInt32, group: UInt8,
                                  channel: UInt8) {
    record("registeredControllerChange \(bank) \(index) \(value) ch \(channel)", group: group)
  }
  func assignableControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: UInt32, group: UInt8,
                                  channel: UInt8) {
    record("assignableControllerChange \(bank) \(index) \(value) ch \(channel)", group: group)
  }
  func relativeRegisteredControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: Int32, group: UInt8,
                                          channel: UInt8) {
    record("relativeRegisteredControllerChange \(bank) \(index) \(value) ch \(channel)", group: group)
  }
  func relativeAssignableControllerChange(source: MIDIUniqueID, bank: UInt8, index: UInt8, value: Int32, group: UInt8,
                                          channel: UInt8) {
    record("relativeAssignableControllerChange \(bank) \(index) \(value) ch \(channel)", group: group)
  }
  func perNoteManagement(source: MIDIUniqueID, note: UInt8, detach: Bool, reset: Bool, group: UInt8, channel: UInt8) {
    record("perNoteManagement \(note) \(detach) \(reset) ch \(channel)", group: group)
  }
  func perNotePitchBendChange(source: MIDIUniqueID, note: UInt8, value: UInt32, group: UInt8, channel: UInt8) {
    record("perNotePitchBendChange \(note) \(value) ch \(channel)", group: group)
  }
}
