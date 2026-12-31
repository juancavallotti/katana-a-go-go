import Foundation
import KatanaCore

/// A sound in words, and back.
extension Sound {

    public struct Resolved: Equatable, Sendable {
        public let parameter: SoundParameter
        public let value: Int
        /// "Reverb, Type: Hall", to tell what happened.
        public let text: String
    }

    public struct Misunderstood: LocalizedError, Equatable {
        public let errorDescription: String?
    }

    public func description(preset: String) -> JSON {
        var ret: [String: JSON] = [
            "preset": .string(preset),
            "instrument": .string(mode.rawValue),
            "sections": .array(SoundSection.all(in: self).map(describe)),
        ]
        if let stages = SignalChain.stages(of: self) {
            ret["signalOrder"] = .array(stages.map {
                switch $0 {
                case let .pedal(pedal): .string(pedal.name(in: mode))
                case .amp: "Amp"
                }
            })
        }
        return .object(ret)
    }

    private func describe(_ section: SoundSection) -> JSON {
        ["name": .string(section.name), "settings": .array(section.settings.map { setting in
            let value = self[setting.parameter]
            let text = setting.text(for: value)

            guard setting.options == nil else {
                return ["name": .string(setting.name), "value": .string(text),
                        "options": .array(setting.options!.map { .string($0.name) })]
            }
            let range = setting.parameter.range
            var ret: [String: JSON] = [
                "name": .string(setting.name), "value": .number(Double(value)),
                "min": .number(Double(range.lowerBound)), "max": .number(Double(range.upperBound)),
            ]
            //for the ones where the number alone says nothing, like the frequencies.
            if text != "\(value)" {
                ret["reads"] = .string(text)
                ret["minReads"] = .string(setting.text(for: range.lowerBound))
                ret["maxReads"] = .string(setting.text(for: range.upperBound))
            }
            return .object(ret)
        })]
    }

    /// Finds what each change is about, in order, because changing the type of a pedal changes what it has inside.
    /// One that we don't understand stops all of them, half of an idea can sound pretty bad.
    public func resolve(_ changes: [AgentChange]) throws -> [Resolved] {

        var sound = self
        return try changes.map { change in

            let sections = SoundSection.all(in: sound)
            guard let section = sections.first(where: { $0.name.lowercased() == change.section.lowercased() }) else {
                throw misunderstood("There's no \"\(change.section)\" here. There is: \(list(sections.map(\.name)))")
            }
            guard let setting = section.settings.first(where: { $0.name.lowercased() == change.setting.lowercased() }) else {
                throw misunderstood("\(section.name) has no \"\(change.setting)\" with its current type. It has: \(list(section.settings.map(\.name)))")
            }
            guard let value = value(of: change.value, for: setting) else {
                let range = setting.parameter.range
                let accepted = setting.options.map { list($0.map(\.name)) }
                    ?? "numbers from \(range.lowerBound) to \(range.upperBound), which read from \(setting.text(for: range.lowerBound)) to \(setting.text(for: range.upperBound))"
                throw misunderstood("\(section.name), \(setting.name) can't be \(change.value.text). It takes \(accepted)")
            }
            sound[setting.parameter] = value
            return Resolved(
                parameter: setting.parameter, value: value, text: "\(section.name), \(setting.name): \(setting.text(for: value))"
            )
        }
    }

    private func value(of wanted: JSON, for setting: SoundSection.Setting) -> Int? {
        switch wanted {
        case let .string(text): setting.value(for: text)
        case let .bool(isOn): setting.value(for: isOn ? "On" : "Off")
        //a number outside of the range is a misunderstanding, better to say it than to do something else.
        case let .number(number): Int(exactly: number).flatMap { setting.accepts($0) ? $0 : nil }
        default: nil
        }
    }

    private func misunderstood(_ text: String) -> Misunderstood { Misunderstood(errorDescription: text) }

    private func list(_ names: [String]) -> String { names.joined(separator: ", ") }
}
