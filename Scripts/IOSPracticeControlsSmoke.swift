import Foundation

@main
struct IOSPracticeControlsSmoke {
    static func main() {
        precondition(TuningDirection(cents: -5) == .flat)
        precondition(TuningDirection(cents: -4.99) == .inTune)
        precondition(TuningDirection(cents: 4.99) == .inTune)
        precondition(TuningDirection(cents: 5) == .sharp)

        let adjusted = TunerMeasurement(hz: 108, target: .a, a4Hz: 432)!
        precondition(adjusted.detected.name == "A2" && adjusted.referenceHz == 108 && adjusted.cents == 0)
        precondition(TunerMeasurement(hz: 110, target: .a, a4Hz: 442)!.cents < -5)
        let strings = GuitarString.allCases
        precondition(strings.map(\.rawValue) == [40, 45, 50, 55, 59, 64])
        for string in strings {
            let hz = MusicalNote.frequency(midi: string.rawValue)
            let reading = TunerMeasurement(hz: hz, target: string)!
            precondition(reading.cents == 0 && reading.warning == nil)
            precondition(string.label.hasSuffix(reading.detected.name))
            for offset in [-1200.0, -51, -49, 49, 51, 1200] {
                let shifted = hz * pow(2, offset / 1200)
                let locked = TunerMeasurement(hz: shifted, target: string)!
                let auto = TunerMeasurement(hz: shifted, target: nil)!
                precondition(abs(locked.cents - offset) < 0.001 && locked.detected == auto.detected)
                precondition((locked.warning != nil) == (abs(offset) > 50))
                precondition((locked.warning == "Check the octave") == (abs(offset) == 1200))
                precondition(auto.warning == nil)
            }
        }
        print("PASS: six guitar strings, signed deviations, meter limits and octave warnings")

        let start = ContinuousClock.now
        var tempo = TapTempo()
        precondition(tempo.tap(at: start) == nil && tempo.waitingForSecondTap)
        precondition(tempo.tap(at: start + .seconds(2)) == 30)
        precondition(tempo.tap(at: start + .seconds(5)) == nil)
        precondition(tempo.tap(at: start + .milliseconds(5200)) == 240)
        tempo.reset()
        precondition(tempo.tap(at: start) == nil)
        precondition(tempo.tap(at: start + .milliseconds(440)) == 136)
        precondition(tempo.tap(at: start + .milliseconds(1000)) == 120)
        for time in [1500, 2000, 2500, 3000] {
            _ = tempo.tap(at: start + .milliseconds(time))
        }
        // Four most recent intervals now span 1.75 seconds.
        precondition(tempo.tap(at: start + .milliseconds(3250)) == 137)
        precondition(tempo.tap(at: start + .milliseconds(3250)) == nil)
        precondition(tempo.tap(at: start + .milliseconds(3500)) == 240)

        // The live update follows the same path as a tempo stepper change.
        var clock = MetronomeClock()
        for _ in 0..<6000 { _ = clock.next(sampleRate: 48000, bpm: 120, beatsPerBar: 4) }
        let bpm = tempo.tap(at: start + .milliseconds(3750))!
        var nextBeat: Int?
        for frame in 6000...16000 {
            if clock.next(sampleRate: 48000, bpm: Double(bpm), beatsPerBar: 4) != nil {
                nextBeat = frame
                break
            }
        }
        precondition(abs((nextBeat ?? 0) - 15000) <= 1, "Tempo change reset beat progress")

        let snapshot: UInt64 = (3 << 16) | (8 << 8) | 3
        let visible = BeatDisplay(snapshot: snapshot, elapsed: .zero)
        precondition(visible.index == 2 && visible.beatsPerBar == 8 && visible.flashing)
        precondition(visible == BeatDisplay(snapshot: snapshot, elapsed: .milliseconds(119)))
        let faded = BeatDisplay(snapshot: snapshot, elapsed: .milliseconds(120))
        precondition(!faded.flashing && faded == BeatDisplay(snapshot: snapshot, elapsed: .seconds(1)))
        print("PASS: direction thresholds, tap tempo, live phase, beat display transitions")
    }
}
