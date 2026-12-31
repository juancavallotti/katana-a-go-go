import CoreMIDI

/// A device we can both send to and listen to. In Core MIDI those are two separate endpoints, we pair them by name.
///
/// USB and Bluetooth devices look the same from here, once a Bluetooth one is paired it's just another port.
public struct MIDIPort: Equatable, Sendable {

    public let name: String
    let source: MIDIEndpointRef
    let destination: MIDIEndpointRef

    /// Every two-way port on this computer.
    public static func all() -> [MIDIPort] {

        let destinations = (0..<MIDIGetNumberOfDestinations()).map(MIDIGetDestination)

        return (0..<MIDIGetNumberOfSources()).map(MIDIGetSource).compactMap { source in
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

    private static func displayName(of endpoint: MIDIEndpointRef) -> String {
        var ret: Unmanaged<CFString>?
        guard MIDIObjectGetStringProperty(endpoint, kMIDIPropertyDisplayName, &ret) == noErr else { return "" }
        return ret?.takeRetainedValue() as String? ?? ""
    }
}
