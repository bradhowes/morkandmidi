// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI
import Foundation
import Testing
@testable import MorkAndMIDI

struct MIDIEventQueueTests {

  private func event(_ timestamp: MIDITimeStamp, _ message: MIDIMessage = .timingClock) -> MIDIEvent {
    .init(source: .init(uniqueID: 1), timestamp: timestamp, group: 0, message: message)
  }

  @Test func capacityIsRoundedUpToPowerOfTwo() {
    #expect(MIDIEventQueue(capacity: 0).capacity == 1)
    #expect(MIDIEventQueue(capacity: 1).capacity == 1)
    #expect(MIDIEventQueue(capacity: 4).capacity == 4)
    #expect(MIDIEventQueue(capacity: 5).capacity == 8)
  }

  @Test func fifoOrder() {
    let queue = MIDIEventQueue(capacity: 4)
    #expect(queue.pop() == nil)
    for timestamp in 1...3 { #expect(queue.push(event(MIDITimeStamp(timestamp)))) }
    #expect(queue.count == 3)
    #expect(queue.pop()?.timestamp == 1)
    #expect(queue.pop()?.timestamp == 2)
    #expect(queue.pop()?.timestamp == 3)
    #expect(queue.pop() == nil)
    #expect(queue.count == 0)
  }

  @Test func dropsWhenFull() {
    let queue = MIDIEventQueue(capacity: 2)
    #expect(queue.push(event(1)))
    #expect(queue.push(event(2)))
    #expect(!queue.push(event(3)))
    #expect(queue.droppedCount == 1)
    #expect(queue.pop()?.timestamp == 1)
    #expect(queue.push(event(4)))
    #expect(queue.pop()?.timestamp == 2)
    #expect(queue.pop()?.timestamp == 4)
  }

  @Test func rejectsSystemExclusive() {
    let queue = MIDIEventQueue(capacity: 4)
    #expect(!queue.push(event(1, .systemExclusive(data: [1, 2, 3]))))
    #expect(!queue.push(event(2, .systemExclusive8(streamID: 0, data: [1]))))
    #expect(queue.count == 0)
    #expect(queue.droppedCount == 0)
  }

  @Test func drainStopsAtLaterTimestamp() {
    let queue = MIDIEventQueue(capacity: 8)
    for timestamp in [10, 20, 30, 40] { queue.push(event(MIDITimeStamp(timestamp))) }
    var seen = [MIDITimeStamp]()
    queue.drain(through: 25) { seen.append($0.timestamp) }
    #expect(seen == [10, 20])
    #expect(queue.count == 2)
    queue.drain(through: .max) { seen.append($0.timestamp) }
    #expect(seen == [10, 20, 30, 40])
  }

  @Test func concurrentProducerAndConsumer() {
    let queue = MIDIEventQueue(capacity: 64)
    let total = 100_000
    let producer = Thread {
      var next = 0
      while next < total {
        if queue.push(event(MIDITimeStamp(next))) { next += 1 }
      }
    }
    producer.start()

    var expected: MIDITimeStamp = 0
    var outOfOrder = 0
    while expected < total {
      if let event = queue.pop() {
        if event.timestamp != expected { outOfOrder += 1 }
        expected += 1
      }
    }
    #expect(outOfOrder == 0)
    #expect(queue.count == 0)
  }
}
