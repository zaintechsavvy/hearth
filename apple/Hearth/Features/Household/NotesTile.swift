import SwiftUI

/// A fridge door for the house: notes in their colours, torn off when done.
struct NotesTile: View {
    let tile: Tile
    let notes: [(item: WidgetItem, data: Note)]

    var body: some View {
        HouseholdPanel(tile: tile, title: "Notes", meta: notes.isEmpty ? "Nothing yet" : "\(notes.count) on the board") {
            if notes.isEmpty {
                Text("Tap to write the first note.").font(.caption).foregroundStyle(.secondary)
            } else {
                NoteBoard(notes: notes, columns: tile.size.columns >= 4 ? 4 : 2, limit: tile.size.columns * tile.size.rows, removable: false)
            }
        }
    }
}

struct NoteBoard: View {
    let notes: [(item: WidgetItem, data: Note)]
    var columns = 2
    var limit = 40
    var removable = true
    @Environment(HomeStore.self) private var store

    static let tilt: [Double] = [-1.6, 1.1, -0.6, 1.8, -1.2, 0.7]
    static let colors = ["yellow": "#fde68a", "pink": "#fbcfe8", "blue": "#bfdbfe", "green": "#bbf7d0", "purple": "#ddd6fe"]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns), spacing: 10) {
            ForEach(Array(notes.prefix(limit).enumerated()), id: \.element.item.id) { index, note in
                VStack(alignment: .leading, spacing: 4) {
                    Text(note.data.text).font(.system(size: 13, weight: .medium, design: .rounded)).lineLimit(4).frame(maxWidth: .infinity, alignment: .leading).padding(.trailing, removable ? 14 : 0)
                    if !note.data.author.isEmpty { Text(note.data.author).font(.caption2).opacity(0.6) }
                }
                .foregroundStyle(Color.black.opacity(0.78))
                .padding(10)
                .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(hex: Self.colors[note.data.color] ?? "#fde68a")).shadow(color: .black.opacity(0.12), radius: 3, y: 2))
                .overlay(alignment: .topTrailing) {
                    if removable {
                        Button {
                            Haptics.tap()
                            Task { try? await store.perform("deleteWidgetItem", .string(note.item.id)) }
                        } label: { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.black.opacity(0.55)).padding(7) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Remove note")
                    }
                }
                .rotationEffect(.degrees(Self.tilt[index % Self.tilt.count]))
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(Tiles.spring, value: notes.map(\.item.id))
    }
}

struct NotesSheet: View {
    let notes: [(item: WidgetItem, data: Note)]
    @Environment(AppModel.self) private var app: AppModel?
    @Environment(HomeStore.self) private var store
    @State private var text = ""
    @State private var color = "yellow"
    @State private var error: String?

    private static let order = ["yellow", "pink", "blue", "green", "purple"]

    var body: some View {
        HStack(spacing: 10) {
            TextField("Add a note", text: $text)
                .submitLabel(.done)
                .onSubmit(add)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .glassEffect(.regular, in: .capsule)
            Button {
                Haptics.tick()
                color = Self.order[((Self.order.firstIndex(of: color) ?? 0) + 1) % Self.order.count]
            } label: {
                Circle().fill(Color(hex: NoteBoard.colors[color] ?? "#fde68a")).frame(width: 30, height: 30).overlay(Circle().strokeBorder(.black.opacity(0.15)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Note colour: \(color). Change")
            Button("Add", action: add).buttonStyle(.glassProminent).tint(.onInk).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        if notes.isEmpty {
            Text("The board is empty. Write the first note above.").font(.subheadline).foregroundStyle(.secondary)
        } else {
            NoteBoard(notes: notes, columns: 3)
            Button(role: .destructive) {
                Task { try? await store.perform("clearNotes", .array(notes.map { .string($0.item.id) })) }
            } label: { Label("Clear the board", systemImage: "trash").frame(maxWidth: .infinity) }
                .buttonStyle(.glass).controlSize(.large)
        }
    }

    private func add() {
        let note = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty else { return }
        text = ""
        Task {
            do {
                try await store.perform("saveWidgetItem", "note", JSONValue(Note(text: String(note.prefix(280)), color: color, author: app?.account?.firstName ?? "")))
                error = nil
            } catch {
                text = note
                self.error = error.localizedDescription
            }
        }
    }
}
