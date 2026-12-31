#if os(macOS)
import CoreAudio

/// Core Audio speaks in ids and pointers, this makes it look like a regular object.
struct AudioDevice: Equatable {

    enum Direction {
        case input
        case output

        var scope: AudioObjectPropertyScope {
            self == .input ? kAudioObjectPropertyScopeInput : kAudioObjectPropertyScopeOutput
        }
    }

    let id: AudioObjectID

    static var all: [AudioDevice] {
        AudioDevice(id: AudioObjectID(kAudioObjectSystemObject)).list(kAudioHardwarePropertyDevices).map(AudioDevice.init)
    }

    /// Never another microphone: through the speakers it would howl.
    static var amp: AudioDevice? {
        all.first { $0.name.localizedCaseInsensitiveContains("katana:go") && !$0.streams(.input).isEmpty }
    }

    /// Where the computer is playing. When the amp is plugged macOS likes to use it for that too, and then we go
    /// for the speakers that come with the computer.
    static func speakers(besides amp: AudioDevice) -> AudioDevice? {

        let system = AudioDevice(id: AudioObjectID(kAudioObjectSystemObject))
        let chosen = AudioDevice(id: system.value(kAudioHardwarePropertyDefaultOutputDevice) ?? 0)
        if chosen.id != kAudioObjectUnknown, chosen != amp, !chosen.streams(.output).isEmpty { return chosen }

        return all.first {
            $0.isBuiltIn && !$0.streams(.output).isEmpty
        }
    }

    var name: String { text(kAudioObjectPropertyName) }
    var uid: String { text(kAudioDevicePropertyDeviceUID) }

    var isBuiltIn: Bool { value(kAudioDevicePropertyTransportType) == kAudioDeviceTransportTypeBuiltIn }

    /// The headphone jack is built in too, but what's plugged in there can play the lows.
    var isInternalSpeaker: Bool {
        isBuiltIn && value(kAudioDevicePropertyDataSource, scope: kAudioObjectPropertyScopeOutput) == Self.internalSpeaker
    }

    //'ispk', the name for this one is in IOKit and not in here.
    private static let internalSpeaker = UInt32(0x6973_706B)

    var rate: Double {
        get { value(kAudioDevicePropertyNominalSampleRate) ?? 0 }
        nonmutating set { set(kAudioDevicePropertyNominalSampleRate, to: newValue) }
    }

    var bufferSize: Int {
        get { Int(value(kAudioDevicePropertyBufferFrameSize) ?? UInt32(0)) }
        nonmutating set { set(kAudioDevicePropertyBufferFrameSize, to: UInt32(newValue)) }
    }

    func streams(_ direction: Direction) -> [AudioObjectID] {
        list(kAudioDevicePropertyStreams, scope: direction.scope)
    }

    /// In samples, what the device itself says that it takes.
    func delay(_ direction: Direction) -> Int {

        let stream = streams(direction).first.map(AudioDevice.init)
        let ret: [UInt32?] = [
            value(kAudioDevicePropertyLatency, scope: direction.scope),
            value(kAudioDevicePropertySafetyOffset, scope: direction.scope),
            stream?.value(kAudioStreamPropertyLatency),
        ]
        return ret.reduce(0) { $0 + Int($1 ?? 0) }
    }

    private func value<Value: Numeric & BitwiseCopyable>(
        _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> Value? {
        var address = AudioObjectPropertyAddress(selector, scope: scope)
        var ret = Value.zero
        var size = UInt32(MemoryLayout<Value>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &ret) == noErr ? ret : nil
    }

    private func set<Value: Numeric & BitwiseCopyable>(_ selector: AudioObjectPropertySelector, to value: Value) {
        var address = AudioObjectPropertyAddress(selector)
        var value = value
        AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<Value>.size), &value)
    }

    private func text(_ selector: AudioObjectPropertySelector) -> String {
        var address = AudioObjectPropertyAddress(selector)
        var ret: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &ret) == noErr else { return "" }
        return ret.map { $0.takeRetainedValue() as String } ?? ""
    }

    private func list(
        _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> [AudioObjectID] {
        var address = AudioObjectPropertyAddress(selector, scope: scope)
        var size = UInt32(0)
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ret = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &ret) == noErr ? ret : []
    }
}

extension AudioObjectPropertyAddress {

    init(_ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) {
        self.init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
}
#endif
