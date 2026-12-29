// Copyright © 2023-2026 Brad Howes. All rights reserved.

/**
 Common behavior of the narrow unsigned integer types used in MIDI messages (`UInt4`, `UInt7`, `UInt14`). Each type
 stores its value in a wider standard integer (`Storage`) and guarantees that the value fits in `bitWidth` bits.
 */
public protocol NarrowUnsignedInteger: Sendable, Hashable, Comparable, CustomStringConvertible,
                                       ExpressibleByIntegerLiteral where IntegerLiteralType == Int {
  associatedtype Storage: FixedWidthInteger & UnsignedInteger & Sendable

  /// The number of significant bits of the type
  static var bitWidth: Int { get }

  /// The value held by the type, always in the range `0...max`
  var value: Storage { get }

  /**
   Create a new value, discarding any bits above `bitWidth`.

   - parameter value: the value to hold
   */
  init(truncatingIfNeeded value: Storage)
}

public extension NarrowUnsignedInteger {

  /// The largest value the type can hold
  static var max: Storage { Storage((1 << bitWidth) - 1) }

  /// The smallest value the type can hold
  static var min: Storage { 0 }

  /**
   Create a new value if the given integer fits in `bitWidth` bits.

   - parameter source: the integer to convert
   */
  init?(exactly source: some BinaryInteger) {
    guard source >= 0, source <= Self.max else { return nil }
    self.init(truncatingIfNeeded: Storage(source))
  }

  /**
   Create a new value, discarding any bits above `bitWidth`.

   - parameter source: the integer to convert
   */
  init(truncatingIfNeeded source: some BinaryInteger) {
    self.init(truncatingIfNeeded: Storage(truncatingIfNeeded: source))
  }

  /**
   Create a new value from an integer that must fit in `bitWidth` bits. Traps if it does not.

   - parameter source: the integer to convert
   */
  init(_ source: some BinaryInteger) {
    guard let value = Self(exactly: source) else {
      preconditionFailure("\(source) does not fit in \(Self.bitWidth) bits")
    }
    self = value
  }

  init(integerLiteral value: Int) { self.init(value) }

  static func < (lhs: Self, rhs: Self) -> Bool { lhs.value < rhs.value }

  var description: String { value.description }
}

/// A 4-bit unsigned integer (0-15), used for MIDI channels and UMP groups.
public struct UInt4: NarrowUnsignedInteger {
  public static let bitWidth = 4
  public let value: UInt8
  public init(truncatingIfNeeded value: UInt8) { self.value = value & 0x0F }
}

/// A 7-bit unsigned integer (0-127), used for MIDI 1.0 data bytes such as note numbers and controller values.
public struct UInt7: NarrowUnsignedInteger {
  public static let bitWidth = 7
  public let value: UInt8
  public init(truncatingIfNeeded value: UInt8) { self.value = value & 0x7F }
}

/// A 14-bit unsigned integer (0-16383), used for values made from two 7-bit MIDI 1.0 data bytes (`(msb << 7) | lsb`).
public struct UInt14: NarrowUnsignedInteger {
  public static let bitWidth = 14
  public let value: UInt16
  public init(truncatingIfNeeded value: UInt16) { self.value = value & 0x3FFF }

  /**
   Create a new value from its two 7-bit halves.

   - parameter msb: the most-significant 7 bits
   - parameter lsb: the least-significant 7 bits
   */
  public init(msb: UInt7, lsb: UInt7) {
    self.init(truncatingIfNeeded: UInt16(msb.value) << 7 | UInt16(lsb.value))
  }

  /// The most-significant 7 bits
  public var msb: UInt7 { .init(truncatingIfNeeded: UInt8(truncatingIfNeeded: value >> 7)) }

  /// The least-significant 7 bits
  public var lsb: UInt7 { .init(truncatingIfNeeded: UInt8(truncatingIfNeeded: value)) }
}
