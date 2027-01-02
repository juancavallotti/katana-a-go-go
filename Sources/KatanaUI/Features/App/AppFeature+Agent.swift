import ComposableArchitecture
import Foundation
import KatanaAgent
import KatanaCore

/// The AI agents move the same knobs as the person, so what they do is seen on the screen and follows the same rules.
extension AppFeature {

    func answer(_ call: AgentCall, _ state: inout State) -> Effect<Action> {

        //saying hi doesn't need an amp.
        guard call.request != .hello else {
            call.answer(AgentReply("Hi!"))
            return .none
        }
        guard state.isConnected else {
            call.answer(.problem("There's no amp connected. Ask the person to plug it in with the app open."))
            return .none
        }
        guard let sound = state.sound.sound, !state.sound.isReading else {
            call.answer(.problem("The app is still reading the sound from the amp, try again in a few seconds."))
            return .none
        }

        switch call.request {
        case .hello:
            return .none

        case .look:
            call.answer(AgentReply(sound.description(preset: presetName(state, sound)).text))
            return .none

        case let .change(summary, changes):
            guard !state.isLookOnly else {
                call.answer(.problem("The app is in look only mode. The person can press \"Unlock controls\" in the app to allow changes."))
                return .none
            }
            do {
                let resolved = try sound.resolve(changes)
                var work = state.agentWork ?? AgentWork(summary: summary)
                work.summary = summary
                for change in resolved where work.before[change.parameter] == nil {
                    work.before[change.parameter] = sound[change.parameter]
                }
                state.agentWork = work
                call.answer(AgentReply("Done. The person can hear it now.\n" + resolved.map(\.text).joined(separator: "\n")))
                return move(resolved.map { ($0.parameter, $0.value) })
            } catch {
                call.answer(.problem("Nothing changed. \(error.localizedDescription)"))
                return .none
            }

        case .undo:
            guard state.agentWork != nil else {
                call.answer(AgentReply("There's nothing of yours to undo on this sound."))
                return .none
            }
            guard !state.isLookOnly else {
                call.answer(.problem("The person locked the controls in the app, so I can't change anything now."))
                return .none
            }
            call.answer(AgentReply("Done, everything you changed is how it was before."))
            return undoAgent(&state)

        case let .list(search, source):
            call.answer(AgentReply(list(state, search, source).text))
            return .none

        case let .load(id, losingChanges):
            guard !state.isLookOnly else {
                call.answer(.problem("The app is in look only mode. The person can press \"Unlock controls\" in the app to allow changes."))
                return .none
            }
            guard let tone = tone(id, in: state.presets), let name = state.presets.name(of: tone) else {
                call.answer(.problem("There's no sound with the id \"\(id)\" in this mode. list_sounds has all of them."))
                return .none
            }
            guard losingChanges || !state.sound.isEdited else {
                call.answer(.problem("""
                    Nothing was loaded, the sound that's playing has changes that are not saved. Ask the person if they want to \
                    keep them with save_sound, or lose them with discard_changes.
                    """))
                return .none
            }
            call.answer(AgentReply("Loading \"\(name)\", it takes a couple of seconds. Then get_sound has all its settings."))
            //if it's the one that's playing, this is how its changes go away.
            return .send(.presets(tone == state.presets.selected ? .reloadTapped : .tapped(tone)))

        case let .save(name):
            let name = state.presets.library.freeName(name, for: sound.mode)
            call.answer(AgentReply("Saved in My Sounds as \"\(name)\"."))
            return .send(.presets(.saved(name: name, sound)))
        }
    }

    // MARK: - The sounds in words

    private func list(_ state: State, _ search: String, _ source: AgentSource) -> JSON {

        //the same search as the person has, on a copy so their list doesn't move.
        var presets = state.presets
        presets.search = search
        presets.filter = switch source {
        case .all: .all
        case .amp: .amp
        case .mySounds: .mine
        case .favorites: .favorites
        }

        func describe(_ tone: PresetsFeature.Tone) -> JSON {
            ["id": .string(id(of: tone)), "name": .string(presets.name(of: tone) ?? "not read yet"), "favorite": .bool(presets.isFavorite(tone))]
        }

        var ret: [String: JSON] = [
            "mySounds": .array(presets.visibleSounds.map { describe(.mine($0.id)) }),
            "banks": .array(presets.visibleBanks.map {
                ["bank": .string($0.name), "presets": .array($0.presets.map { describe(.preset($0.slot)) })]
            }),
        ]
        if let mode = state.mode { ret["instrument"] = .string(mode.rawValue) }
        if let selected = state.presets.selected {
            ret["playing"] = ["id": .string(id(of: selected)), "hasUnsavedChanges": .bool(state.sound.isEdited)]
        }
        return .object(ret)
    }

    private func id(of tone: PresetsFeature.Tone) -> String {
        switch tone {
        case let .preset(slot): slot.label
        case let .mine(id): id.uuidString
        }
    }

    private func tone(_ id: String, in presets: PresetsFeature.State) -> PresetsFeature.Tone? {
        if let slot = PresetSlot(label: id) { return .preset(slot) }
        guard let id = UUID(uuidString: id), let saved = presets.library[id], saved.mode == presets.mode else { return nil }
        return .mine(id)
    }

    func undoAgent(_ state: inout State) -> Effect<Action> {
        guard let work = state.agentWork else { return .none }
        state.agentWork = nil
        return move(work.before.map { ($0.key, $0.value) })
    }

    private func move(_ values: [(SoundParameter, Int)]) -> Effect<Action> {
        .concatenate(values.map { .send(.sound(.changed($0, $1))) })
    }

    private func presetName(_ state: State, _ sound: Sound) -> String {
        [state.presets.selectedLabel, state.presets.selectedName ?? sound.name].compactMap { $0 }.joined(separator: " ")
    }
}
