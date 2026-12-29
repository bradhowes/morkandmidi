// Copyright © 2026 Brad Howes. All rights reserved.

/**
 Collects the payload of a system exclusive (SysEx) message that may arrive over multiple packets.

 Use `allocated(maxSize:)` to create a buffer whose storage is reserved up front so that collecting a payload does not
 allocate on CoreMIDI's high-priority receive thread. The storage is reused for each new payload.
 */
struct SysExBuffer: Sendable {

  /// Maximum number of SysEx payload bytes that will be collected. Payloads that are larger are dropped.
  let maxSize: Int

  /// True while collecting a SysEx payload that has not yet been terminated
  private(set) var active = false
  /// True if the payload is not valid and must be dropped, such as when it is larger than `maxSize` bytes
  private(set) var invalid = false
  /// The payload bytes collected so far
  private(set) var bytes: [UInt8] = []

  /**
   Create an empty buffer with no reserved storage. Use `allocated(maxSize:)` for a buffer that will collect payloads.

   - parameter maxSize: the maximum number of payload bytes to collect
   */
  init(maxSize: Int = 0) {
    self.maxSize = max(0, maxSize)
  }

  /**
   Create a buffer with storage reserved for a payload of the maximum size.

   - parameter maxSize: the maximum number of payload bytes to collect
   - returns: a new buffer with storage for `maxSize` bytes
   */
  static func allocate(maxSize: Int) -> SysExBuffer {
    var buffer = SysExBuffer(maxSize: maxSize)
    buffer.bytes.reserveCapacity(buffer.maxSize)
    return buffer
  }

  /// A copy of the payload bytes collected so far, sized to fit. Delivering a copy (rather than `bytes`) keeps the
  /// buffer's large reserved storage uniquely referenced even when a consumer keeps the payload, so the storage is
  /// never reallocated.
  var payloadCopy: [UInt8] { bytes.withUnsafeBufferPointer { Array($0) } }

  /// Begin collecting a new SysEx payload, reusing the buffer's storage
  mutating func start() {
    active = true
    invalid = false
    bytes.removeAll(keepingCapacity: true)
  }

  /// Add a payload byte. Bytes beyond `maxSize` are dropped and the payload is flagged as invalid.
  mutating func append(_ byte: UInt8) {
    if bytes.count < maxSize {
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
