import Foundation

@main
struct IOSPitchHistorySmoke {
    static func main() {
        let history = PitchHistory(a4Hz: 440, target: nil)
        let a = PitchReading.pitch(hz: 440, confidence: 1)
        history.append(a, at: 0)
        history.append(a, at: 0.1)
        precondition(history.points.map(\.continuesLine) == [false, true])
        for gap in [PitchReading.silence, .unclear, .clipped, .pitch(hz: .nan, confidence: 1)] {
            history.append(gap, at: history.endTime + 0.1)
            history.append(a, at: history.endTime + 0.1)
            precondition(history.points.last?.continuesLine == false)
        }
        history.append(a, at: history.endTime + 1)
        precondition(history.points.last?.continuesLine == false)
        history.append(.pitch(hz: 452.8, confidence: 1), at: history.endTime + 0.1)
        history.append(.pitch(hz: 453.0, confidence: 1), at: history.endTime + 0.1)
        let boundary = history.points.suffix(2)
        precondition(boundary.first!.cents > 49 && boundary.last!.cents < -49)
        precondition(!boundary.last!.continuesLine)
        precondition(PitchHistory.duration == 10)
        history.append(.silence, at: history.endTime + 9.9)
        precondition(!history.points.isEmpty)
        history.append(.silence, at: history.endTime + 0.2)
        precondition(history.points.isEmpty)

        for index in 0...PitchHistory.capacity {
            history.append(a, at: 20 + Double(index) / 100)
        }
        precondition(history.points.count == PitchHistory.capacity)
        precondition(history.points.first?.time == 20.01 && history.points.last?.time == 25)
        history.append(a, at: 1)
        precondition(history.points.count == 1 && !history.points[0].continuesLine)
        history.clear()
        precondition(history.points.isEmpty && history.endTime == 0)

        let guitar = PitchHistory(a4Hz: 432, target: .a)
        let openA = PitchReading.pitch(hz: 108, confidence: 1)
        guitar.append(openA, at: 0)
        guitar.append(a, at: 0.1)
        guitar.append(openA, at: 0.2)
        precondition(guitar.points.map(\.cents) == [0, 0])
        precondition(!guitar.points.last!.continuesLine)
        print("PASS: pitch history gaps, note boundaries, expiry, ring order, reset and adjusted guitar reference")
    }
}
