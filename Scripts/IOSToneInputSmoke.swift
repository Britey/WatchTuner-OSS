import Foundation

@main
struct IOSToneInputSmoke {
    static func main() {
        precondition(ToneNote.frequency(pitchClass: 9, octave: 4) == 440)
        precondition(ToneNote.frequency(pitchClass: 0, octave: 4) == 261.63)
        for octave in ToneNote.octaves {
            for index in MusicalNote.pitchClasses.indices {
                let hz = ToneNote.frequency(pitchClass: index, octave: octave)
                precondition(ToneOutputPolicy.permits(hz))
                precondition(MusicalNote(frequency: hz)?.name == "\(MusicalNote.pitchClasses[index])\(octave)")
            }
        }
        for reference in ConcertPitch.range {
            for octave in ToneNote.octaves {
                for index in MusicalNote.pitchClasses.indices {
                    let hz = ToneNote.frequency(pitchClass: index, octave: octave, a4Hz: reference)
                    precondition(ToneOutputPolicy.permits(hz))
                    let note = MusicalNote(frequency: hz, a4Hz: Double(reference))!
                    precondition(note.midi == 12 * (1 + octave) + index && abs(note.cents) < 0.3)
                }
            }
        }
        print("PASS: chromatic tone range and note round-trips")
        var checks = 0
        for identifier in ["en_US", "fr_FR", "de_DE", "ar_EG", "fa_IR", "bn_BD"] {
            let locale = Locale(identifier: identifier)
            for hz in [20.0, 440, 440.5, 440.13, 7999.25, 8000] {
                let text = ToneFrequencyInput.text(for: hz, locale: locale)
                precondition(ToneFrequencyInput.frequency(from: text, locale: locale) == hz,
                             "Cannot play app-formatted frequency in \(identifier): \(text)")
                checks += 1
            }
        }
        for text in ["19.999", "8000.001", "19.99", "8000.01", "nan", "inf", "440junk", "440,1,2", "", "-440"] {
            precondition(ToneFrequencyInput.frequency(from: text, locale: Locale(identifier: "en_US")) == nil,
                         "Invalid tone input accepted: \(text)")
            checks += 1
        }
        precondition(ToneFrequencyInput.frequency(from: " ٤٤٠٫٥ ", locale: Locale(identifier: "ar_EG")) == 440.5)
        precondition(ToneFrequencyInput.frequency(from: "440,5", locale: Locale(identifier: "fr_FR")) == 440.5)
        precondition(ToneFrequencyInput.frequency(from: "440.125") == 440.13)
        precondition(ToneFrequencyInput.frequency(from: "440,124", locale: Locale(identifier: "fr_FR")) == 440.12)
        print("PASS: \(checks + 4) tone-input checks; locale round-trips, Unicode digits, decimal separators, invalid/range rejection")
    }
}
