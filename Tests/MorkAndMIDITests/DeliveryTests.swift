// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI
import Testing
@testable import MorkAndMIDI

/// Tests of the three ways `MIDI` delivers events. Words are fed straight to a parser, so CoreMIDI is not used.
struct DeliveryTests {

  let noteOn = UInt32(0x20_91_3C_40)
  let sysEx = [UInt32(0x30_02_01_02), UInt32(0x00)]  // complete SysEx7 message with payload [1, 2]

  func makeMIDI(eventQueueCapacity: Int = 0) -> MIDI {
    MIDI(configuration: .init(clientName: "DeliveryTests", uniqueId: 1, midiProto: .v2_0,
                              eventQueueCapacity: eventQueueCapacity))
  }

  func send(_ words: [UInt32], to parser: MIDI2Parser, timestamp: MIDITimeStamp = 0) {
    let builder = MIDIEventPacket.Builder(maximumNumberMIDIWords: 64)
    words.forEach { builder.append($0) }
    builder.withUnsafePointer { pointer in
      parser.parse(source: 456, timestamp: timestamp, words: pointer.words())
    }
  }

  @Test func `Configuration is normalized`() {
    let midi = MIDI(configuration: .init(clientName: "x", uniqueId: 1, maxSysExSize: -1, maxSysEx8PoolSize: -2,
                                         eventQueueCapacity: -3))
    #expect(midi.configuration.maxSysExSize == 0)
    #expect(midi.configuration.maxSysEx8PoolSize == 0)
    #expect(midi.configuration.eventQueueCapacity == 0)
    #expect(midi.eventQueue == nil)
  }

  @Test func `Event queue exists only when configured`() {
    #expect(makeMIDI().eventQueue == nil)
    #expect(makeMIDI(eventQueueCapacity: 100).eventQueue?.capacity == 128)
  }

  @Test func `Event queue receives all events including SysEx`() {
    let midi = makeMIDI(eventQueueCapacity: 16)
    let parser = MIDI2Parser(midi: midi)
    send([noteOn] + sysEx + [noteOn], to: parser, timestamp: 42)
    guard let queue = midi.eventQueue else {
      Issue.record("missing event queue")
      return
    }
    var drained = [MIDIEvent]()
    queue.drain(through: 42) { drained.append($0) }
    #expect(drained.map(\.message) == [.noteOn1(1, 60, 64), .systemExclusive(data: [1, 2]), .noteOn1(1, 60, 64)])
    #expect(drained.allSatisfy { $0.timestamp == 42 })
  }

  @Test func `Event queue alone counts as a consumer`() {
    let midi = makeMIDI(eventQueueCapacity: 16)
    let parser = MIDI2Parser(midi: midi)
    send([noteOn], to: parser)
    #expect(midi.eventQueue?.count == 1)
  }

  @Test func `All consumers receive the same events`() async {
    let midi = makeMIDI(eventQueueCapacity: 16)
    let recorder = EventRecorder()
    recorder.attach(to: midi)
    let stream = midi.events()
    let parser = MIDI2Parser(midi: midi)
    send([noteOn] + sysEx, to: parser)

    let expected: [MIDIMessage] = [.noteOn1(1, 60, 64), .systemExclusive(data: [1, 2])]
    #expect(recorder.messages == expected)

    var streamed = [MIDIMessage]()
    for await event in stream {
      streamed.append(event.message)
      if streamed.count == expected.count { break }
    }
    #expect(streamed == expected)
    #expect(midi.eventQueue?.pop()?.message == expected[0])
    #expect(midi.eventQueue?.pop()?.message == expected[1])
    #expect(midi.eventQueue?.pop() == nil)
  }

  @Test func `Each stream is independent`() async {
    let midi = makeMIDI()
    let first = midi.events()
    let second = midi.events()
    send([noteOn], to: MIDI2Parser(midi: midi))
    var firstIterator = first.makeAsyncIterator()
    var secondIterator = second.makeAsyncIterator()
    #expect(await firstIterator.next()?.message == .noteOn1(1, 60, 64))
    #expect(await secondIterator.next()?.message == .noteOn1(1, 60, 64))
  }

  @Test func `Stream buffering policy is honored`() async {
    let midi = makeMIDI()
    let stream = midi.events(bufferingPolicy: .bufferingNewest(1))
    send([noteOn, UInt32(0x20_92_3D_40)], to: MIDI2Parser(midi: midi))
    var iterator = stream.makeAsyncIterator()
    #expect(await iterator.next()?.message == .noteOn1(2, 61, 64))
  }

  @Test func `Streams end when MIDI goes away`() async {
    var midi: MIDI? = makeMIDI()
    let stream = midi?.events()
    midi = nil
    var count = 0
    if let stream {
      for await _ in stream { count += 1 }
    }
    #expect(count == 0)
  }

  @Test func `Terminated streams stop receiving events`() async {
    let midi = makeMIDI()
    do {
      let stream = midi.events()
      var iterator = stream.makeAsyncIterator()
      send([noteOn], to: MIDI2Parser(midi: midi))
      #expect(await iterator.next() != nil)
    }
    // The stream is gone, so there are no consumers left and nothing is delivered.
    await waitUntilNoConsumers(midi)
    #expect(!midi.receiveContext.hasConsumers)
  }

  private func waitUntilNoConsumers(_ midi: MIDI) async {
    var attempts = 0
    while midi.receiveContext.hasConsumers && attempts < 100 {
      try? await Task.sleep(for: .milliseconds(10))
      attempts += 1
    }
  }
}
