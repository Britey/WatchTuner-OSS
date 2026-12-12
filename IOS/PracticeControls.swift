import Foundation

enum TuningDirection: String {
    case flat = "Flat"
    case inTune = "In tune"
    case sharp = "Sharp"

    init(cents: Double) {
        self = abs(cents) < 5 ? .inTune : cents < 0 ? .flat : .sharp
    }

    static func description(cents: Double) -> String {
        let direction = Self(cents: cents).rawValue
        return String(format: "%@, %+.1f cents", direction, cents)
    }
}

enum GuitarString: Int, CaseIterable {
    case lowE = 40, a = 45, d = 50, g = 55, b = 59, highE = 64

    var label: String {
        switch self {
        case .lowE: "6 · E2"
        case .a: "5 · A2"
        case .d: "4 · D3"
        case .g: "3 · G3"
        case .b: "2 · B3"
        case .highE: "1 · E4"
        }
    }
}

/// Keep the detected note visible even when the player locks a string.
struct TunerMeasurement {
    let detected: MusicalNote
    let hz: Double
    let referenceHz: Double
    let cents: Double

    init?(hz: Double, target: GuitarString?, a4Hz: Int = ConcertPitch.standard) {
        guard let note = MusicalNote(frequency: hz, a4Hz: Double(a4Hz)) else { return nil }
        detected = note
        self.hz = hz
        referenceHz = target.map { MusicalNote.frequency(midi: $0.rawValue, a4Hz: Double(a4Hz)) } ?? note.referenceHz
        cents = target == nil ? note.cents : 1200 * log2(hz / referenceHz)
    }

    var warning: String? {
        guard abs(cents) > 50 else { return nil }
        if abs(abs(cents) - 1200) <= 50 { return "Check the octave" }
        return "Outside meter range"
    }
}

/// Average up to four intervals. A new sequence starts on the first tap
/// after a pause, allowing the full two seconds between taps at 30 BPM.
struct TapTempo {
    static let timeout: Duration = .seconds(3)
    private var taps: [ContinuousClock.Instant] = []
    var lastTap: ContinuousClock.Instant? { taps.last }
    var waitingForSecondTap: Bool { taps.count == 1 }

    mutating func tap(at now: ContinuousClock.Instant = .now) -> Int? {
        if let lastTap, now <= lastTap || now - lastTap >= Self.timeout {
            reset()
        }
        taps.append(now)
        if taps.count > 5 { taps.removeFirst() }
        guard taps.count > 1 else { return nil }
        let seconds = (now - taps[0]) / .seconds(1)
        let bpm = 60 * Double(taps.count - 1) / seconds
        return Int(min(240, max(30, bpm.rounded())))
    }

    mutating func reset() { taps.removeAll(keepingCapacity: true) }
}

/// Only visible changes are published. The audio thread owns the beat clock.
struct BeatDisplay: Equatable {
    var beatsPerBar = 4
    var index: Int?
    var flashing = false

    init(beatsPerBar: Int = 4) { self.beatsPerBar = beatsPerBar }

    init(snapshot: UInt64, elapsed: Duration) {
        beatsPerBar = Int((snapshot >> 8) & 255)
        index = Int(snapshot & 255) - 1
        flashing = elapsed < .milliseconds(120)
    }
}
