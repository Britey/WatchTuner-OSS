import Foundation

/// Versioned local preferences. Only explicit saves and deletes write data.
struct MetronomeFavorite: Codable, Equatable, Identifiable {
    static let key = "metronomeFavorites.v1"
    static let limit = 20
    static let nameLimit = 40

    let name: String
    let bpm: Int
    let beatsPerBar: Int
    let accent: Bool
    var id: String { name.lowercased() }

    var summary: String {
        "\(bpm) BPM · \(beatsPerBar) beats/bar · \(accent ? "Accent" : "No accent")"
    }

    init?(name: String, bpm: Int, beatsPerBar: Int, accent: Bool) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...Self.nameLimit).contains(trimmed.count), trimmed.utf8.count <= 256,
              !trimmed.contains(where: \.isNewline),
              (30...240).contains(bpm), (1...8).contains(beatsPerBar) else { return nil }
        self.name = trimmed
        self.bpm = bpm
        self.beatsPerBar = beatsPerBar
        self.accent = accent
    }

    static func load(_ data: Data) -> [Self] {
        guard data.count <= 32_768, let records = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        var valid: [Self] = []
        for item in records {
            guard let favorite = Self(name: item.name, bpm: item.bpm, beatsPerBar: item.beatsPerBar,
                                      accent: item.accent),
                  !valid.contains(where: { $0.id == favorite.id }) else { continue }
            valid.append(favorite)
            if valid.count == limit { break }
        }
        return valid
    }
}
