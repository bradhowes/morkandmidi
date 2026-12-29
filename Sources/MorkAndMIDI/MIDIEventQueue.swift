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

 The consumer never blocks or allocates. Storage is allocated up front, and when the queue is full new events are
 dropped and counted in `droppedCount`.

 System exclusive messages are queued too. Their payloads are arrays, and releasing the last reference to one frees
 memory, which is not real-time safe. So the consumer never releases the queue's reference: `pop()` and
 `drain(through:_:)` hand out a copy of each event (which only retains the payload) and leave the event in its slot.
 The producer releases consumed events later, on its own thread, when it next pushes. The event most recently handed
 out stays in the queue until the consumer asks for another one, so the consumer's copy is never the last reference as
 long as the consumer lets go of each event before taking the next one -- as a `while let event = queue.pop()` loop or
 the `drain(through:_:)` closure does. Keeping a SysEx event longer may free its payload on the consumer's thread.
 */
public final class MIDIEventQueue: @unchecked Sendable {
  // @unchecked Sendable: `storage` is only touched by the producer in slots outside of [reclaimed, tail) and by the
  // consumer in slots inside of [head, tail). Slots in [reclaimed, head) hold events that were consumed but not yet
  // released; only the producer releases them, once `head` shows that the consumer has moved past them. Ownership of a
  // slot is handed over by the release/acquire ordering of `tail` and `head`.

  /// The maximum number of events waiting to be consumed that the queue holds
  public let capacity: Int

  /// Twice `capacity`, so that consumed events awaiting release never take room from new ones
  private let slotCount: Int
  private let mask: Int
  private let storage: UnsafeMutablePointer<MIDIEvent>
  /// Total number of events consumed. Written only by the consumer.
  private let head = Atomic<Int>(0)
  /// Total number of events produced. Written only by the producer.
  private let tail = Atomic<Int>(0)
  /// Total number of events released after being consumed. Written only by the producer.
  private let reclaimed = Atomic<Int>(0)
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
    self.slotCount = self.capacity * 2
    self.mask = self.slotCount - 1
    self.storage = .allocate(capacity: self.slotCount)
  }

  deinit {
    let reclaimed = reclaimed.load(ordering: .acquiring)
    let tail = tail.load(ordering: .acquiring)
    var index = reclaimed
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

  /// The number of consumed events that have not been released yet (visible for testing)
  var unreleasedCount: Int { head.load(ordering: .acquiring) &- reclaimed.load(ordering: .acquiring) }

  /**
   Add an event to the queue. Never call from the consumer.

   - parameter event: the event to add
   - returns: false if the event was not added because the queue is full
   */
  @discardableResult
  func push(_ event: MIDIEvent) -> Bool {
    producerLock.withLock { pushLocked(event) }
  }

  private func pushLocked(_ event: MIDIEvent) -> Bool {
    let tail = tail.load(ordering: .relaxed)
    let head = head.load(ordering: .acquiring)
    releaseConsumed(head: head)
    guard tail &- head < capacity else {
      dropped.wrappingAdd(1, ordering: .relaxed)
      return false
    }
    (storage + (tail & mask)).initialize(to: event)
    self.tail.store(tail &+ 1, ordering: .releasing)
    return true
  }

  /**
   Release the consumed events, except for the one most recently handed out, which the consumer may still hold. Called
   by the producer, so that SysEx payloads are freed on its thread rather than the consumer's.

   - parameter head: the current value of `head`
   */
  private func releaseConsumed(head: Int) {
    var index = reclaimed.load(ordering: .relaxed)
    let limit = head &- 1
    guard index < limit else { return }
    while index != limit {
      (storage + (index & mask)).deinitialize(count: 1)
      index &+= 1
    }
    reclaimed.store(index, ordering: .releasing)
  }

  /**
   Remove the oldest event from the queue. Only call from the consumer, and let go of the event before calling again
   (see the discussion of SysEx payloads above).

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
    // Copy rather than move, so that the slot keeps its reference to any SysEx payload until the producer releases it.
    let event = slot.pointee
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
