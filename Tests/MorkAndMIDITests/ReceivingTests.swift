// Copyright © 2021-2026 Brad Howes. All rights reserved.

@testable import MorkAndMIDI
import CoreMIDI
import Testing

extension CoreMIDITests {

  @Suite(.requiresVirtualSources)
  struct ReceivingTests: MIDITestSuite {

    let harness: MIDIHarness

    init() async {
      harness = await MIDIHarness()
    }

    func sendMIDIPackets(source: MIDIEndpointRef) {
      let packetBuilder = MIDIPacketList.Builder(byteSize: MemoryLayout<MIDIPacketList>.size /
                                                 MemoryLayout<UInt8>.stride)

      let payloads = [
        // v1 note ON
        [UInt8(0x91), UInt8(0x60), UInt8(0x7F)],
        // v1 note OFF
        [UInt8(0x81), UInt8(0x60), UInt8(0x00)]
      ]

      for bytes in payloads {
        packetBuilder.append(timestamp: mach_absolute_time(), data: bytes)
      }

      #expect(midi.channels.isEmpty)
      _ = packetBuilder.withUnsafePointer {
        MIDIReceived(source1, $0)
      }
    }

    func sendMIDIEvents(source: MIDIEndpointRef, protocol: MIDIProtocolID) {
      let packetBuilder = MIDIEventList.Builder(inProtocol: `protocol`,
                                                wordSize: MemoryLayout<MIDIEventList>.size /
                                                MemoryLayout<UInt32>.stride)
      let payloads = [
        // v1 note ON/OFF
        [UInt32(0x21_91_60_7F)], [UInt32(0x21_81_60_00)],
        // v2 note ON/OFF
        [UInt32(0x41_92_03_04), UInt32(0x23_45_67_89), UInt32(0x41_81_01_02), UInt32(0x12_34_56_78)]
      ]

      for words in payloads {
        packetBuilder.append(timestamp: mach_absolute_time(), words: words)
      }

      #expect(midi.channels.isEmpty)
      _ = packetBuilder.withUnsafePointer {
        MIDIReceivedEventList(source1, $0)
      }
    }

    /// What `sendMIDIEvents` sends, as received on a port that delivers MIDI 2.0 values unchanged
    let allEvents: [MIDIMessage] = [
      .noteOn1(1, 96, 127),
      .noteOff1(1, 96, 0),
      .noteOn2(2, 3, 0x2345, 4, 0x6789),
      .noteOff2(1, 1, 0x1234, 2, 0x5678)
    ]

    /// What `sendMIDIEvents` sends, as received on a port that converts MIDI 2.0 values to MIDI 1.0
    let allEventsAsMIDI1: [MIDIMessage] = [
      .noteOn1(1, 96, 127),
      .noteOff1(1, 96, 0),
      .noteOn1(2, 3, 17),
      .noteOff1(1, 1, 9)
    ]

    /// What `sendMIDIPackets` sends
    let packetEvents: [MIDIMessage] = [
      .noteOn1(1, 96, 127),
      .noteOff1(1, 96, 0)
    ]

    @Test func `MIDI v2 receiving MIDI v2`() async {
      await createSource1(midiProtocol: ._2_0)
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }
      sendMIDIEvents(source: source1, protocol: ._2_0)
      await waitUntil(timeout: .seconds(5)) { recorder.events.count == allEvents.count }
      #expect(recorder.messages == allEvents)
      #expect(recorder.events.allSatisfy { $0.source.uniqueID == source1.uniqueId && $0.timestamp != 0 })
    }

    @Test func `MIDI v2 receiving MIDI v1`() async {
      await createSource1(midiProtocol: ._1_0)
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }
      sendMIDIEvents(source: source1, protocol: ._1_0)
      await waitUntil(timeout: .seconds(5)) { recorder.events.count == allEvents.count }
      // CoreMIDI converts the MIDI 1.0 messages to MIDI 2.0 ones, which compare equal to the originals.
      #expect(recorder.messages == allEvents)
    }

    @Test func `MIDI v2 receiving legacy MIDI v1`() async {
      await createSource1(midiProtocol: ._1_0)
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }
      sendMIDIPackets(source: source1)
      await waitUntil(timeout: .seconds(5)) { recorder.events.count == packetEvents.count }
      #expect(recorder.messages == packetEvents)
    }

    @Test func `MIDI v1 receiving MIDI v2`() async {
      createMIDIWithoutStarting(midiProto: .v1_0)
      midi.start()
      await createSource1(midiProtocol: ._2_0)
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }
      sendMIDIEvents(source: source1, protocol: ._2_0)
      await waitUntil(timeout: .seconds(5)) { recorder.events.count == allEventsAsMIDI1.count }
      #expect(recorder.messages == allEventsAsMIDI1)
    }

    @Test func `MIDI v1 receiving MIDI v1`() async {
      createMIDIWithoutStarting(midiProto: .v1_0)
      midi.start()
      await createSource1(midiProtocol: ._1_0)
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }
      sendMIDIEvents(source: source1, protocol: ._1_0)
      await waitUntil(timeout: .seconds(5)) { recorder.events.count == allEvents.count }
      #expect(recorder.messages == allEvents)
    }

    @Test func `MIDI v1 receiving legacy MIDI v1`() async {
      createMIDIWithoutStarting(midiProto: .v1_0)
      midi.start()
      await createSource1(midiProtocol: ._1_0)
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }
      sendMIDIPackets(source: source1)
      await waitUntil(timeout: .seconds(5)) { recorder.events.count == packetEvents.count }
      #expect(recorder.messages == packetEvents)
    }

    @Test func `Legacy MIDI v1 receiving MIDI v2`() async {
      createMIDIWithoutStarting(midiProto: .legacy)
      midi.start()
      await createSource1(midiProtocol: ._2_0)
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }
      sendMIDIEvents(source: source1, protocol: ._2_0)
      await waitUntil(timeout: .seconds(5)) { recorder.events.count == allEventsAsMIDI1.count }
      #expect(recorder.messages == allEventsAsMIDI1)
    }

    @Test func `Legacy MIDI v1 receiving MIDI v1`() async {
      createMIDIWithoutStarting(midiProto: .legacy)
      midi.start()
      await createSource1(midiProtocol: ._1_0)
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }
      sendMIDIEvents(source: source1, protocol: ._1_0)
      await waitUntil(timeout: .seconds(5)) { recorder.events.count == allEventsAsMIDI1.count }
      // CoreMIDI translates the MIDI 2.0 note messages into MIDI 1.0 ones for the legacy packet-list port.
      #expect(recorder.messages == allEventsAsMIDI1)
    }

    @Test func `Legacy MIDI v1 receiving legacy MIDI v1`() async {
      createMIDIWithoutStarting(midiProto: .legacy)
      midi.start()
      await createSource1(midiProtocol: ._1_0)
      await waitUntil(timeout: .seconds(5)) { midi.activeConnections.contains(source1.uniqueId) }
      sendMIDIPackets(source: source1)
      await waitUntil(timeout: .seconds(5)) { recorder.events.count == packetEvents.count }
      #expect(recorder.messages == packetEvents)
    }
  }
}
