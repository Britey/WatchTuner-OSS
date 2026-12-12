import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var audio = IOSAudioController()
    @AppStorage(ConcertPitch.key) private var storedA4 = ConcertPitch.standard
    private var a4Hz: Int { ConcertPitch.validated(storedA4) }
    @State private var settingsPresented = false
    @State private var guitarTarget: GuitarString?
    @State private var tonePitchClass: Int?
    @State private var toneOctave = 4
    @State private var frequencyDraft: String?
    @State private var favoritesPresented = false
    @State private var tapTempo = TapTempo()
    @State private var frequencyError: String?
    @FocusState private var frequencyFocused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var readingSize = 76.0
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Picker("Mode", selection: $audio.mode) {
                        ForEach(IOSAudioController.Mode.allCases, id: \.self) { mode in
                            Text(mode == .metronome ? "Metronome" : mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("mode-picker")

                    switch audio.mode {
                    case .tuner: tuner
                    case .tone: toneGenerator
                    case .metronome: metronome
                    }

                    audioStatus
                }
                .frame(maxWidth: 620)
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Watch Tuner")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { settingsPresented = true }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("profile-settings")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Apply") { _ = applyFrequency() }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { transport }
            .sheet(isPresented: $settingsPresented) { settings }
        }
        .onChange(of: audio.mode) {
            frequencyDraft = nil
            frequencyError = nil
            frequencyFocused = false
            tapTempo.reset()
            audio.changeMode()
        }
        .onChange(of: audio.profile) { guitarTarget = nil }
        .onChange(of: guitarTarget) { resetHistoryReference() }
        .onChange(of: a4Hz) {
            resetHistoryReference()
            if let tonePitchClass {
                selectNote(tonePitchClass)
            }
        }
        .onChange(of: audio.frequency) { audio.updateFrequency() }
        .onChange(of: frequencyFocused) {
            if !frequencyFocused && audio.mode == .tone && frequencyDraft != nil { _ = applyFrequency() }
        }
        .onChange(of: audio.bpm) { audio.updateMetronome() }
        .onChange(of: audio.beatsPerBar) { audio.updateMetronome() }
        .onChange(of: audio.accentFirstBeat) { audio.updateMetronome() }
        .onAppear { updateActivity() }
        .onChange(of: scenePhase) { updateActivity() }
    }

    private var tuner: some View {
        VStack(spacing: 20) {
            HStack {
                Label(audio.profile.rawValue, systemImage: "waveform")
                    .font(.headline)
                    .accessibilityIdentifier("current-profile")
                Spacer()
                Button("Change") { settingsPresented = true }
                    .font(.subheadline)
            }

            if audio.profile == .guitar {
                Menu {
                    Button("Auto") { guitarTarget = nil }
                    ForEach(GuitarString.allCases, id: \.self) { string in
                        Button("String \(string.label)") { guitarTarget = string }
                    }
                } label: {
                    Label(guitarTarget.map { "String \($0.label)" } ?? "String · Auto",
                          systemImage: "guitars")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("guitar-target")
                .accessibilityHint("Choose a standard guitar string or follow the nearest note.")
            }

            VStack(spacing: 8) {
                if let note = measurement {
                    Text(note.detected.name)
                        .font(.system(size: readingSize, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .foregroundStyle(.mint)
                    Text(String(format: "%.1f Hz", note.hz))
                        .font(.title2.monospacedDigit())
                    Text(String(format: "Reference %.2f Hz", note.referenceHz))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: audio.running ? "waveform" : "mic")
                        .font(.largeTitle)
                        .foregroundStyle(.mint)
                    Text(signalLabel)
                        .font(.title3.weight(.medium))
                        .multilineTextAlignment(.center)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 180)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tuner reading")
            .accessibilityValue(pitchAccessibilityValue)
            .accessibilityIdentifier("tuner-reading")

            if audio.microphonePermissionDenied && !audio.starting && !audio.running {
                Button("Open microphone settings") { audio.openSettings() }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("microphone-settings")
            } else {
                if let warning = measurement?.warning {
                    Label(warning, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                        .accessibilityHidden(true)
                } else {
                    IOSCentsMeter(cents: measurement?.cents)
                }
            }
            if let note = measurement {
                Text(TuningDirection.description(cents: note.cents))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(TuningDirection(cents: note.cents) == .inTune ? Color.mint : .primary)
                    .accessibilityHidden(true)
            }
            Text("A4 = \(a4Hz) Hz")
                .accessibilityIdentifier("tuner-reference")
                .font(.caption)
                .foregroundStyle(.secondary)
            Toggle("Pitch history", isOn: Binding(
                get: { audio.history != nil },
                set: { audio.setHistory($0, a4Hz: a4Hz, target: guitarTarget) }
            ))
            .accessibilityIdentifier("pitch-history")
            .accessibilityHint("Show the last ten seconds of tuning. Stopping clears the trace.")
            if let history = audio.history {
                PitchHistoryView(points: history.points, endTime: history.endTime)
            }
        }
        .padding(24)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 24))
        .followedByGuidance(audio.profile.guidance)
    }

    private func resetHistoryReference() {
        if audio.history != nil { audio.setHistory(true, a4Hz: a4Hz, target: guitarTarget) }
    }

    private var measurement: TunerMeasurement? {
        guard audio.running, case let .pitch(hz, _) = audio.reading else { return nil }
        return TunerMeasurement(hz: hz, target: guitarTarget, a4Hz: a4Hz)
    }

    private var pitchAccessibilityValue: String {
        let target = guitarTarget.map { "Target string \($0.label), " } ?? ""
        guard let note = measurement else { return target + signalLabel }
        let reading = String(format: "%@, %.1f hertz, %@, reference %.2f hertz",
                             note.detected.name, note.hz, TuningDirection.description(cents: note.cents),
                             note.referenceHz)
        return target + reading + (note.warning.map { ", " + $0 } ?? "")
    }

    private var signalLabel: String {
        if audio.starting { return "Preparing microphone…" }
        guard audio.running else {
            if audio.microphonePermissionDenied { return "Microphone access is off" }
            return audio.status
        }
        switch audio.reading {
        case .silence: return "Listening for a signal"
        case .unclear: return "No clear pitch"
        case .clipped: return "Input overload — move farther away"
        case .pitch: return "Listening"
        }
    }

    private var toneGenerator: some View {
        VStack(alignment: .leading, spacing: 24) {
            Label("Tone generator", systemImage: "waveform.path")
                .font(.headline)

            VStack(alignment: .leading, spacing: 8) {
                Text("Frequency").font(.subheadline).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    TextField("Frequency", text: frequencyText)
                        .font(.system(.largeTitle, design: .rounded, weight: .semibold).monospacedDigit())
                        .keyboardType(.decimalPad)
                        .focused($frequencyFocused)
                        .submitLabel(.done)
                        .onSubmit { _ = applyFrequency() }
                        .accessibilityLabel("Tone frequency in hertz")
                        .accessibilityIdentifier("frequency-input")
                    Text("Hz").font(.title2).foregroundStyle(.secondary)
                    if frequencyFocused {
                        Button("Clear frequency", systemImage: "xmark.circle.fill") {
                            frequencyDraft = ""
                            frequencyError = nil
                        }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("clear-frequency")
                    }
                }
                if frequencyFocused {
                    Button("Apply frequency") { _ = applyFrequency() }
                        .accessibilityIdentifier("apply-frequency")
                }
                if let frequencyError {
                    Text(frequencyError).font(.caption).foregroundStyle(.orange)
                        .accessibilityIdentifier("frequency-error")
                }
            }

            HStack {
                Menu {
                    ForEach(MusicalNote.pitchClasses.indices, id: \.self) { index in
                        Button("\(MusicalNote.pitchClasses[index])\(toneOctave)") {
                            selectNote(index)
                        }
                    }
                } label: {
                    Label(tonePitchClass.map { "\(MusicalNote.pitchClasses[$0])\(toneOctave)" } ?? "Choose note",
                          systemImage: "music.note")
                }
                .accessibilityIdentifier("tone-note")
                Spacer()
                Picker("Octave", selection: $toneOctave) {
                    ForEach(ToneNote.octaves, id: \.self) { Text("Octave \($0)").tag($0) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("tone-octave")
                .onChange(of: toneOctave) {
                    if let tonePitchClass { selectNote(tonePitchClass) }
                }
            }
            .buttonStyle(.bordered)

            VStack(spacing: 6) {
                Slider(value: logarithmicFrequency, in: log2(20)...log2(8000))
                    .accessibilityLabel("Tone frequency")
                    .accessibilityValue("\(ToneFrequencyInput.text(for: audio.frequency)) hertz")
                    .accessibilityIdentifier("frequency-slider")
                HStack {
                    Text("20 Hz")
                    Spacer()
                    Text("8,000 Hz")
                }.font(.caption).foregroundStyle(.secondary)
            }
            Stepper("Adjust by 1 Hz", value: toneFrequency, in: 20...8000, step: 1)
                .accessibilityValue("\(ToneFrequencyInput.text(for: audio.frequency)) hertz")
                .accessibilityIdentifier("frequency-stepper")

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { frequencyPresets }
                VStack(alignment: .leading, spacing: 10) { frequencyPresets }
            }

            Text(audio.toneExternalOutput
                 ? "Audibility depends on your connected audio device."
                 : "Low tones may be weak on the \(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone") speaker. Try headphones or an external speaker.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 24))
    }

    private var frequencyPresets: some View {
        ForEach([220.0, 440, 880, 1000], id: \.self) { hz in
            Button("\(Int(hz)) Hz") { setFrequency(hz) }
                .buttonStyle(.bordered)
                .frame(minHeight: 44)
                .accessibilityIdentifier("preset-\(Int(hz))")
        }
    }

    private var toneFrequency: Binding<Double> {
        Binding(get: { audio.frequency }, set: { setFrequency($0) })
    }

    private var logarithmicFrequency: Binding<Double> {
        Binding(get: { log2(audio.frequency) }, set: { setFrequency(pow(2, $0).rounded()) })
    }

    // A nil draft displays the committed value. Applying or choosing a preset
    // consumes the draft before dismissing the keyboard, so blur cannot reapply it.
    private var frequencyText: Binding<String> {
        Binding(get: { frequencyDraft ?? ToneFrequencyInput.text(for: audio.frequency) },
                set: { text in
                    // TextField can echo its display value when focus changes.
                    // Only a real edit starts a draft, even for a named tone.
                    guard frequencyDraft != nil || text != ToneFrequencyInput.text(for: audio.frequency) else { return }
                    frequencyDraft = text
                    frequencyError = nil
                })
    }

    private func selectNote(_ index: Int) {
        setFrequency(ToneNote.frequency(pitchClass: index, octave: toneOctave, a4Hz: a4Hz), pitchClass: index)
    }

    private func setFrequency(_ value: Double, pitchClass: Int? = nil) {
        tonePitchClass = pitchClass
        frequencyDraft = nil
        frequencyError = nil
        audio.frequency = min(8000, max(20, value))
        frequencyFocused = false
    }

    @discardableResult private func applyFrequency() -> Bool {
        guard let draft = frequencyDraft else {
            frequencyFocused = false
            return true
        }
        guard let value = ToneFrequencyInput.frequency(from: draft) else {
            frequencyError = ToneOutputPolicy.frequencyGuidance
            return false
        }
        setFrequency(value)
        return true
    }

    private var manualTempo: Binding<Double> {
        Binding(get: { audio.bpm }, set: { bpm in
            tapTempo.reset()
            audio.bpm = bpm
        })
    }

    private var metronome: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Label("Metronome", systemImage: "metronome").font(.headline)
                Spacer()
                Button("Favorites", systemImage: "star") { favoritesPresented = true }
                    .accessibilityIdentifier("favorites")
                    .disabled(audio.running || audio.starting)
                    .accessibilityHint("Stop the metronome to save and recall favorites.")
            }
            .sheet(isPresented: $favoritesPresented) {
                MetronomeFavorites(bpm: Int(audio.bpm), beats: audio.beatsPerBar,
                                   accent: audio.accentFirstBeat) { favorite in
                    guard audio.mode == .metronome, !audio.starting, !audio.running else { return }
                    tapTempo.reset()
                    audio.bpm = Double(favorite.bpm)
                    audio.beatsPerBar = favorite.beatsPerBar
                    audio.accentFirstBeat = favorite.accent
                }
            }
            VStack(spacing: 4) {
                Text("\(Int(audio.bpm))")
                    .font(.system(size: readingSize, weight: .semibold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(.mint)
                Text("beats per minute").font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tempo")
            .accessibilityValue("\(Int(audio.bpm)) beats per minute")
            .accessibilityIdentifier("bpm-value")

            Button {
                if let bpm = tapTempo.tap() { audio.bpm = Double(bpm) }
            } label: {
                Label(tapTempo.waitingForSecondTap ? "Tap again" : "Tap tempo", systemImage: "hand.tap")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("tap-tempo")
            .accessibilityHint("Tap at least twice to set the tempo.")
            .task(id: tapTempo.lastTap) {
                guard let last = tapTempo.lastTap else { return }
                try? await Task.sleep(until: last + TapTempo.timeout, clock: .continuous)
                if !Task.isCancelled && last == tapTempo.lastTap { tapTempo.reset() }
            }

            Slider(value: manualTempo, in: 30...240, step: 1)
                .accessibilityLabel("Tempo")
                .accessibilityValue("\(Int(audio.bpm)) beats per minute")
            Stepper("Adjust by 1 BPM", value: manualTempo, in: 30...240, step: 1)
                .accessibilityIdentifier("tempo-stepper")
            Divider()
            Stepper(value: $audio.beatsPerBar, in: 1...8) {
                LabeledContent("Beats per bar", value: "\(audio.beatsPerBar)")
            }
            .accessibilityIdentifier("bar-stepper")
            Toggle("Accent first beat", isOn: $audio.accentFirstBeat)
                .accessibilityIdentifier("accent-toggle")

            HStack(spacing: 12) {
                ForEach(0..<audio.beat.beatsPerBar, id: \.self) { beat in
                    Circle()
                        .fill(beatColor(beat))
                        .frame(maxWidth: 28)
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            Text("\(beat + 1)")
                                .font(.caption2.bold())
                                .foregroundStyle(audio.beat.index == beat && audio.beat.flashing ? .black : .secondary)
                        }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 36)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Beat")
            .accessibilityValue(audio.beat.index.map { "\($0 + 1) of \(audio.beat.beatsPerBar)" } ?? "Ready")
            .accessibilityIdentifier("beat-value")
        }
        .padding(24)
        .background(cardBackground, in: RoundedRectangle(cornerRadius: 24))
    }

    private func beatColor(_ beat: Int) -> Color {
        guard audio.beat.index == beat, audio.beat.flashing else { return .secondary.opacity(0.2) }
        return beat == 0 && audio.accentFirstBeat ? .orange : .mint
    }

    private var audioStatus: some View {
        VStack(spacing: 10) {
            if audio.mode != .tuner || audio.running {
                Text(audio.status)
                    .font(.subheadline)
                    .accessibilityIdentifier("audio-status")
            }
            if !audio.route.isEmpty {
                Label(audio.route, systemImage: audio.mode == .tuner ? "mic" : "speaker.wave.2")
                    .font(.caption)
            }
            if audio.mode == .tuner && !audio.running && !audio.starting {
                Text("The tuner uses your microphone to measure one voice or instrument at a time.")
                    .font(.footnote)
            }
        }
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    private var transport: some View {
        Button {
            if audio.running || audio.starting {
                audio.stop()
            } else {
                if audio.mode == .tone && !applyFrequency() { return }
                frequencyFocused = false
                audio.start()
            }
        } label: {
            Label(transportTitle, systemImage: audio.running || audio.starting ? "stop.fill" : audio.mode == .tuner ? "mic.fill" : "play.fill")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 42)
        }
        .buttonStyle(.borderedProminent)
        .tint(audio.running || audio.starting ? .red : .mint)
        .foregroundStyle(audio.running || audio.starting ? .white : .black)
        .disabled(!audio.mediaServicesAvailable)
        .accessibilityIdentifier("audio-toggle")
        .frame(maxWidth: 620)
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var transportTitle: String {
        if audio.starting { return "Cancel" }
        if audio.running { return "Stop" }
        return audio.startTitle
    }

    private var settings: some View {
        NavigationStack {
            Form {
                Section("Tuner profile") {
                    ForEach(TunerProfile.allCases, id: \.self) { profile in
                        Button { audio.selectProfile(profile) } label: {
                            HStack {
                                Text(profile.rawValue).foregroundStyle(.primary)
                                Spacer()
                                if audio.profile == profile { Image(systemName: "checkmark") }
                            }
                        }
                        .accessibilityIdentifier("profile-\(profile.rawValue)")
                        .accessibilityAddTraits(audio.profile == profile ? .isSelected : [])
                    }
                    Text(audio.profile.guidance).font(.footnote).foregroundStyle(.secondary)
                }
                Section("Reference") {
                    Stepper("A4 = \(a4Hz) Hz", value: Binding(get: { a4Hz }, set: { storedA4 = $0 }),
                            in: ConcertPitch.range)
                        .accessibilityIdentifier("concert-pitch")
                    HStack {
                        ForEach([432, 440, 442], id: \.self) { value in
                            Button("\(value) Hz") { storedA4 = value }
                                .buttonStyle(.bordered)
                                .accessibilityIdentifier("reference-\(value)")
                        }
                    }
                    Text("Concert pitch sets the tuning reference and named tones. Fixed Hz stays unchanged. This device remembers your reference and profile.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("About") {
                    LabeledContent("Version", value: appVersion)
                    Text("Audio stops when this app moves into the background.")
                        .font(.footnote).foregroundStyle(.secondary)
                    NavigationLink("Open-source licenses") {
                        ScrollView {
                            Text(PitchAlgorithm.licenseNotice)
                                .font(.footnote)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(20)
                        }
                        .navigationTitle("Licenses")
                        .navigationBarTitleDisplayMode(.inline)
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { settingsPresented = false }
                        .accessibilityIdentifier("profiles-done")
                }
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }

    private var cardBackground: Color { Color(uiColor: .secondarySystemGroupedBackground) }

    private func updateActivity() {
        switch scenePhase {
        case .active: audio.sceneChanged(.active)
        case .inactive: audio.sceneChanged(.inactive)
        case .background: audio.sceneChanged(.background)
        @unknown default: audio.sceneChanged(.background)
        }
    }
}

private struct IOSCentsMeter: View {
    let cents: Double?

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.secondary.opacity(0.2))
                    Rectangle().fill(.mint.opacity(0.3))
                        .frame(width: geometry.size.width * 0.1)
                        .offset(x: geometry.size.width * 0.45)
                    Rectangle().fill(.mint).frame(width: 2)
                        .offset(x: geometry.size.width / 2 - 1)
                    if let cents {
                        Circle()
                            .fill(TuningDirection(cents: cents) == .inTune ? Color.mint : .orange)
                            .frame(width: 16, height: 16)
                            .offset(x: (min(50, max(-50, cents)) + 50) / 100 * (geometry.size.width - 16))
                    }
                }
            }
            .frame(height: 16)
            HStack {
                Text("♭ −50")
                Spacer()
                Text("0")
                Spacer()
                Text("+50 ♯")
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        // The reading above already announces direction and cents together.
        .accessibilityHidden(true)
    }
}

private extension View {
    func followedByGuidance(_ guidance: String) -> some View {
        VStack(spacing: 16) {
            self
            Text(guidance)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 8)
        }
    }
}
