import SwiftUI
import WatchKit

@main struct WatchTunerApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @StateObject private var audio = AudioController()
    @AppStorage(ConcertPitch.key) private var storedA4 = ConcertPitch.standard
    private var a4Hz: Int { ConcertPitch.validated(storedA4) }
    @State private var settingsPresented = false
    @State private var licensesVisible = false
    @State private var toneCrownPosition = 0.0
    @State private var toneCrownFilter = ToneCrownFilter()
    @FocusState private var toneFrequencyFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        ScrollView {
            VStack(spacing: audio.mode == .metronome || (narrowWatch && audio.mode == .tuner) ? 0 : 5) {
                HStack(spacing: 4) {
                    ForEach(AudioController.Mode.allCases, id: \.self) { mode in
                        Button(mode.rawValue) { audio.mode = mode }
                            .buttonStyle(.plain)
                            .font(narrowWatch ? .system(size: 13, weight: .medium) : .caption)
                            .frame(maxWidth: .infinity).padding(.vertical, narrowWatch ? 3 : 5)
                            .background(audio.mode == mode ? Color.accentColor.opacity(0.35) : Color.gray.opacity(0.15), in: Capsule())
                            .accessibilityAddTraits(audio.mode == mode ? .isSelected : [])
                            .accessibilityLabel(mode == .metronome ? "Metronome" : mode.rawValue)
                    }
                }
                switch audio.mode {
                case .tuner:
                    ZStack(alignment: .topTrailing) {
                        tuner
                            .contentShape(Rectangle())
                            .onLongPressGesture { settingsPresented = true }
                            .accessibilityAction(named: "Tuner settings") { settingsPresented = true }
                        Button { settingsPresented = true } label: {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(audio.profile.rawValue).font(.system(size: 11, weight: .medium))
                                HStack(spacing: 3) {
                                    Text("Settings")
                                    Image(systemName: "gearshape")
                                }.font(.system(size: 8))
                            }.padding(.horizontal, 5)
                            .frame(width: settingsWidth, height: 32)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .background(.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                        .accessibilityIdentifier("profile-settings")
                        .accessibilityLabel("Tuner settings")
                        .accessibilityValue(audio.profile.rawValue)
                    }
                case .tone: generator
                case .metronome: metronome
                }
                Text(audio.status).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .padding(.top, narrowWatch && audio.mode == .tuner ? 16 : 0)
                    .accessibilityIdentifier("audio-status")
                if !audio.route.isEmpty {
                    Text(audio.route).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
            }.padding(.horizontal, 6)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button(audio.starting ? "Cancel" : audio.running ? "Stop" : "Start") {
                if audio.running || audio.starting { audio.stop() } else { audio.start() }
                if audio.mode == .tone { resetToneCrown(); toneFrequencyFocused = true }
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity, minHeight: 32)
            .frame(maxWidth: 140)
            .accessibilityIdentifier("audio-toggle")
            .background(audio.running ? Color.red.opacity(0.5) : Color.green.opacity(0.4), in: Capsule())
            .padding(.horizontal, 24).padding(.top, 4).padding(.bottom, narrowWatch ? 8 : 12)
            .frame(maxWidth: .infinity)
            .background(.black)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .navigationTitle("Watch Tuner")
        .sheet(isPresented: $settingsPresented) { profileSettings }
        .onChange(of: audio.mode) {
            audio.changeMode()
            resetToneCrown()
            toneFrequencyFocused = audio.mode == .tone
        }
        .onChange(of: audio.frequency) { audio.updateFrequency() }
        .onChange(of: audio.bpm) { audio.updateMetronome() }
        .onChange(of: audio.beatsPerBar) { audio.updateMetronome() }
        .onChange(of: audio.accentFirstBeat) { audio.updateMetronome() }
        .onAppear { updateActivity() }
        .onChange(of: scenePhase) { updateActivity() }
    }
    private func updateActivity() {
        switch scenePhase {
        case .active:
            audio.sceneChanged(.active)
            if audio.mode == .tone { resetToneCrown(); toneFrequencyFocused = true }
        case .inactive: audio.sceneChanged(.inactive)
        case .background: audio.sceneChanged(.background)
        @unknown default: audio.sceneChanged(.background)
        }
    }

    private var profileSettings: some View {
        ScrollView {
            VStack(spacing: 7) {
                Text("Instrument").font(.headline)
                ForEach(TunerProfile.allCases, id: \.self) { profile in
                    Button {
                        audio.selectProfile(profile)
                    } label: {
                        HStack {
                            Text(profile.rawValue)
                            Spacer()
                            if audio.profile == profile { Image(systemName: "checkmark") }
                        }
                    }
                    .accessibilityIdentifier("profile-\(profile.rawValue)")
                    .accessibilityLabel(profile.rawValue)
                    .accessibilityValue(audio.profile == profile ? "Selected" : "Not selected")
                }
                Text("Pitchy")
                    .font(.caption2).foregroundStyle(.secondary)
                    .accessibilityIdentifier("detector-build")
                Text(audio.profile.guidance).font(.caption2).multilineTextAlignment(.center)
                Text("One source at a time. Octave ambiguity remains possible.")
                    .font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Open-source licenses") { licensesVisible.toggle() }
                if licensesVisible {
                    Text(PitchAlgorithm.licenseNotice).font(.caption2)
                }
                // At the end of the scroll range all three rows stay reachable,
                // even after a full-page swipe on a 40 mm display.
                concertPitchSettings
                Button("Done") { settingsPresented = false }
                    .controlSize(.small)
                    .accessibilityIdentifier("profiles-done")
            }.padding(.horizontal, 6)
        }
    }

    private var concertPitchSettings: some View {
        VStack(spacing: 4) {
            Text("Concert pitch").font(.headline)
            HStack(spacing: 2) {
                Button { storedA4 = a4Hz - 1 } label: { adjustmentIcon("minus") }
                    .disabled(a4Hz == ConcertPitch.range.lowerBound)
                    .accessibilityLabel("Decrease A4")
                Text("A4\n\(a4Hz) Hz")
                    .font(.system(size: 14, weight: .medium).monospacedDigit())
                    .multilineTextAlignment(.center)
                    .lineLimit(2).minimumScaleFactor(0.85)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("concert-pitch")
                    .accessibilityValue("\(a4Hz)")
                Button { storedA4 = a4Hz + 1 } label: { adjustmentIcon("plus") }
                    .disabled(a4Hz == ConcertPitch.range.upperBound)
                    .accessibilityLabel("Increase A4")
            }
            .buttonStyle(.plain)
            Button("Reset to 440 Hz") { storedA4 = ConcertPitch.standard }
                .font(.caption)
                .controlSize(.small)
                .accessibilityIdentifier("reset-concert-pitch")
        }
    }

    private var narrowWatch: Bool { WKInterfaceDevice.current().screenBounds.width < 180 }
    private var compactWatch: Bool { WKInterfaceDevice.current().screenBounds.height < 250 }
    private var settingsWidth: CGFloat { narrowWatch ? 68 : 108 }

    private var tuner: some View {
        VStack(spacing: compactWatch ? 0 : 2) {
            if case let .pitch(hz, _) = audio.reading,
               let note = MusicalNote(frequency: hz, a4Hz: Double(a4Hz)) {
                if narrowWatch {
                    compactHeader(note.name, detail: String(format: "%.1f Hz", hz))
                } else {
                    Text(note.name).font(.system(size: compactWatch ? 20 : 26, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading).padding(.leading, 8)
                    (Text(hz, format: .number.precision(.fractionLength(1))) + Text(" Hz")).font(.system(size: compactWatch ? 16 : 18))
                }
                CentsMeter(cents: note.cents)
                if narrowWatch {
                    Text(String(format: "%+.0f ¢ · Ref %.2f Hz", note.cents, note.referenceHz))
                        .font(.system(size: 12).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.85)
                        .accessibilityLabel(String(format: "%+.0f cents, reference %.2f hertz", note.cents, note.referenceHz))
                } else {
                    Text(String(format: "%+.0f cents", note.cents)).font(.system(size: 12))
                    Text(String(format: "Reference %.2f Hz", note.referenceHz)).font(.system(size: 10)).foregroundStyle(.secondary)
                }
            } else {
                if narrowWatch {
                    compactHeader("A4 \(a4Hz)", detail: String(format: "%g–%g Hz", audio.profile.minimumHz, audio.profile.maximumHz))
                } else {
                    Text("—").font(.system(size: compactWatch ? 20 : 26, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading).padding(.leading, 8)
                    Text("— Hz").font(.system(size: compactWatch ? 16 : 18))
                }
                CentsMeter(cents: nil)
                Text(signalLabel).font(.system(size: 12)).lineLimit(1).minimumScaleFactor(0.8)
                if !narrowWatch {
                    Text("A4 = \(a4Hz) Hz • \(audio.profile.minimumHz, specifier: "%g")–\(audio.profile.maximumHz, specifier: "%g") Hz").font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }
        }.accessibilityElement(children: .combine)
            .accessibilityIdentifier("tuner-reading")
            .accessibilityValue({
                if case let .pitch(hz, _) = audio.reading { return String(format: "%.1f Hz", hz) }
                return signalLabel
            }())
    }

    // The settings button is a separate accessibility element in this reserved space.
    private func compactHeader(_ title: String, detail: String) -> some View {
        VStack(spacing: 0) {
            Text(title).font(.system(size: 18, weight: .semibold, design: .rounded))
            Text(detail).font(.system(size: 12).monospacedDigit())
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, minHeight: 38)
        .padding(.trailing, settingsWidth + 2)
    }

    private var signalLabel: String {
        guard audio.running else { return "Tap Start to listen" }
        switch audio.reading {
        case .silence: return "No signal"
        case .unclear: return "No clear pitch"
        case .clipped: return "Input overload — move away"
        case .pitch: return "Listening"
        }
    }
    private var generator: some View {
        VStack(spacing: 5) {
            HStack(spacing: narrowWatch ? 2 : 5) {
                Button { changeToneFrequency(by: -1) } label: {
                    Image(systemName: "minus").font(.system(size: 22, weight: .semibold))
                        .frame(width: 44, height: 44).background(.gray.opacity(0.2), in: Circle())
                }.accessibilityLabel("Decrease frequency")
                (narrowWatch ? Text(verbatim: "\(Int(audio.frequency))\nHz") : Text("\(Int(audio.frequency)) Hz"))
                    .font(.system(size: narrowWatch ? 16 : 18).monospacedDigit())
                    .multilineTextAlignment(.center)
                    .lineLimit(narrowWatch ? 2 : 1).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("frequency-value")
                    .accessibilityLabel("Tone frequency in hertz")
                    .accessibilityValue(String(Int(audio.frequency)))
                    .focusable()
                    .focused($toneFrequencyFocused)
                    .digitalCrownRotation(toneCrownBinding, onChange: { _ in },
                                          onIdle: { resetToneCrown() })
                    .onAppear { resetToneCrown(); toneFrequencyFocused = true }
                    .onTapGesture { resetToneCrown(); toneFrequencyFocused = true }
                Button { changeToneFrequency(by: 1) } label: {
                    Image(systemName: "plus").font(.system(size: 22, weight: .semibold))
                        .frame(width: 44, height: 44).background(.gray.opacity(0.2), in: Circle())
                }.accessibilityLabel("Increase frequency")
            }.buttonStyle(.plain).frame(height: 44)
            HStack {
                ForEach([440.0, 880.0, 1000.0], id: \.self) { hz in
                    Button("\(Int(hz))") { resetToneCrown(); audio.frequency = hz; toneFrequencyFocused = true }.font(.caption2)
                        .accessibilityIdentifier("preset-\(Int(hz))")
                }
            }.buttonStyle(.plain).frame(height: 28)
            Text("Crown: 10 Hz • Buttons: ±1 Hz").font(.system(size: 9)).foregroundStyle(.secondary)
                .padding(.top, narrowWatch ? 10 : 0)
            Text(audio.toneExternalOutput
                 ? "20–8000 Hz. Audibility depends on the connected device."
                 : "20–8000 Hz. " + ToneOutputPolicy.speakerGuidance)
                .font(.system(size: 10)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .accessibilityIdentifier("tone-output-guidance")
        }
        .defaultFocus($toneFrequencyFocused, true, priority: .userInitiated)
    }
    private var toneCrownBinding: Binding<Double> {
        Binding(get: { toneCrownPosition }, set: { position in
            // The unbounded modifier reports a much larger native axis than the
            // old bounded/low-sensitivity control. Normalize before filtering.
            let delta = (position - toneCrownPosition) / 1280
            toneCrownPosition = position
            if let frequency = toneCrownFilter.turn(delta: delta, frequency: audio.frequency,
                                                     at: ProcessInfo.processInfo.systemUptime) {
                audio.frequency = frequency
            }
        })
    }
    // Keep the unbounded native axis intact. Re-centering it introduces a reverse
    // delta when SwiftUI next delivers Crown input.
    private func resetToneCrown() { toneCrownFilter.reset() }
    private func changeToneFrequency(by hz: Double) {
        resetToneCrown()
        audio.frequency = min(8000, max(20, audio.frequency + hz))
        toneFrequencyFocused = true
    }
    private func adjustmentIcon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 22, weight: .semibold))
            .frame(width: 44, height: 44).background(.gray.opacity(0.2), in: Circle())
    }
    private var beatDots: some View {
        HStack(spacing: narrowWatch ? 2 : 5) {
            ForEach(0..<audio.displayedBeatsPerBar, id: \.self) { beat in
                Circle().fill(audio.beatIndex == beat && audio.beatFlash
                              ? (beat == 0 && audio.accentFirstBeat ? Color.orange : Color.green)
                              : Color.gray.opacity(0.35))
                    .frame(width: narrowWatch ? 4 : 12, height: narrowWatch ? 4 : 12)
            }
        }.accessibilityHidden(true)
    }
    private var beatLabel: some View {
        Text(audio.beatIndex.map { "Beat \($0 + 1)" } ?? "Ready")
            .font(.system(size: 10)).accessibilityIdentifier("beat-value")
            .accessibilityLabel(audio.beatIndex.map { "Beat \($0 + 1) of \(audio.displayedBeatsPerBar)" } ?? "Ready")
            .accessibilityValue(String((audio.beatIndex ?? -1) + 1))
    }
    private var metronome: some View {
        VStack(spacing: 0) {
            HStack(spacing: narrowWatch ? 2 : 5) {
                Button { audio.bpm = max(30, audio.bpm - 1) } label: { adjustmentIcon("minus") }
                    .accessibilityLabel("Decrease tempo")
                Text(narrowWatch ? "\(Int(audio.bpm))\nBPM" : "\(Int(audio.bpm)) BPM")
                    .font(.system(size: narrowWatch ? 16 : 18, weight: .medium).monospacedDigit())
                    .multilineTextAlignment(.center)
                    .lineLimit(narrowWatch ? 2 : 1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("bpm-value")
                    .accessibilityValue(String(Int(audio.bpm)))
                    .focusable()
                    .digitalCrownRotation($audio.bpm, from: 30, through: 240, by: 1,
                                          sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: false)
                Button { audio.bpm = min(240, audio.bpm + 1) } label: { adjustmentIcon("plus") }
                    .accessibilityLabel("Increase tempo")
            }.buttonStyle(.plain).frame(height: 44)
            HStack(spacing: narrowWatch ? 2 : 5) {
                Button { audio.beatsPerBar = max(1, audio.beatsPerBar - 1) } label: { adjustmentIcon("minus") }
                    .accessibilityLabel("Fewer beats per bar")
                if narrowWatch {
                    VStack(spacing: 1) {
                        Text(audio.beatsPerBar == 1 ? "1 beat" : "\(audio.beatsPerBar) beats")
                            .font(.system(size: 13, weight: .medium))
                            .accessibilityIdentifier("bar-value")
                            .accessibilityLabel("Beats per bar")
                            .accessibilityValue(String(audio.beatsPerBar))
                        beatDots
                        beatLabel
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, minHeight: 44)
                } else {
                    Text("\(audio.beatsPerBar) beats/bar").font(.caption2)
                        .lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 44)
                        .accessibilityIdentifier("bar-value")
                        .accessibilityValue(String(audio.beatsPerBar))
                }
                Button { audio.beatsPerBar = min(8, audio.beatsPerBar + 1) } label: { adjustmentIcon("plus") }
                    .accessibilityLabel("More beats per bar")
            }.buttonStyle(.plain).frame(height: 44)
            if !narrowWatch {
                HStack(spacing: 5) {
                    beatDots
                    beatLabel
                }.frame(height: 12)
            }
            Toggle("Accent first beat", isOn: $audio.accentFirstBeat).font(.caption2)
                .accessibilityIdentifier("accent-toggle")
            Text("Turn Crown • 30–240 BPM").font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }
}

struct CentsMeter: View {
    let cents: Double?
    var body: some View {
        VStack(spacing: 2) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.gray.opacity(0.3))
                    Rectangle().fill(.secondary).frame(width: 1).offset(x: geometry.size.width / 2)
                    if let cents {
                        Circle().fill(abs(cents) < 5 ? Color.green : Color.orange)
                            .frame(width: 10, height: 10)
                            .offset(x: (max(-50, min(50, cents)) + 50) / 100 * (geometry.size.width - 10))
                    }
                }
            }.frame(height: 10)
            HStack { Text("♭ −50"); Spacer(); Text("0"); Spacer(); Text("+50 ♯") }.font(.system(size: 10))
        }
        .accessibilityLabel(cents.map { String(format: "%+.0f cents from nearest note", $0) } ?? "No pitch")
    }
}
