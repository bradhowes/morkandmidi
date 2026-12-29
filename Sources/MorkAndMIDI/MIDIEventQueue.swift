// Copyright © 2023-2026 Brad Howes. All rights reserved.

import CoreMIDI
import os
import Synchronization

/**
 A fixed-capacity, lock-free, single-producer / single-consumer queue of MIDI events, for handing events from CoreMIDI's
 receive thread to a real-time consumer such as an audio render callback.

 - The producer is the `MIDI` instance that owns the queue, pushing on CoreMIDI's receive thread. Pushes are
   serialized by an uncontended lock in case CoreMIDI delivers packets from different sources on different threads.
 - The consumer is a single thread, usually the audio render thread, calling `pop()` or `drain(through:_:)`. The
   consumer side takes no locks. Consuming from more than one thread at a time is not supported.

 Neither side allocates, and the consumer never blocks. Storage for `capacity` events is allocated up front, and when the queue is full new
 events are dropped and counted in `droppedCount`. System exclusive messages are never queued: their payload arrays
 would be released -- and possibly deallocated -- on the consumer's thread. Receive them through the other delivery
 paths instead.
 */
public final class MIDIEventQueue: @unchecked Sendable {
  // @unchecked Sendable: `storage` is only touched by the producer in slots outside of [head, tail) and by the consumer
  // in slots inside of it. Ownership of a slot is handed over by the release/acquire ordering of `tail` and `head`.

  /// The maximum number of events the queue holds
  public let capacity: Int

  private let mask: Int
  private let storage: UnsafeMutablePointer<MIDIEvent>
  /// Total number of events consumed. Written only by the consumer.
  private let head = Atomic<Int>(0)
  /// Total number of events produced. Written only by the producer.
  private let tail = Atomic<Int>(0)
  private let dropped = Atomic<Int>(0)
  /// Serializes producers so that there is only ever one at a time
  private let producerLock = OSAllocatedUnfairLock()

  /**
   Create a new queue.

   - parameter capacity: the minimum number of events the queue can hold; rounded up to a power of two
   */
  init(capacity: Int) {
    let capacity = max(1, capacity)
    self.capacity = capacity == 1 ? 1 : 1 << (Int.bitWidth - (capacity - 1).leadingZeroBitCount)
    self.mask = self.capacity - 1
    self.storage = .allocate(capacity: self.capacity)
  }

  deinit {
    let head = head.load(ordering: .acquiring)
    let tail = tail.load(ordering: .acquiring)
    var index = head
    while index != tail {
      (storage + (index & mask)).deinitialize(count: 1)
      index &+= 1
    }
    storage.deallocate()
  }

  /// The number of events waiting to be consumed. Only a snapshot when called from the producer.
  public var count: Int { tail.load(ordering: .acquiring) &- head.load(ordering: .acquiring) }

  /// The number of events dropped because the queue was full
  public var droppedCount: Int { dropped.load(ordering: .relaxed) }

  /**
   Add an event to the queue. Never call from the consumer.

   - parameter event: the event to add
   - returns: false if the event was not added because the queue is full or the event is a system exclusive message
   */
  @discardableResult
  func push(_ event: MIDIEvent) -> Bool {
    guard !event.message.isSystemExclusive else { return false }
    return producerLock.withLock { pushLocked(event) }
  }

  private func pushLocked(_ event: MIDIEvent) -> Bool {
    let tail = tail.load(ordering: .relaxed)
    let head = head.load(ordering: .acquiring)
    guard tail &- head < capacity else {
      dropped.wrappingAdd(1, ordering: .relaxed)
      return false
    }
    (storage + (tail & mask)).initialize(to: event)
    self.tail.store(tail &+ 1, ordering: .releasing)
    return true
  }

  /**
   Remove the oldest event from the queue. Only call from the consumer.

   - returns: the oldest event, or nil if the queue is empty
   */
  public func pop() -> MIDIEvent? { pop(where: { _ in true }) }

  /**
   Remove and process, oldest first, the events whose timestamps are at or before the given time. Processing stops at
   the first event with a later timestamp, which stays in the queue. Only call from the consumer.

   - parameter timestamp: the latest host time to process, such as the end of the current render cycle
   - parameter body: the closure to call with each event
   */
  public func drain(through timestamp: MIDITimeStamp, _ body: (MIDIEvent) -> Void) {
    while let event = pop(where: { $0.timestamp <= timestamp }) {
      body(event)
    }
  }

  private func pop(where predicate: (MIDIEvent) -> Bool) -> MIDIEvent? {
    let head = head.load(ordering: .relaxed)
    let tail = tail.load(ordering: .acquiring)
    guard head != tail else { return nil }
    let slot = storage + (head & mask)
    guard predicate(slot.pointee) else { return nil }
    let event = slot.move()
    self.head.store(head &+ 1, ordering: .releasing)
    return event
  }
}

public extension MIDIMessage {

  /// True if the message is a SysEx or SysEx8 message
  var isSystemExclusive: Bool {
    switch self {
    case .systemExclusive, .systemExclusive8: return true
    default: return false
    }
  }
}
