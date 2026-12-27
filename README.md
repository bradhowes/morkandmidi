[![Swift](https://github.com/bradhowes/morkandmidi/workflows/CI/badge.svg)]()
[![COV](https://img.shields.io/endpoint?url=https://gist.githubusercontent.com/bradhowes/1190477db6ce37d6f5d8e8be5ac6b752/raw/MorkAndMIDI-coverage.json)](https://github.com/bradhowes/morkandmidi/blob/main/.github/workflows/CI.yml)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fbradhowes%2Fmorkandmidi%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/bradhowes/morkandmidi)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fbradhowes%2Fmorkandmidi%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/bradhowes/morkandmidi)
[![License: MIT](https://img.shields.io/badge/License-MIT-A31F34.svg)](https://opensource.org/licenses/MIT)


# MorkAndMIDI

A really thin Swift layer on top of [Core MIDI](https://developer.apple.com/documentation/coremidi)
that opens a virtual MIDI destination and port and connects to any MIDI endpoints that appear on the network,
no questions asked.

Currently just supports MIDI v1 messaging, but it does use Apple's v2 interface which provides for mapping v2 to v1. There is a v2 parser for processing MIDI v2 messages, but it is experimental.

# Features

This package basically sets up MIDI and connects to all available inputs it finds. Connection state can be monitored by
installing a `Monitor` instance, and actual MIDI commands can be observed by installing a `Receiver` instance.
Everything else should be handled automatically by the package.

# Limitations

Currently, the library only creates one input port for receiving MIDI traffic, and this is done automatically at `midi.start()`.
If you want more than one -- or you want finer control over port creation -- consider using another library such as 
[MIDIKit](https://github.com/orchetect/MIDIKit)

# To Use

Create a new MIDI instance passing in a name to use for the endpoints that it will create, and a unique ID that will be
assigned to the endpoints:

```swift
let midi = MIDI(clientName: "Na-Nu Na-Nu", uniqueId: 12_345,  midiProto: .v1_0)
midi.monitor = my_monitor
midi.receiver = my_receiver
midi.start()
```

Ideally, this `uniqueId` value will actually be unique to your MIDI network. However, there is no way to
guarantee that so instead one should check `MIDI.ourUniqueId` once a `Monitor` receives `didInitialize`.
When there are no conflicts, this value will be the same as the one given in the `MIDI` constructor. If there was a
conflict, it will be a value provided by the system.

# CoreMIDI Protocol Version

The package supports the following CoreMIDI MIDIProtocolID values along with a legacy mode. These are encoded in 
the MIDIProto enum of MorkAndMIDI.

* MIDIProto.legacy -- use the older MIDIPacket format (MIDI v1 message format)
* MIDIProto.v1_0 -- use the newer MIDIEventPacket format with MIDI v1 messages (CoreMIDI MIDIProtocolID._1_0)
* MIDIProto.v2_0 -- use the newer MIDIEventPacket format with MIDI v2 messages (CoreMIDI MIDIProtocolID._2_0)

The _legacy_ mode is probably the safest for now as it has had the most testing in my SoundFonts app.

# Processing MIDI Messages

The `Receiver` protocol defines functions that will be called for MIDI commands that arrive over USB or the network.
Since they are all optional, you only need to implement the commands you want.

Use `MIDI.channelFilter` and `MIDI.groupFilter` to limit the messages delivered to the receiver (-1, the default,
accepts everything).

## System Exclusive (SysEx)

SysEx payloads are collected -- even when they span multiple packets -- and delivered once they are complete:

* `Receiver.systemExclusive` receives 7-bit SysEx payloads, from MIDI 1.0 byte streams (`MIDIProto.legacy`) or from
  UMP SysEx7 (Data 64-bit) messages (`MIDIProto.v1_0` and `MIDIProto.v2_0`). The payload excludes the 0xF0 and 0xF7
  markers.
* `Receiver.systemExclusive8` receives 8-bit SysEx8 (UMP Data 128-bit) payloads along with their stream ID.

Payloads are limited to `MIDI.maxSysExSize` bytes (16K by default; set with the `maxSysExSize` parameter of
`MIDI.init`); larger payloads are dropped, as are payloads that are not terminated properly. Each connection reserves
storage for payloads of this size up front -- one buffer for `MIDIProto.legacy` and 24 buffers otherwise -- so keep
the limit modest. Up to 8 SysEx8 payloads may be in progress at the same time per connection. Currently, UMP Mixed Data Set messages are not
supported and are ignored.

# Connectivity

The `MIDI` class listens for changes to the MIDI nework and creates / destroys connections to external devices when necessary.
The `Monitor` protocol has methods you can implement to be notified when connections and/or devices change, including when
the MIDI channel or group being used by an external device changes. To control which devices are connected to, set
`MIDI.connectionFilter`:

```swift
midi.connectionFilter = { uniqueId in allowedDevices.contains(uniqueId) }
```

For SwiftUI, `MIDI.status` is an `@Observable` object with the current `activeConnections`, `channels`, and `groups`:

```swift
struct ConnectionsView: View {
  let midi: MIDI
  var body: some View {
    Text("\(midi.status.activeConnections.count) connected")
  }
}
```

# Concurrency

The package builds in Swift 6 language mode with complete strict concurrency checking, and requires iOS 17 / macOS 14.

* `MIDI` is `Sendable` and may be used from any thread. Only `start()` must be called on the main actor.
* `Receiver` methods are called directly on CoreMIDI's high-priority receive thread, so MIDI messages arrive with as
  little latency as possible. The protocol therefore requires `Sendable`: protect any mutable state (for example with
  `OSAllocatedUnfairLock`), keep the work short, and never block. If a receiver wraps an audio API that is safe to call
  from any thread but is not marked `Sendable`, `@unchecked Sendable` is the appropriate escape hatch.
* `Monitor` is a `@MainActor` protocol. Events are delivered asynchronously on the main actor in the order they occurred,
  so a monitor can update UI state directly with no locking.
* `MIDI.status` is updated on the main actor; `MIDI.channels`, `MIDI.groups`, and `MIDI.activeConnections` are
  thread-safe snapshots that can be read from anywhere.
* `MIDI.connectionFilter` is called on an internal queue and must be `@Sendable`.


[License Badge]: https://img.shields.io/github/license/bradhowes/AStar.svg?color=yellow "MIT License"
[License]: https://github.com/bradhowes/AStar/blob/master/LICENSE.txt

[Swift Badge]: https://img.shields.io/badge/swift-5.3-orange.svg "Swift 5.3"
[Swift]: https://swift.org/blog/swift-5-3-released/
