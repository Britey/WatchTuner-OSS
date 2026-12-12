import Foundation

/// A session-only trace of displayed deviations. Updated with the tuner reading
/// on the main actor. The ring also bounds memory if frames arrive in a burst.
final class PitchHistory {
    struct Point {
        let time: TimeInterval
        let midi: Int
        let cents: Double
        let continuesLine: Bool
    }

    static let duration: TimeInterval = 10
    static let capacity = 500
    private let a4Hz: Int
    private let target: GuitarString?
    private var ring = [Point?](repeating: nil, count: capacity)
    private var first = 0
    private var count = 0
    private var previous: Point?
    private(set) var endTime: TimeInterval = 0

    init(a4Hz: Int, target: GuitarString?) {
        self.a4Hz = a4Hz
        self.target = target
    }

    var points: [Point] {
        (0..<count).compactMap { ring[(first + $0) % Self.capacity] }
    }

    func clear() {
        while count > 0 { discardOldest() }
        previous = nil
        endTime = 0
    }

    private func discardOldest() {
        ring[first] = nil
        first = (first + 1) % Self.capacity
        count -= 1
    }

    func append(_ reading: PitchReading, at time: TimeInterval) {
        guard time.isFinite, time >= 0 else { clear(); return }
        if time < endTime { clear() }
        endTime = time
        while let oldest = ring[first], time - oldest.time > Self.duration {
            discardOldest()
        }
        guard case let .pitch(hz, _) = reading,
              let value = TunerMeasurement(hz: hz, target: target, a4Hz: a4Hz),
              value.warning == nil else {
            previous = nil
            return
        }
        let midi = value.detected.midi
        // A new note can wrap from +50 to -50 cents without a pitch jump.
        let continues = previous.map { $0.midi == midi && time - $0.time <= 0.4 } ?? false
        let point = Point(time: time, midi: midi, cents: value.cents, continuesLine: continues)
        if count == Self.capacity { discardOldest() }
        ring[(first + count) % Self.capacity] = point
        count += 1
        previous = point
    }
}
