#if os(iOS)
import ComposableArchitecture
import KatanaCore
import SwiftUI

/// The same tuner as `TunerView`, arranged for a phone.
struct PhoneTunerSheet: View {

    let store: StoreOf<TunerFeature>
    let isLookOnly: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.verticalSizeClass) private var height

    private var note: Note? { store.note }

    var body: some View {
        let arrangement = height == .compact ? AnyLayout(HStackLayout(spacing: 24)) : AnyLayout(VStackLayout(spacing: 20))

        NavigationStack {
            VStack(spacing: 16) {
                arrangement {
                    TunerMeter(cents: note?.cents, isInTune: note?.isInTune == true)
                        .frame(maxWidth: 420)
                    HStack(spacing: 14) {
                        Lamp(symbol: "♭", color: .orange, isOn: note.map { !$0.isInTune && $0.cents < 0 } ?? false)
                        noteName
                        Lamp(symbol: "♯", color: .orange, isOn: note.map { !$0.isInTune && $0.cents > 0 } ?? false)
                    }
                }
                Text(status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if !store.isAmpTuning {
                    //the amp has its own reference, this one is only for ours.
                    Stepper(
                        "Pitch \(store.reference) Hz",
                        value: Binding(get: { store.reference }, set: { store.send(.referenceChanged($0)) }),
                        in: TunerFeature.State.references
                    )
                    .monospacedDigit()
                    .fixedSize()
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Tuner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                        .tint(.gray)
                }
            }
        }
        .presentationDetents(height == .compact ? [.large] : [.fraction(0.65), .large])
        .tint(.white)
        .task { await store.send(.started).finish() }
    }

    private var status: String {
        if store.isAmpTuning { return "The amp is in tuner mode while this is open." }
        guard let problem = store.problem else {
            return "I'm listening to the sound that comes out of the amp, so turn off the octave and pitch effects while you tune."
        }
        //without the cable the only tuner left is the one of the amp, and turning it on changes something there.
        return isLookOnly ? "\(problem)\nOr unlock the controls, and I'll use the tuner of the amp." : problem
    }

    private var noteName: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(note?.name ?? "–")
                .font(.system(size: 76, weight: .bold))
            Text(note.map { "\($0.octave)" } ?? "")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(note?.isInTune == true ? AnyShapeStyle(.green) : AnyShapeStyle(.white))
        .frame(width: 170, height: 90)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(note.map { "\($0.name) \($0.octave), \(Int($0.cents.rounded())) cents" } ?? "No note")
    }
}
#endif
