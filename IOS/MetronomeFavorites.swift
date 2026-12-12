import SwiftUI

struct MetronomeFavorites: View {
    let bpm: Int
    let beats: Int
    let accent: Bool
    let recall: (MetronomeFavorite) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage(MetronomeFavorite.key) private var data = Data()
    @State private var name = ""

    var body: some View {
        let favorites = MetronomeFavorite.load(data)
        let draft = MetronomeFavorite(name: name, bpm: bpm, beatsPerBar: beats, accent: accent)
        let duplicate = favorites.contains { $0.id == draft?.id }
        NavigationStack {
            List {
                Section("Save current settings") {
                    Text("\(bpm) BPM · \(beats) beats/bar · \(accent ? "Accent" : "No accent")")
                        .font(.footnote).foregroundStyle(.secondary)
                    if favorites.count == MetronomeFavorite.limit {
                        Text("All \(MetronomeFavorite.limit) slots are full. Delete a favorite to make space.")
                    } else {
                        TextField("Name", text: $name)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("favorite-name")
                        if duplicate {
                            Text("Choose a different name.").foregroundStyle(.secondary)
                        } else if !name.isEmpty && draft == nil {
                            Text("Use 1–\(MetronomeFavorite.nameLimit) characters.").foregroundStyle(.secondary)
                        }
                        Button("Save favorite") {
                            guard let draft, !duplicate else { return }
                            save(favorites + [draft])
                            name = ""
                        }
                        .disabled(draft == nil || duplicate)
                        .accessibilityIdentifier("favorite-save")
                    }
                }
                Section("Tap to recall") {
                    if favorites.isEmpty { Text("No favorites yet").foregroundStyle(.secondary) }
                    ForEach(favorites) { item in
                        HStack {
                            Button {
                                recall(item)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(item.name)
                                    Text(item.summary).font(.footnote).foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("recall-\(item.name)")
                            Button("Delete \(item.name)", systemImage: "trash", role: .destructive) {
                                save(favorites.filter { $0.id != item.id })
                            }
                            .labelStyle(.iconOnly)
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityIdentifier("delete-\(item.name)")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .navigationTitle("Favorites")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.accessibilityIdentifier("favorites-done")
                }
            }
        }
    }

    private func save(_ favorites: [MetronomeFavorite]) {
        if let encoded = try? JSONEncoder().encode(favorites) { data = encoded }
    }
}
