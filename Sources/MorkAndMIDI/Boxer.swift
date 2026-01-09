// Copyright © 2026 Brad Howes. All rights reserved.

struct Boxer<ValueType> {

  static func box(_ value: ValueType) -> UnsafeMutablePointer<ValueType> {
    let box = UnsafeMutablePointer<ValueType>.allocate(capacity: 1)
    box.initialize(to: value)
    return box
  }

  static func unbox( _ box: UnsafeRawPointer) -> ValueType {
    box.bindMemory(to: ValueType.self, capacity: 1).pointee
  }
}
