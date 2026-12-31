import Testing
@testable import KatanaCore

struct SoundTests {

    @Test func wideValuesAreSplitInNibbles() {

        let time = Pedal.delay1.knobs(in: Sound())[0]
        #expect(time.encode(500) == [0, 1, 15, 4])

        var sound = Sound()
        sound[time] = 2000
        #expect(sound[time] == 2000)
    }

    @Test func valuesStayInRange() {
        #expect(AmpPanel.gain.encode(300) == [100])
        #expect(AmpPanel.gain.encode(-5) == [0])
    }

    @Test func valuesReadLikeOnAnAmp() {
        let booster = Pedal.booster.knobs(in: Sound())
        #expect(booster[2].text(for: 40) == "-10")
        #expect(booster[2].text(for: 50) == "0")
        #expect(Pedal.reverb.knobs(in: Sound())[0].text(for: 24) == "2.5 s")
        #expect(Pedal.delay1.knobs(in: Sound())[0].text(for: 380) == "380 ms")
    }

    /// With this many offsets a typo is easy, and it would move a setting that has nothing to do with the knob.
    @Test func noKnobFallsOutsideItsBlockOrSharesABadge() {

        for pedal in Pedal.allCases {
            //the ones without types still have knobs to check.
            let types = pedal.types(for: .guitar) + pedal.types(for: .bass)
            for type in types.isEmpty ? [(value: 0, name: "")] : types {
                var sound = Sound()
                if let parameter = pedal.typeParameter { sound[parameter] = type.value }
                let knobs = pedal.knobs(in: sound)

                #expect(knobs.allSatisfy { $0.offset + $0.width <= $0.block.length }, "\(pedal.name) \(type.name)")
                #expect(Set(knobs.map(\.offset)).count == knobs.count, "\(pedal.name) \(type.name)")
                #expect((1...(pedal.isWide ? 11 : 4)).contains(knobs.count), "\(pedal.name) \(type.name)")

                let settings = pedal.settings(in: sound)
                #expect(settings.allSatisfy { $0.offset + $0.width <= $0.block.length }, "\(pedal.name) \(type.name)")
                #expect(Set(settings.map(\.name)).count == settings.count, "\(pedal.name) \(type.name)")
                #expect(Set(knobs).isSubset(of: settings), "\(pedal.name) \(type.name)")
            }
        }
    }

    @Test func modEffectsDontStepOnEachOther() {
        let offsets = ModEffect.all.flatMap { $0.settings.flatMap { Array($0.offset..<($0.offset + ($0.isWide ? 4 : 1))) } }
        #expect(Set(offsets).count == offsets.count)

        //and together they fill the block. What's left is the user scale of the harmonist and the two mysteries of the
        //defretter.
        let missing = Set(0..<SoundBlock.mod.length).subtracting(offsets)
        #expect(missing == Set(161...184).union([222, 223]))
        #expect(ModEffect.all.map(\.type) == Array(0...33))
    }

    /// The amp has a setting for the level and one for the direct sound right next to it, and we had them mixed up.
    @Test func theTouchWahMovesItsOwnLevel() {
        #expect(ModEffect.knobs(for: 12, in: .mod).last?.offset == 66)
        #expect(ModEffect.knobs(for: 32, in: .mod).last?.offset == 235)
    }

    @Test func settingsReadLikeInTheGuide() {

        func text(_ pedal: Pedal, type: Int, _ name: String, _ value: Int) -> String? {
            var sound = Sound()
            if let parameter = pedal.typeParameter { sound[parameter] = type }
            return pedal.settings(in: sound).first { $0.name == name }?.text(for: value)
        }
        #expect(text(.mod, type: 0, "Crossover", 0) == "100 Hz")
        #expect(text(.mod, type: 0, "Crossover", 16) == "4 kHz")
        #expect(text(.mod, type: 0, "Low Pre-delay", 7) == "3.5 ms")
        #expect(text(.fx, type: 2, "Step Rate", 0) == "Off")
        #expect(text(.fx, type: 2, "Step Rate", 101) == "100")
        #expect(text(.fx, type: 23, "Harmony 1", 16) == "+3rd")
        #expect(text(.fx, type: 28, "Low Freq", 0) == "31.5 Hz")
        #expect(text(.fx, type: 28, "High Freq", 10) == "8 kHz")
        #expect(text(.compressor, type: 1, "Ratio", 17) == "INF:1")

        //these only exist for one type.
        #expect(text(.delay1, type: 1, "Tap Time", 50) == "50%")
        #expect(text(.delay1, type: 0, "Tap Time", 50) == nil)
        #expect(text(.reverb, type: 3, "Color", 50) == "50")
        #expect(text(.reverb, type: 0, "Color", 50) == nil)
    }

    @Test func appliesChangesFromTheAmp() {

        var sound = Sound()
        sound.apply([42], at: AmpPanel.gain.address)
        sound.apply([1], at: Pedal.reverb.switchParameter.address)
        //this one is a saved preset, not what is playing.
        sound.apply([99], at: AmpMemoryMap.savedSound(PresetSlot.all[0]))

        #expect(sound[AmpPanel.gain] == 42)
        #expect(sound[Pedal.reverb.switchParameter] == 1)
        #expect(sound.bytes(of: .name).allSatisfy { $0 == 0 })
    }

