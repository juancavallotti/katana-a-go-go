import CoreMIDI

/// A device we can both send to and listen to. In Core MIDI those are two separate endpoints.
///
/// USB and Bluetooth devices look the same from here, once a Bluetooth one is paired it's just another port.
public struct MIDIPort: Equatable, Sendable {

    public let name: String
    let source: MIDIEndpointRef
    let destination: MIDIEndpointRef

    /// Every two-way port on this computer.
    public static func all() -> [MIDIPort] {

        let destinations = (0..<MIDIGetNumberOfDestinations()).map(MIDIGetDestination)

        //a Bluetooth device that we paired before stays on the list while it's away.
        return (0..<MIDIGetNumberOfSources()).map(MIDIGetSource).filter { !isOffline($0) }.compactMap { source in
            //the names don't match on the real amp, one is "KATANA:GO MIDI OUT" and the other "KATANA:GO MIDI IN".
            //what they have in common is the entity they belong to.
            if let entity = entity(of: source) {
                guard let destination = destinations.first(where: { self.entity(of: $0) == entity }) else { return nil }
                return MIDIPort(name: name(of: entity), source: source, destination: destination)
            }

            //the ones created by other apps belong to nobody, there the name is all we have.
            let name = displayName(of: source)
            guard let destination = destinations.first(where: { displayName(of: $0) == name }) else { return nil }
            return MIDIPort(name: name, source: source, destination: destination)
        }
    }

    /// The ports that look like a Katana, the best candidate goes first.
    public static func katanas() -> [MIDIPort] {
        let ports = all()
        return rankKatanas(ports.map(\.name)).map { ports[$0] }
    }

    /// Boss devices often show a second port to control a DAW, that one doesn't answer to us so it goes last.
    static func rankKatanas(_ names: [String]) -> [Int] {

        let candidates = names.indices.filter { names[$0].localizedCaseInsensitiveContains("katana") }
        let isControlPort = { (index: Int) in names[index].localizedCaseInsensitiveContains("ctrl") }

        return candidates.filter { !isControlPort($0) } + candidates.filter(isControlPort)
    }

    private static func entity(of endpoint: MIDIEndpointRef) -> MIDIEntityRef? {
        var ret = MIDIEntityRef()
        guard MIDIEndpointGetEntity(endpoint, &ret) == noErr, ret != 0 else { return nil }
        return ret
    }

    static func isAround(_ source: MIDIEndpointRef) -> Bool {
        !isOffline(source) && (0..<MIDIGetNumberOfSources()).contains { MIDIGetSource($0) == source }
    }

    private static func isOffline(_ object: MIDIObjectRef) -> Bool {
        var ret = Int32(0)
        return MIDIObjectGetIntegerProperty(object, kMIDIPropertyOffline, &ret) == noErr && ret != 0
    }

    private static func name(of entity: MIDIEntityRef) -> String {
        var device = MIDIDeviceRef()
        guard MIDIEntityGetDevice(entity, &device) == noErr else { return string(entity, kMIDIPropertyName) }
        return fullName(entity: string(entity, kMIDIPropertyName), device: string(device, kMIDIPropertyName))
    }

    /// Over USB the entity already says "KATANA:GO", but over Bluetooth it can be only "Bluetooth" and then the
    /// device is the one with the name.
    static func fullName(entity: String, device: String) -> String {
        guard !device.isEmpty, !entity.localizedCaseInsensitiveContains(device) else { return entity }
        return entity.isEmpty ? device : "\(device) \(entity)"
    }

    private static func displayName(of endpoint: MIDIEndpointRef) -> String {
        string(endpoint, kMIDIPropertyDisplayName)
    }

    private static func string(_ object: MIDIObjectRef, _ property: CFString) -> String {
        var ret: Unmanaged<CFString>?
        guard MIDIObjectGetStringProperty(object, property, &ret) == noErr else { return "" }
        return ret?.takeRetainedValue() as String? ?? ""
    }
}
