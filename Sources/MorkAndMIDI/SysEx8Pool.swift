// Copyright © 2026 Brad Howes. All rights reserved.

/**
 A fixed pool of SysEx buffers for collecting SysEx8 (UMP MT 5) payloads.

 SysEx8 messages carry a stream ID, so a source may interleave up to 256 SysEx8 payloads per group. Allocating a buffer
 for every possible (group, stream ID) pair is not practical, so instead a small number of buffers is allocated up
 front and each one is assigned to a (group, stream ID) pair for the duration of a payload. If all buffers are in use,
 a new payload cannot be collected and is dropped.
 */
struct SysEx8Pool: Sendable {

  /// Identifies a SysEx8 payload
  struct Key: Equatable, Sendable {
    let group: UInt8
    let stream: UInt8
  }

  /// The payload that each buffer is assigned to, or nil if the buffer is free
  private(set) var keys: [Key?] = []
  /// The buffers of the pool
  var buffers: [SysExBuffer] = []
  /// The number of buffers available.
  var size: Int { buffers.count }

  /// Create an empty pool with no buffers
  init() {}

  /**
   Create a pool whose buffers have storage reserved for payloads of the maximum size.

   - parameter poolSize: the maximum number of payload buffers to have available
   - parameter maxSize: the maximum number of payload bytes each buffer will collect
   - returns: a new pool with `size` buffers, each with storage for `maxSize` bytes
   */
  static func allocate(poolSize: Int, maxBufferSize: Int) -> SysEx8Pool {
    var pool = SysEx8Pool()
    pool.keys = .init(repeating: nil, count: poolSize)
    pool.buffers = (0..<poolSize).map { _ in .allocate(maxSize: maxBufferSize) }
    return pool
  }

  /**
   Locate the buffer assigned to a payload

   - parameter key: the payload to look for
   - returns: the index of the buffer assigned to the payload, or nil if there is none
   */
  func slot(for key: Key) -> Int? { keys.firstIndex(of: key) }

  /**
   Obtain the buffer assigned to a payload, assigning a free buffer if necessary

   - parameter key: the payload to look for
   - returns: the index of the buffer assigned to the payload, or nil if all buffers are in use by other payloads
   */
  mutating func claim(_ key: Key) -> Int? {
    if let slot = slot(for: key) { return slot }
    guard let slot = keys.firstIndex(of: nil) else { return nil }
    keys[slot] = key
    return slot
  }

  /**
   Free a buffer so that it can be used for another payload

   - parameter slot: the index of the buffer to free
   */
  mutating func release(_ slot: Int) {
    keys[slot] = nil
    buffers[slot].finish()
  }
}
