[![CI][status]][ci]
[![COV][cov]][ci]
[![][spiv]][spi]
[![][spip]][spi]
[![License: MIT][mit]][license]

# MorkAndMIDI

A really thin Swift layer on top of [Core MIDI](https://developer.apple.com/documentation/coremidi) that opens a virtual MIDI
destination and port and connects to any MIDI endpoints that appear on the network, no questions asked.

Supports both MIDI v1 and MIDI v2 messaging with independent parsers.

# Features

This package basically sets up MIDI and connects to all available inputs it finds. Connection state can be observed through
`MIDI.status` and `MIDI.connectionEvents()`, and actual MIDI commands arrive as `MIDIEvent` values (see below). Everything
else should be handled automatically by the package.

# Limitations

Currently, the library only creates one input port for receiving MIDI traffic, and this is done automatically at
`midi.start()`. If you want more than one -- or you want finer control over port creation -- consider using another library
such as [MIDIKit](https://github.com/orchetect/MIDIKit)

# To Use

Create a new [MIDI][midi] instance from a [Configuration][cfg] instance holding a name to use for the endpoints that it will
create, and a unique ID that will be assigned to the endpoints:

```swift
let midi = MIDI(configuration: .init(clientName: "Na-Nu Na-Nu", uniqueId: 12_345, midiProto: .v2_0))
midi.onEvent = { event in /* called on CoreMIDI's receive thread */ }
try midi.start()
```

`start()` throws a `MIDIError` if the instance is already running or if CoreMIDI cannot create the client or the input port.

The configuration also sets the quarantine period for new connections, the SysEx limits, and the capacity of the optional
real-time event queue.

Ideally, this `uniqueId` value will actually be unique to your MIDI network. However, there is no way to
guarantee that so instead one should check `MIDI.ourUniqueId` after `start()` returns.
When there are no conflicts, this value will be the same as the one given in the `MIDI` constructor. If there was a
conflict, it will be a value provided by the system.

# CoreMIDI Protocol Version

The package supports the following CoreMIDI MIDIProtocolID values along with a legacy mode. These are encoded in 
the MIDIProto enum of MorkAndMIDI.

* `MIDIProto.legacy` -- use the older MIDIPacket format (MIDI v1 message format)
* `MIDIProto.v1_0` -- use the newer MIDIEventPacket format with MIDI v1 messages (CoreMIDI MIDIProtocolID._1_0)
* `MIDIProto.v2_0` -- use the newer MIDIEventPacket format with MIDI v2 messages (CoreMIDI MIDIProtocolID._2_0)

The _legacy_ mode is probably the safest for now as it has had the most testing in my SoundFonts app.

# Processing MIDI Messages

Every incoming message is delivered as a `MIDIEvent`, which holds the `source` endpoint, the CoreMIDI `timestamp`, the
UMP `group` (always 0 for MIDI 1.0 byte streams), and the `message` itself. `MIDIMessage` is an enum with one case per
kind of message, whether it arrived as a MIDI 1.0 or a MIDI 2.0 message:

```swift
switch event.message {
case let .noteOn(_, note, velocity, _): synth.start(note: note.value, velocity: velocity.midi1NoteOn.value)
case let .noteOff(_, note, _, _): synth.stop(note: note.value)
case let .controlChange(channel, controller, value): ...
default: break
}
```

Values whose resolution differs between the two protocols (`Velocity`, `ControlValue`, `PitchBend`) hold the MIDI 2.0
value and offer `.midi1` views, converted per the MIDI 2.0 specification. A MIDI 1.0 note-on with a velocity of 0 is
delivered as a `noteOff`. Since a MIDI 2.0 note-on may have a velocity that becomes 0 in MIDI 1.0, use
`velocity.midi1NoteOn` (never less than 1) when passing a note-on velocity to a MIDI 1.0 consumer.

There are three ways to receive events, which may be used together:

* `MIDI.onEvent` -- a closure called directly on CoreMIDI's high-priority receive thread for the lowest latency.
* `MIDI.eventQueue` -- a lock-free queue for a single real-time consumer such as an audio render callback, which can
  call `drain(through:)` with the render timestamp. It only exists when `Configuration.eventQueueCapacity` is positive.
  It holds SysEx messages too: their payloads are released later on CoreMIDI's thread rather than the consumer's, as
  long as the consumer lets go of each event before taking the next one.
* `MIDI.events(bufferingPolicy:)` -- an `AsyncStream` for consumers that are not real-time, such as UI or logging. Each
  call returns a new stream.

```swift
for await event in midi.events() {
  print(event.message)
}
```

Use `MIDI.channelFilter` and `MIDI.groupFilter` to limit the messages delivered to one channel or UMP group (`nil`,
the default, accepts everything). Messages from MIDI 1.0 byte streams have no group, so the group filter does not apply
to them.

## System Exclusive (SysEx)

SysEx payloads are collected -- even when they span multiple packets -- and delivered once they are complete:

* `MIDIMessage.systemExclusive` holds a 7-bit SysEx payload, from MIDI 1.0 byte streams (`MIDIProto.legacy`) or from
  UMP SysEx7 (Data 64-bit) messages (`MIDIProto.v1_0` and `MIDIProto.v2_0`). The payload excludes the 0xF0 and 0xF7
  markers.
* `MIDIMessage.systemExclusive8` holds an 8-bit SysEx8 (UMP Data 128-bit) payload along with its stream ID.

Payloads are limited to `Configuration.maxSysExSize` bytes (16K by default); larger payloads are dropped, as are
payloads that are not terminated properly. Each connection reserves
storage for payloads of this size up front -- one buffer for `MIDIProto.legacy` and 24 buffers otherwise -- so keep
the limit modest. Up to 8 SysEx8 payloads may be in progress at the same time per connection. Currently, UMP Mixed Data Set messages are not
supported and are ignored.

# Connectivity

The `MIDI` class listens for changes to the MIDI nework and creates / destroys connections to external devices when necessary.
To control which devices are connected to, set `MIDI.connectionFilter`:

```swift
midi.connectionFilter = { uniqueId in allowedDevices.contains(uniqueId) }
```

`MIDI.disconnect(from:)` drops a connection, and `MIDI.connect(to:unchecked:)` makes one, bypassing the filter when
`unchecked` is true. `connect(to:unchecked:)` throws a `MIDIError` saying why a connection could not be made: the
instance is not running, the source is unknown or ambiguous, it is already connected, it was rejected by the filter, or
CoreMIDI failed.

For SwiftUI, `MIDI.status` is an `@Observable` object with the current state: `isRunning`, the known `sources` (each
with its name, whether it is connected, and the last channel and group seen from it), plus `activeConnections`,
`channels`, and `groups`:

```swift
struct ConnectionsView: View {
  let midi: MIDI
  var body: some View {
    List(midi.status.sources, id: \.uniqueId) { source in
      Text("\(source.displayName) \(source.connected ? "connected" : "")")
    }
  }
}
```

To react to each change as it happens, iterate `MIDI.connectionEvents()`. Each call returns a new stream of
`.connected`, `.disconnected`, and `.activity` (the channel or group used by a device changed) events. Channels and
groups are `UInt4` values; the group is `nil` for messages from MIDI 1.0 byte streams, which have no group:

```swift
for await event in midi.connectionEvents() {
  switch event {
  case .connected(let uniqueId): print("connected to \(uniqueId)")
  case .disconnected(let uniqueId): print("lost \(uniqueId)")
  case let .activity(uniqueId, group, channel): print("\(uniqueId) now on group \(group?.description ?? "-") channel \(channel)")
  }
}
```

# Concurrency

The package builds in Swift 6 language mode with complete strict concurrency checking, and requires iOS 18 / macOS 15.

* `MIDI` is `Sendable` and may be used from any thread. Only `start()` must be called on the main actor, because it
  creates the CoreMIDI client: CoreMIDI delivers its notifications -- sources appearing and disappearing -- on the run
  loop of the thread that created the first client in the process. Created on a thread whose run loop never runs, such
  as one used by Swift concurrency, the client would never hear about new sources, and the `MIDI` instance would only
  ever connect to the sources that existed when `start()` was called.
* `MIDI.onEvent` is called directly on CoreMIDI's high-priority receive thread, so MIDI messages arrive with as
  little latency as possible. The closure is therefore `@Sendable`: protect any mutable state (for example with
  `OSAllocatedUnfairLock`), keep the work short, and never block.
* `MIDI.eventQueue` takes no locks and never allocates on the consumer side, so it is safe to drain from an audio
  render callback. Only one thread at a time may consume from it.
* `MIDI.connectionEvents()` streams may be consumed from any task; events arrive in the order they occurred.
* `MIDI.status` is updated on the main actor; `MIDI.channels`, `MIDI.groups`, and `MIDI.activeConnections` are
  thread-safe snapshots that can be read from anywhere.
* `MIDI.connectionFilter` is called on an internal queue and must be `@Sendable`.

# Migrating from 6.x

Version 7 replaces the `Receiver` and `Monitor` protocols with values and streams, so code using 6.x needs changes. The
minimum OS versions are now iOS 18 / macOS 15.

## Creating and starting

| 6.x | 7.x |
| --- | --- |
| `MIDI(clientName:uniqueId:midiProto:...)` | `MIDI(configuration: .init(clientName:uniqueId:midiProto:...))` |
| `midi.start()` returns `Bool` | `try midi.start()` throws a `MIDIError` |
| `midi.connect(to:)` returns `Bool` | `try midi.connect(to:)` throws a `MIDIError` saying why |
| `midi.client`, `midi.inputPort` | No longer public; use `isRunning`, `model`, and `manufacturer` |
| `midi.updateEndpointInfo(...)` | No longer public; it is only used by the parsers |

`start()` throws `MIDIError.alreadyRunning` when called on a running instance, where 6.x returned `false`.

## Receiving messages

Set `midi.onEvent` instead of `midi.receiver`, and switch over `event.message` instead of implementing `Receiver` or
`ReceiverWithDefaults` methods. The closure is held strongly, unlike the 6.x receiver, which was held weakly and stopped
receiving if nothing else retained it.

```swift
// 6.x
final class Synth: ReceiverWithDefaults {
  func noteOn(source: MIDIUniqueID, note: UInt8, velocity: UInt8, group: UInt8, channel: UInt8) { ... }
  func noteOn2(source: MIDIUniqueID, note: UInt8, velocity: UInt16, group: UInt8, channel: UInt8,
               attributeType: UInt8, attributeData: UInt16) { ... }
}
midi.receiver = synth

// 7.x
midi.onEvent = { event in
  if case let .noteOn(channel, note, velocity, _) = event.message {
    synth.noteOn(note: note.value, velocity: velocity.midi1NoteOn.value, channel: channel.value)
  }
}
```

* MIDI 1.0 and MIDI 2.0 versions of a message are now one case: `noteOn` and `noteOn2` both arrive as `.noteOn`, with
  values such as `Velocity` offering `.midi1` and `.midi2` views. In 6.x, the MIDI 1.0 methods stopped firing on a
  `MIDIProto.v2_0` port, because CoreMIDI converts MIDI 1.0 sources to MIDI 2.0 messages there. In 7.x the same case
  arrives either way.
* Method names map to cases: `pitchBendChange` becomes `.pitchBend`, `startCurrentSequence` becomes `.start`,
  `continueCurrentSequence` becomes `.continue`, `stopCurrentSequence` becomes `.stop`, and `perNotePitchBendChange`
  becomes `.perNotePitchBend`.
* A MIDI 1.0 note-on with a velocity of 0 now arrives as `.noteOff`.
* The source, group, and timestamp are on `MIDIEvent` rather than passed to each method. The timestamp was not
  available in 6.x.
* Channels, groups, and data bytes are `UInt4`, `UInt7`, and `UInt14` values rather than `UInt8`; use `.value` for
  the underlying integer.
* For a real-time consumer such as an audio render callback, set `Configuration.eventQueueCapacity` and drain
  `midi.eventQueue`. For UI or logging, iterate `midi.events()`.

## Filtering

| 6.x | 7.x |
| --- | --- |
| `midi.channelFilter = -1` (all channels) | `midi.channelFilter = nil` |
| `midi.groupFilter = -1` (all groups) | `midi.groupFilter = nil` |
| `midi.channels`, `midi.groups` hold `Int` values, with group -1 for MIDI 1.0 | They hold `UInt4` values, with no group entry for MIDI 1.0 |

## Monitoring connections

Remove `midi.monitor` and the `Monitor` or `MonitorWithDefaults` conformance. Use `midi.status` for the current state and
`midi.connectionEvents()` for changes:

| 6.x `Monitor` method | 7.x |
| --- | --- |
| `didStart()`, `didStop()` | `status.isRunning` |
| `didConnect(to:)` | `ConnectionEvent.connected` |
| `didUpdateConnections(connected:disappeared:)` | `ConnectionEvent.connected` and `.disconnected`, or `status.activeConnections` |
| `didSee(uniqueId:group:channel:)` | `ConnectionEvent.activity`, or `status.sources` |
| `willUpdateConnections()` | No replacement |
| `didInitialize()`, `willUninitialize()` | No replacement; `start()` is synchronous and throws on failure |
| `didCreate(inputPort:)`, `willDelete(inputPort:)` | No replacement; the input port is no longer public |


[ci]: https://github.com/bradhowes/morkandmidi/actions/workflows/CI.yml
[status]: https://github.com/bradhowes/morkandmidi/workflows/CI/badge.svg
[cov]: https://img.shields.io/endpoint?url=https%3A%2F%2Fgist.githubusercontent.com%2Fbradhowes%2F1190477db6ce37d6f5d8e8be5ac6b752%2Fraw%2FMorkAndMIDI-coverage.json
[spi]: https://swiftpackageindex.com/bradhowes/morkandmidi
[spiv]: https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fbradhowes%2Fmorkandmidi%2Fbadge%3Ftype%3Dswift-versions
[spip]: https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fbradhowes%2Fmorkandmidi%2Fbadge%3Ftype%3Dplatforms
[mit]: https://img.shields.io/badge/License-MIT-A31F34.svg
[license]: https://opensource.org/licenses/MIT
[cfg]: Sources/MorkAndMIDI/Configuration.swift
[midi]: Sources/MorkAndMIDI/MIDI.swift
