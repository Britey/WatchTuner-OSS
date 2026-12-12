import Foundation

enum ConcertPitch {
    static let key = "concertPitchHz"
    static let range = 415...466
    static let standard = 440

    static func validated(_ stored: Int) -> Int {
        range.contains(stored) ? stored : standard
    }
}

public struct MusicalNote: Equatable, Sendable {
    public let midi: Int
    public let referenceHz: Double
    public let cents: Double
    static let pitchClasses = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    public var name: String {
        return "\(Self.pitchClasses[((midi % 12) + 12) % 12])\(Int(floor(Double(midi) / 12)) - 1)"
    }
    static func frequency(midi: Int, a4Hz: Double = 440) -> Double {
        a4Hz * pow(2, (Double(midi) - 69) / 12)
    }

    public init?(frequency: Double) {
        self.init(frequency: frequency, a4Hz: 440)
    }

    public init?(frequency: Double, a4Hz: Double) {
        guard frequency.isFinite, (1...100_000).contains(frequency),
              a4Hz.isFinite, (415...466).contains(a4Hz) else { return nil }
        let position = 69 + 12 * log2(frequency / a4Hz)
        midi = Int(position.rounded())
        referenceHz = Self.frequency(midi: midi, a4Hz: a4Hz)
        cents = 1200 * log2(frequency / referenceHz)
    }
}
