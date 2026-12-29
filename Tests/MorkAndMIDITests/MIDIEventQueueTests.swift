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

  @Test func holdsSystemExclusive() {
    let queue = MIDIEventQueue(capacity: 4)
    #expect(queue.push(event(1, .systemExclusive(data: [1, 2, 3]))))
    #expect(queue.push(event(2, .systemExclusive8(streamID: 0, data: [1]))))
    #expect(queue.pop()?.message == .systemExclusive(data: [1, 2, 3]))
    #expect(queue.pop()?.message == .systemExclusive8(streamID: 0, data: [1]))
    #expect(queue.pop() == nil)
  }

  @Test func consumedEventsAreReleasedByTheProducer() {
    let queue = MIDIEventQueue(capacity: 4)
    queue.push(event(1, .systemExclusive(data: [1])))
    queue.push(event(2, .systemExclusive(data: [2])))
    #expect(queue.unreleasedCount == 0)

    // The consumer does not release what it pops
    _ = queue.pop()
    _ = queue.pop()
    #expect(queue.unreleasedCount == 2)

    // The producer releases consumed events when it pushes, except the one most recently popped
    queue.push(event(3))
    #expect(queue.unreleasedCount == 1)
    _ = queue.pop()
    queue.push(event(4))
    #expect(queue.unreleasedCount == 1)
  }

  @Test func unreleasedEventsDoNotReduceCapacity() {
    let queue = MIDIEventQueue(capacity: 2)
    #expect(queue.push(event(1)))
    #expect(queue.push(event(2)))
    _ = queue.pop()
    _ = queue.pop()
    // Two events are waiting to be released, yet there is still room for `capacity` new ones
    #expect(queue.push(event(3)))
    #expect(queue.push(event(4)))
    #expect(!queue.push(event(5)))
    #expect(queue.pop()?.timestamp == 3)
    #expect(queue.pop()?.timestamp == 4)
  }

  @Test func capacityOfOne() {
    let queue = MIDIEventQueue(capacity: 1)
    for timestamp in 1...5 {
      #expect(queue.push(event(MIDITimeStamp(timestamp))))
      #expect(!queue.push(event(0)))
      #expect(queue.pop()?.timestamp == MIDITimeStamp(timestamp))
    }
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
    // Every third event is a SysEx message, so payloads are retained and released across the two threads.
    @Sendable func message(_ index: Int) -> MIDIMessage {
      index % 3 == 0 ? .systemExclusive(data: [UInt8(index & 0x7F), UInt8((index >> 7) & 0x7F)]) : .timingClock
    }
    let producer = Thread {
      var next = 0
      while next < total {
        if queue.push(event(MIDITimeStamp(next), message(next))) { next += 1 }
      }
    }
    producer.start()

    var expected = 0
    var mismatched = 0
    while expected < total {
      if let event = queue.pop() {
        if event.timestamp != MIDITimeStamp(expected) || event.message != message(expected) { mismatched += 1 }
        expected += 1
      }
    }
    #expect(mismatched == 0)
    #expect(queue.count == 0)
  }
}
