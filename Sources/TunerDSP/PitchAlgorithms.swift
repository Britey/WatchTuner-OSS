import Foundation
import Accelerate

public enum PitchAlgorithm: String, CaseIterable, Sendable {
    #if !WATCHTUNER_APP
    // Historical methods remain available to offline tests and comparison tools.
    case current = "Current", noiseAware = "Noise-aware"
    #endif
    case mcleod = "McLeod · Pitchy"
    // Keep existing capture-configuration codes stable; code 2 is retired.
    public var code: UInt64 {
        switch self {
        #if !WATCHTUNER_APP
        case .current: 0
        case .noiseAware: 1
        #endif
        case .mcleod: 3
        }
    }
    public init(code: UInt64) {
        #if !WATCHTUNER_APP
        self = code == 0 ? .current : code == 1 ? .noiseAware : .mcleod
        #else
        self = .mcleod
        #endif
    }
    public static let licenseNotice = """
    Pitchy 4.1.0: Copyright 2018–2021 Ian Johnson.

    MIT License

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
    public func analyze(_ samples: [Float], sampleRate: Double, profile: TunerProfile) -> PitchReading {
        #if !WATCHTUNER_APP
        if self == .current || self == .noiseAware {
            return PitchDetector(profile: profile, noiseAware: self == .noiseAware).analyze(samples, sampleRate: sampleRate)
        }
        #endif
        guard sampleRate.isFinite, (8000...192000).contains(sampleRate), samples.count >= 512 else { return .unclear }
        switch PitchInputLeveling.prepare(Array(samples.suffix(32768))) {
        case .invalid: return .unclear
        case .silence: return .silence
        case .clipped: return .clipped
        case let .ready(samples, _, _):
            return McLeodPitchEstimator.estimate(samples, rate: sampleRate, profile: profile)
        }
    }
}

/// Native bounded adaptation of Pitchy 4.1.0's McLeod method.
/// See THIRD_PARTY_NOTICES. Shared capture, leveling, ranges and display remain
/// identical. Correlation uses scoped vDSP dot products rather than a JS/FFT runtime.
enum McLeodPitchEstimator {
    static func estimate(_ input: [Float], rate: Double, profile: TunerProfile) -> PitchReading {
        let count = input.count
        let maximumLag = min(count / 2 - 2, Int(ceil(rate / (profile.minimumHz * 0.98))))
        guard count >= 256, maximumLag >= 4 else { return .unclear }
        var energy = [Double](repeating: 0, count: count + 1)
        for i in 0..<count { energy[i + 1] = energy[i] + Double(input[i]) * Double(input[i]) }
        var values = [Double](repeating: 0, count: maximumLag + 2)
        input.withUnsafeBufferPointer { buffer in
            for lag in 0..<values.count {
                let length = count - lag
                var correlation: Float = 0
                vDSP_dotpr(buffer.baseAddress!, 1, buffer.baseAddress!.advanced(by: lag), 1,
                           &correlation, vDSP_Length(length))
                let combined = energy[length] + energy[lag + length] - energy[lag]
                values[lag] = combined > 0 ? 2 * Double(correlation) / combined : 0
            }
        }
        // Pitchy key maxima: highest point in each positive lobe following
        // a positive zero crossing; choose first at least 0.9 of the best.
        var maxima: [Int] = [], looking = false, maximum = 0
        for i in 1...maximumLag {
            if values[i - 1] <= 0 && values[i] > 0 { looking = true; maximum = i }
            else if values[i - 1] > 0 && values[i] <= 0 {
                if looking { maxima.append(maximum) }
                looking = false
            } else if looking && values[i] > values[maximum] { maximum = i }
        }
        // A bounded search may end during a lobe. Only use a completed local
        // maximum with both neighbors available, never the boundary slope.
        if looking, maximum < maximumLag { maxima.append(maximum) }
        guard let best = maxima.map({ values[$0] }).max(),
              let first = maxima.first(where: { values[$0] >= 0.9 * best }) else { return .unclear }

        func peak(_ index: Int) -> (hz: Double, clarity: Double) {
            let left = values[index - 1], center = values[index], right = values[index + 1]
            let curvature = left - 2 * center + right
            let delta = abs(curvature) > 1e-12 ? max(-1, min(1, 0.5 * (left - right) / curvature)) : 0
            let interpolated = center - 0.25 * (left - right) * delta
            return (rate / (Double(index) + delta), min(1, max(0, interpolated)))
        }
        func inRange(_ hz: Double) -> Bool {
            hz.isFinite && hz >= profile.minimumHz * 0.999 && hz <= profile.maximumHz * 1.001
                && Double(count) >= 4 * rate / hz
        }

        var selected = peak(first)
        guard inRange(selected.hz), selected.clarity >= 0.8 else { return .unclear }

        // A dominant second harmonic can make half the period qualify first.
        // A fifth alone can also improve the doubled lag, so require two
        // independently resolved odd partials before changing octaves.
        let doubled = 2 * rate / selected.hz
        if selected.clarity <= 0.99, doubled <= Double(maximumLag),
           let index = maxima.first(where: { abs(Double($0) - doubled) <= max(1, 0.03 * doubled) }) {
            let lower = peak(index)
            if inRange(lower.hz), lower.clarity - selected.clarity >= 0.01,
               supportsOctave(input, rate: rate, hz: lower.hz) {
                selected = lower
            }
        }

        var hz = selected.hz
        if profile == .piano, let refined = pianoFrequency(input, rate: rate, anchor: hz), inRange(refined) {
            hz = refined
        }
        return .pitch(hz: min(profile.maximumHz, max(profile.minimumHz, hz)), confidence: selected.clarity)
    }

    private struct Projection {
        let real, imaginary, power: Double
    }

    // One Hann-windowed frequency bin. Rotate both phasors by recurrence so
    // the loop needs neither a transform buffer nor per-sample trig functions.
    private static func project(_ samples: ArraySlice<Float>, rate: Double, hz: Double) -> Projection? {
        let n = samples.count
        guard n >= 2, hz > 0, hz < 0.45 * rate else { return nil }
        let angle = 2 * Double.pi * hz / rate
        let step = 2 * Double.pi / Double(n - 1)
        let c = cos(angle), s = sin(angle), wc = cos(step), ws = sin(step)
        var x = 1.0, y = 0.0, u = 1.0, v = 0.0
        var real = 0.0, imaginary = 0.0, energy = 0.0
        for sample in samples {
            let weighted = Double(sample) * (0.5 - 0.5 * u)
            real += weighted * x
            imaginary -= weighted * y
            energy += weighted * Double(sample)
            (x, y) = (x * c - y * s, x * s + y * c)
            (u, v) = (u * wc - v * ws, u * ws + v * wc)
        }
        guard energy > 0 else { return nil }
        // Normalize to the fraction of windowed energy in a sinusoid at hz.
        let power = 4 * (real * real + imaginary * imaginary) / (Double(n - 1) * energy)
        guard power.isFinite else { return nil }
        return Projection(real: real, imaginary: imaginary, power: power)
    }

    private static func supportsOctave(_ input: [Float], rate: Double, hz: Double) -> Bool {
        // Bound the span in periods to tolerate slight partial stretch.
        let samples = input.suffix(Int(ceil(12 * rate / hz)))
        let side = 2 * rate / Double(samples.count)
        func resolved(_ target: Double) -> Bool {
            guard let center = project(samples, rate: rate, hz: target), center.power >= 0.001,
                  let left = project(samples, rate: rate, hz: target - side),
                  let right = project(samples, rate: rate, hz: target + side) else { return false }
            return center.power >= 4 * max(left.power, right.power)
        }
        return resolved(3 * hz) && (resolved(hz) || resolved(5 * hz))
    }

    // Stretched upper partials can bias the period estimate sharp. Measure
    // phase advance at the accepted pitch without searching for another note.
    private static func pianoFrequency(_ input: [Float], rate: Double, anchor: Double) -> Double? {
        // Limit the number of periods so a sharp treble estimate stays
        // inside the main lobe even on a long input buffer.
        let span = min(input.count, max(512, Int(ceil(32 * rate / anchor))))
        func partial(_ harmonic: Double, minimumPower: Double) -> Double? {
            let hz = anchor * harmonic
            let hop = min(span / 6, Int(5 * rate / hz))
            let length = span - hop
            // Hann's first null is two bins away. Keep a weak fourth away
            // from the first partial and a weak fifth away from the second.
            let cycles = harmonic == 1 ? 6.0 : 4.0
            guard hop >= 1, Double(length) >= cycles * rate / anchor,
                  let a = project(input.suffix(span).prefix(length), rate: rate, hz: hz),
                  let b = project(input.suffix(length), rate: rate, hz: hz),
                  min(a.power, b.power) >= max(minimumPower, 0.5 * max(a.power, b.power)) else { return nil }
            // Subtract the expected advance and unwrap the residual to the
            // nearest turn. Allow more downward correction than upward.
            let phase = atan2(b.imaginary * a.real - b.real * a.imaginary,
                              b.real * a.real + b.imaginary * a.imaginary)
            let turns = (phase / (2 * .pi) - hz * Double(hop) / rate).remainder(dividingBy: 1)
            let refined = hz + turns * rate / Double(hop)
            guard (-45...8).contains(1200 * log2(refined / hz)) else { return nil }
            return refined / harmonic
        }
        // A solo first partial needs stronger support to resist beating
        // between unison strings. A weaker third can only corroborate.
        if let first = partial(1, minimumPower: 0.10) { return first }
        // Trust a weak fundamental's second partial only when a coherent
        // third independently supports it, allowing upward string stretch.
        guard let second = partial(2, minimumPower: 0.05),
              let third = partial(3, minimumPower: 0.01),
              (-3...25).contains(1200 * log2(third / second)) else { return nil }
        return second
    }
}
