// Copyright © 2021-2026 Brad Howes. All rights reserved.
import os
@testable import MorkAndMIDI
import CoreMIDI
import Foundation
import Testing

/// True if this process may create virtual MIDI sources. On iOS, CoreMIDI only allows that for apps that declare the
/// `audio` background mode; a Swift package test bundle has no Info.plist to declare it, so creation fails with
/// `kMIDINotPermitted`. Evaluated once by probing with a temporary client and source.
///
/// CoreMIDI delivers client notifications on the run loop of the thread that created the *first* client in the process
/// (see `MIDIClientCreate` in MIDIServices.h). This probe is usually that first client, and Swift Testing evaluates
/// trait conditions on a background thread whose run loop never runs -- if the probe ran there, no `MIDI` instance would
/// ever see a setup change. So always probe on the main thread.
let virtualSourcesAllowed: Bool = Thread.isMainThread ? probeVirtualSources() : DispatchQueue.main.sync {
  probeVirtualSources()
}

private func probeVirtualSources() -> Bool {
  var client = MIDIClientRef()
  guard MIDIClientCreateWithBlock("VirtualSourceProbe" as CFString, &client, nil) == noErr else { return false }
  defer { MIDIClientDispose(client) }
  var source = MIDIEndpointRef()
  let err = MIDISourceCreateWithProtocol(client, "VirtualSourceProbe" as CFString, ._2_0, &source)
  if err == noErr { MIDIEndpointDispose(source) }
  return err != kMIDINotPermitted
}

extension Trait where Self == ConditionTrait {

  /// Skip a test or suite if virtual MIDI sources cannot be created (e.g. when running in the iOS simulator).
  static var requiresVirtualSources: Self {
    .enabled(if: virtualSourcesAllowed, """
      Creating virtual MIDI sources is not permitted (kMIDINotPermitted). On iOS this requires the 'audio' \
      background mode, which a Swift package test bundle cannot declare.
      """)
  }
}