    @Test func bassHasItsOwnPedalsAndKnobs() {

        #expect(Pedal.board(for: .guitar).map { $0.name(in: .guitar) } == ["Booster", "Mod", "FX", "Delay", "Delay 2", "Reverb", "EQ", "EQ 2", "Noise"])
        #expect(Pedal.board(for: .bass).map { $0.name(in: .bass) } == ["Comp", "Drive", "Mod", "FX", "Delay", "Delay 2", "Reverb", "EQ", "EQ 2", "Noise"])

        #expect(AmpPanel.knobs(for: .bass).map(\.name).contains("Low Mid"))
        #expect(!AmpPanel.knobs(for: .guitar).map(\.name).contains("Low Mid"))
        #expect(AmpPanel.lowMidFrequency.text(for: 14) == "500 Hz")
    }

    /// The names we read from a real amp agree with these: "MODERN BASIC" is a 7, "METAL RIFF" a 4.
    @Test func theAmpTypeGivesAwayTheMode() {
        for mode in InstrumentMode.allCases {
            for type in AmpPanel.types(for: mode) {
                var sound = Sound()
                sound[AmpPanel.type] = type.value
                #expect(sound.mode == mode)
            }
        }
    }

    @Test func everyParameterWritesToThePlayingSound() {
        for pedal in Pedal.allCases {
            let parameters = pedal.knobs(in: Sound()) + [pedal.switchParameter, pedal.typeParameter, pedal.positionParameter].compactMap { $0 }
            #expect(parameters.allSatisfy { $0.address < AmpMemoryMap.savedMemories.lowerBound })
        }
    }
}

struct SoundOnTheAmpTests {

    @Test func readsAndChangesTheSound() async throws {

        let amp = SimulatedAmp()
        let client = KatanaClient(transport: amp, timing: KatanaClientTests.fast)
        try await client.connect()

        await client.set(AmpPanel.gain, to: 77)
        await client.set(Pedal.delay1.knobs(in: Sound())[0], to: 640)
        try await Task.sleep(for: .milliseconds(100))

        let sound = try await client.activeSound()
        #expect(sound.name == SimulatedAmp.samplePresetNames[0])
        #expect(sound[AmpPanel.gain] == 77)
        #expect(sound[Pedal.delay1.knobs(in: Sound())[0]] == 640)
    }

    /// Dragging a knob from one end to the other should not flood the amp, but the last position has to arrive.
    @Test func aKnobInMotionOnlySendsWhatTheAmpCanTake() async throws {

        let amp = SimulatedAmp()
        let client = KatanaClient(transport: amp, timing: KatanaClientTests.fast)
        try await client.connect()

        for value in 0...100 {
            await client.set(AmpPanel.gain, to: value)
        }
        try await Task.sleep(for: .milliseconds(150))

        let sent = amp.receivedMessages.filter {
            if case .data(AmpPanel.gain.address, _) = $0 { true } else { false }
        }
        #expect(sent.count < 20)
        #expect(sent.last == .data(address: AmpPanel.gain.address, bytes: [100]))
    }

    @Test func pendingChangesDontLeakIntoTheNextPreset() async throws {

        let amp = SimulatedAmp()
        let client = KatanaClient(transport: amp, timing: KatanaClientTests.fast)
        try await client.connect()
        let untouched = try await {
            try await client.load(PresetSlot.all[1])
            return try await client.activeSound()
        }()
        try await client.load(PresetSlot.all[0])

        await client.set(AmpPanel.gain, to: 1)
        await client.set(AmpPanel.bass, to: 1)
        await client.set(AmpPanel.treble, to: 1)
        try await client.load(PresetSlot.all[1])
        try await Task.sleep(for: .milliseconds(100))

        #expect(try await client.activeSound() == untouched)
    }

    /// These bytes came from a real amp, and the BOSS app was showing the values next to them.
    @Test func readsTheParametricEQLikeTheBossApp() throws {

        var sound = Sound()
        sound.apply([0x00, 0x14, 0x0D, 0x01, 0x14, 0x17, 0x01, 0x14, 0x14, 0x0E, 0x14], at: AmpAddress(0x20, 0x03, 0x10, 0x00))
        let shown = Dictionary(uniqueKeysWithValues: Pedal.eq2.knobs(in: sound).map { ($0.name, $0.text(for: sound[$0])) })

        #expect(shown["Low Cut"] == "Flat")
        #expect(shown["Low"] == "0")
        #expect(shown["Low Mid"] == "0")
        #expect(shown["LM Freq"] == "400 Hz")
        #expect(shown["LM Q"] == "1")
        #expect(shown["High Cut"] == "Flat")

        //the knob we saw moving.
        let high = try #require(Pedal.eq2.knobs(in: sound).first { $0.name == "High" })
        #expect(high.address == AmpAddress(0x20, 0x03, 0x10, 0x08))
    }

    @Test func theGraphicEQMovesInHalves() {
        var sound = Sound()
        sound[Pedal.eq1.typeParameter!] = 1
        let band = Pedal.eq1.knobs(in: sound)[0]
        #expect([0, 23, 24, 25, 48].map(band.text) == ["-12", "-0.5", "0", "+0.5", "+12"])
    }

    /// Seen on the real amp while the BOSS app was choosing them.
    @Test func theDrivesHaveTheNamesOfTheBossApp() {

        let bass = Dictionary(uniqueKeysWithValues: Pedal.booster.types(for: .bass).map { ($0.value, $0.name) })
        #expect(bass[23] == "Blues OD")
        #expect(bass[28] == "Booster")
        #expect(bass.keys.sorted() == Array(23...35))
        #expect(Pedal.booster.types(for: .guitar).map(\.value) == Array(0...22))
    }
}
