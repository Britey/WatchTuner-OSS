import Foundation

@main
struct IOSFavoritesSmoke {
    static func main() throws {
        typealias Favorite = MetronomeFavorite
        let slow = Favorite(name: "  Slow ", bpm: 30, beatsPerBar: 1, accent: false)!
        let fast = Favorite(name: "Finale", bpm: 240, beatsPerBar: 8, accent: true)!
        precondition(slow.name == "Slow")
        let data = try JSONEncoder().encode([slow, fast])
        precondition(Favorite.load(data) == [slow, fast])
        precondition(Favorite.load(Data("oops".utf8)).isEmpty)
        for name in ["  ", "A\nB", String(repeating: "a", count: Favorite.nameLimit + 1)] {
            precondition(Favorite(name: name, bpm: 120, beatsPerBar: 4, accent: true) == nil)
        }
        let invalid = [(29, 4), (241, 4), (120, 0), (120, 9)]
        for (bpm, beats) in invalid {
            let record = #"[{"name":"Bad","bpm":\#(bpm),"beatsPerBar":\#(beats),"accent":false}]"#
            precondition(Favorite.load(Data(record.utf8)).isEmpty)
        }
        let duplicate = Favorite(name: "SLOW", bpm: 80, beatsPerBar: 3, accent: true)!
        let extras = (1...Favorite.limit).map { Favorite(name: "Song \($0)", bpm: 90, beatsPerBar: 2, accent: true)! }
        let full = try JSONEncoder().encode([slow, duplicate] + extras)
        precondition(Favorite.load(full) == [slow] + extras.dropLast())
        print("PASS: metronome favorites round-trip, malformed values, duplicates and limits")
    }
}
