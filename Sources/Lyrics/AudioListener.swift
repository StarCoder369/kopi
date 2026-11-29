import AppKit
import CoreAudio
import AudioToolbox
import LyricsCore

/// Listens to the music player's sound only (never the microphone) to find beats.
/// Audio is analyzed as it arrives and is neither stored nor sent anywhere.
final class AudioListener: @unchecked Sendable {
    private let lock = NSLock()
    private var detector = BeatDetector(sampleRate: 48_000)
    private var lastBeat = Date.distantPast
    private var voiceOnsets: [Date] = []
    private var beatCount = 0
    private var intervals: [Double] = []
    private var loudest: Float = 0

    // Touched on the main thread only.
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private var listeningTo: [AudioObjectID] = []
    private var asked: String?
    private var looked = Date.distantPast
    private let queue = DispatchQueue(label: "lyrics.audio", qos: .userInteractive)

    /// 1 on a heard beat, fading. Nil when no beat was heard lately, so tempo can take over.
    func pulse(at date: Date) -> Double? {
        lock.lock(); defer { lock.unlock() }
        let age = date.timeIntervalSince(lastBeat)
        guard age < 2.5 else { return nil }
        return age < 0 ? 0 : exp(-7 * age)
    }

    /// Beats per minute from recent gaps between heard beats, once there are enough.
    func tempo() -> Double? {
        lock.lock(); defer { lock.unlock() }
        guard intervals.count >= 6 else { return nil }
        let middle = intervals.sorted()[intervals.count / 2]
        // Rounded so small changes do not shift an animation under way.
        return (60 / middle / 4).rounded() * 4
    }

    /// The heard voice-range onset nearest to a moment, as seconds after it.
    func voiceDelay(near date: Date, within window: Double = 0.6) -> Double? {
        lock.lock(); defer { lock.unlock() }
        return voiceOnsets.map { $0.timeIntervalSince(date) }.filter { abs($0) <= window }
            .min { abs($0) < abs($1) }
    }

    /// Beats heard and peak level since the last call.
    func takeStats() -> (beats: Int, peak: Float) {
        lock.lock(); defer { lock.unlock() }
        defer { beatCount = 0; loudest = 0 }
        return (beatCount, loudest)
    }

    /// Follows the player with this bundle ID. Safe to call repeatedly; nil stops listening.
    @MainActor
    func follow(_ bundleID: String?) {
        // Listing every audio process is not free, so the same request is looked up every 5 s.
        if bundleID == asked, Date().timeIntervalSince(looked) < 5 { return }
        asked = bundleID
        looked = Date()
        let processes = bundleID.map(Self.audioProcesses) ?? []
        guard processes != listeningTo else { return }
        stop()
        listeningTo = processes
        guard !processes.isEmpty else { return }
        if let problem = start(processes) {
            SyncLog.write("audio: could not listen (\(problem))")
            stop()
            // Keep the list so a failure is not retried twice a second.
            listeningTo = processes
        } else {
            SyncLog.write("audio: listening to \(processes.count) process(es)")
        }
    }

    @MainActor
    private func start(_ processes: [AudioObjectID]) -> String? {
        let description = CATapDescription(stereoMixdownOfProcesses: processes)
        description.uuid = UUID()
        description.muteBehavior = .unmuted
        description.isPrivate = true
        var status = AudioHardwareCreateProcessTap(description, &tap)
        guard status == noErr else { return "tap \(status)" }

        var format = AudioStreamBasicDescription()
        guard Self.read(tap, kAudioTapPropertyFormat, into: &format), format.mSampleRate > 0 else { return "format" }
        lock.lock()
        detector = BeatDetector(sampleRate: format.mSampleRate)
        lock.unlock()

        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "kopi listener",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapUIDKey: description.uuid.uuidString,
                kAudioSubTapDriftCompensationKey: true,
            ]],
        ]
        status = AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device)
        guard status == noErr else { return "device \(status)" }

        // Sound arrives in larger pieces, so the app wakes less often. About 20 ms, too short to see.
        var frames = UInt32(1024)
        var size = Self.address(kAudioDevicePropertyBufferFrameSize)
        AudioObjectSetPropertyData(device, &size, 0, nil, UInt32(MemoryLayout<UInt32>.size), &frames)

        status = AudioDeviceCreateIOProcIDWithBlock(&proc, device, queue) { [weak self] _, input, _, _, _ in
            self?.hear(input)
        }
        guard status == noErr, let proc else { return "callback \(status)" }
        // macOS asks for audio recording permission here the first time.
        status = AudioDeviceStart(device, proc)
        return status == noErr ? nil : "start \(status)"
    }

    @MainActor
    func stop() {
        if let proc {
            AudioDeviceStop(device, proc)
            AudioDeviceDestroyIOProcID(device, proc)
        }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        proc = nil
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
        listeningTo = []
        lock.lock()
        intervals = []
        lastBeat = .distantPast
        voiceOnsets = []
        lock.unlock()
    }

    private func hear(_ list: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        guard let buffer = buffers.first, let data = buffer.mData else { return }
        let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
        let samples = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: count)
        let now = Date()
        lock.lock(); defer { lock.unlock() }
        // Interleaved channels: reading the first one is enough.
        let found = detector.process(samples, stride: max(1, Int(buffer.mNumberChannels)))
        for value in samples { loudest = max(loudest, abs(value)) }
        if let ago = found.beat {
            let heardAt = now.addingTimeInterval(-ago)
            var gap = heardAt.timeIntervalSince(lastBeat)
            if gap < 2 {
                // Fold missed or doubled hits into a normal beat length.
                while gap > 0.9 { gap /= 2 }
                if gap >= 0.3 {
                    intervals.append(gap)
                    if intervals.count > 16 { intervals.removeFirst() }
                }
            }
            lastBeat = heardAt
            beatCount += 1
        }
        if let ago = found.voice {
            voiceOnsets.append(now.addingTimeInterval(-ago))
            if voiceOnsets.count > 80 { voiceOnsets.removeFirst() }
        }
    }

    /// Core Audio's objects for the processes of an app, including its helpers.
    private static func audioProcesses(_ bundleID: String) -> [AudioObjectID] {
        var address = Self.address(kAudioHardwarePropertyProcessObjectList)
        let system = AudioObjectID(kAudioObjectSystemObject)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.filter { id in
            var name: Unmanaged<CFString>?
            guard read(id, kAudioProcessPropertyBundleID, into: &name),
                  let owner = name?.takeRetainedValue() as String? else { return false }
            return owner == bundleID || owner.hasPrefix(bundleID + ".")
        }.sorted()
    }

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                   mElement: kAudioObjectPropertyElementMain)
    }

    private static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                into value: inout T) -> Bool {
        var property = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        return withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &property, 0, nil, &size, $0) == noErr
        }
    }
}
