import ComposableArchitecture
import KatanaAgent
import KatanaCore

/// The AI agents move the same knobs as the person, so what they do is seen on the screen and follows the same rules.
extension AppFeature {

    func answer(_ call: AgentCall, _ state: inout State) -> Effect<Action> {

        guard state.isConnected else {
            call.answer(.problem("There's no amp connected. Ask the person to plug it in with the app open."))
            return .none
        }
        guard let sound = state.sound.sound, !state.sound.isReading else {
            call.answer(.problem("The app is still reading the sound from the amp, try again in a few seconds."))
            return .none
        }

        switch call.request {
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
        }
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
        [state.presets.current?.label, sound.name].compactMap { $0 }.joined(separator: " ")
    }
}
