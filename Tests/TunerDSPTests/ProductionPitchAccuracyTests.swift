import XCTest
@testable import TunerDSP

// Keep the first partial at the specified frequency as string stiffness changes.
func stringSamples(_ hz: Double, gains: [Double], stiffness: Double = 0, rate: Double = 48000,
                   count: Int = 8640, phase: Double = 0.31) -> [Float] {
    var samples = [Float](repeating: 0, count: count)
    for (index, gain) in gains.enumerated() {
        let h = Double(index + 1)
        let partial = hz * h * sqrt((1 + stiffness * h * h) / (1 + stiffness))
        guard partial < 0.49 * rate else { continue }
        let step = 2 * Double.pi * partial / rate
        for i in samples.indices {
            samples[i] += Float(0.12 * gain * sin(step * Double(i) + phase * h))
        }
    }
    return samples
}

final class ProductionPitchAccuracyTests: XCTestCase {
    private func expect(_ hz: Double, _ input: [Float], profile: TunerProfile = .piano,
                        rate: Double = 48000, cents: Double = 5,
                        file: StaticString = #filePath, line: UInt = #line) {
        let algorithm = PitchConfiguration.production(profile: profile).algorithm
        let result = algorithm.analyze(input, sampleRate: rate, profile: profile)
        guard case let .pitch(actual, clarity) = result else {
            return XCTFail("Expected \(hz) Hz at \(rate) Hz, got \(result)", file: file, line: line)
        }
        XCTAssertTrue((0.8...1).contains(clarity), file: file, line: line)
        XCTAssertTrue((profile.minimumHz...profile.maximumHz).contains(actual), file: file, line: line)
        XCTAssertLessThan(abs(1200 * log2(actual / hz)), cents, "\(profile) \(hz) Hz at \(rate) Hz", file: file, line: line)
    }

    func testPianoTracksFirstPartialAcrossRegistersAndWindowSizes() {
        let gains = [1.0, 0.58, 0.36, 0.25, 0.2, 0.15, 0.1]
        for hz in [55.0, 110, 440, 880, 1760, 3520] {
            for count in [8640, 32768] {
                expect(hz, stringSamples(hz, gains: gains, stiffness: 0.0015, count: count), cents: 1)
            }
        }
        expect(27.5, stringSamples(27.48, gains: [1]), cents: 1)
    }

    func testPianoWithVeryWeakFirstPartialAndBeatingStrings() {
        let weak = [0.01, 1, 0.8, 0.52, 0.42, 0.33, 0.27, 0.19, 0.16, 0.12]
        for hz in [27.5, 55, 110, 440] {
            expect(hz, stringSamples(hz, gains: weak, stiffness: 0.0015))
        }
        let gains = [1.0, 0.6, 0.36, 0.23]
        var unison = stringSamples(220, gains: gains, stiffness: 0.0005)
        for (cents, gain, phase) in [(3.25, 0.94, 2.7), (-2.1, 0.73, -1.2)] {
            let note = stringSamples(220 * pow(2, cents / 1200), gains: gains.map { $0 * gain },
                                     stiffness: 0.0005, phase: phase)
            unison = zip(unison, note).map(+)
            expect(220, unison, cents: 10)
        }
    }

    func testWeakRootNeedsMoreThanOneStrayPartial() {
        for hz in [110.0, 246.94165, 440] {
            let weak = stringSamples(hz, gains: [0.04, 1, 0.15, 0.45, 0.08, 0.28])
            expect(hz, weak, profile: .guitar)
            expect(2 * hz, stringSamples(hz, gains: [0, 1, 0, 0.4]), profile: .guitar)
            for gains in [[1.0], [1, 0.4, 0.23, 0.16]] {
                let main = stringSamples(hz, gains: gains)
                for ratio in [1.5, pow(2, 7.0 / 12), pow(2, 5.0 / 12)] {
                    let stray = stringSamples(hz * ratio, gains: [0.1], phase: 0.75)
                    for profile in TunerProfile.allCases {
                        expect(hz, zip(main, stray).map(+), profile: profile)
                    }
                }
            }
        }
    }

    func testShortBassWindowsResistAWeakFourthOrFifth() {
        let main = stringSamples(45, gains: [1, 0.4, 0.26, 0.19], count: 4800)
        for hz in [60.0, 67.5] {
            for phase in [0.0, Double.pi / 2, .pi] {
                let stray = stringSamples(hz, gains: [0.1], count: 4800, phase: phase)
                expect(45, zip(main, stray).map(+))
            }
        }
    }

    func testPartialWindowsKeepTheAcceptedPitch() {
        let tone = stringSamples(440, gains: [1], count: 4320)
        let quiet = [Float](repeating: 0, count: tone.count)
        expect(440, quiet + tone)
        expect(440, tone + quiet)
    }

    func testLowSampleRatesAndQuietSignalsWithDC() {
        for rate in [8000.0, 16000] {
            let count = Int(rate * 0.18)
            for hz in [100.0, 120] {
                let input = stringSamples(hz / 2, gains: [0.1, 1], rate: rate, count: count)
                expect(hz, input, rate: rate)
            }
            let quiet = stringSamples(440, gains: [0.00025], rate: rate, count: count)
            expect(440, quiet.map { $0 + 0.05 }, rate: rate)
        }
    }
}
