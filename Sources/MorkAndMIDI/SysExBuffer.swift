// Copyright © 2026 Brad Howes. All rights reserved.

/**
 Collects the payload of a system exclusive (SysEx) message that may arrive over multiple packets.

 Use `allocated()` to create a buffer whose storage is reserved up front so that collecting a payload does not allocate
 on CoreMIDI's high-priority receive thread. The storage is reused for each new payload.
 */
struct SysExBuffer: Sendable {
  /// Maximum number of SysEx payload bytes that will be collected. Payloads that are larger are dropped.
  static let maxSize = 4096 * 4 // 16K

  /// True while collecting a SysEx payload that has not yet been terminated
  private(set) var active = false
  /// True if the payload is not valid and must be dropped, such as when it is larger than `maxSize` bytes
  private(set) var invalid = false
  /// The payload bytes collected so far
  private(set) var bytes: [UInt8] = []

  /// Create an empty buffer with no reserved storage
  init() {}

  /// - returns: a new buffer with storage for `maxSize` bytes
  static func allocated() -> SysExBuffer {
    var buffer = SysExBuffer()
    buffer.bytes.reserveCapacity(maxSize)
    return buffer
  }

  /// Begin collecting a new SysEx payload, reusing the buffer's storage
  mutating func start() {
    active = true
    invalid = false
    bytes.removeAll(keepingCapacity: true)
  }

  /// Add a payload byte. Bytes beyond `maxSize` are dropped and the payload is flagged as invalid.
  mutating func append(_ byte: UInt8) {
    if bytes.count < Self.maxSize {
      bytes.append(byte)
    } else {
      invalid = true
    }
  }

  /// Flag the payload as invalid so that it is dropped when terminated
  mutating func markInvalid() {
    invalid = true
  }

  /// Stop collecting, reusing the buffer's storage for the next SysEx payload
  mutating func finish() {
    active = false
    invalid = false
    bytes.removeAll(keepingCapacity: true)
  }
}
