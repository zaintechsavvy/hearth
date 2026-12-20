import SwiftUI

struct ItemSummary {
    var title: String
    var detail: String
    var color: String?
    var symbol: String?
    var emoji: String?
}

/// Ports the web editor's `Collection`: each item with edit and remove, and a form for a new one or the one being edited.
struct ItemCollection<T: Codable & Hashable & Sendable, Fields: View>: View {
    let kind: String
    let items: [(item: WidgetItem, data: T)]
    let addLabel: String
    let blank: () -> T
    let describe: (T) -> ItemSummary
    @ViewBuilder let fields: (Binding<T>) -> Fields
    @Environment(HomeStore.self) private var store
    @State private var editing: String?
    @State private var draft: T?
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !items.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element.item.id) { index, entry in
                        if index > 0 { Divider().padding(.leading, 60) }
                        row(entry.item, describe(entry.data))
                    }
                }
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
            }
            if editing != nil, let draft {
                VStack(alignment: .leading, spacing: 16) {
                    fields(Binding { self.draft ?? draft } set: { self.draft = $0 })
                    if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                    HStack {
                        if !items.isEmpty { Button("Cancel") { withAnimation(Tiles.spring) { editing = nil } }.buttonStyle(.glass) }
                        Spacer()
                        Button { save() } label: { Text(busy ? "Saving" : editing == "new" ? addLabel : "Save").font(.headline.weight(.medium)).padding(.horizontal, 6) }
                            .buttonStyle(.glassProminent).tint(.onInk).disabled(busy)
                    }
                    .controlSize(.large)
                }
                .padding(16)
                .glassEffect(.regular, in: .rect(cornerRadius: 20))
                .transition(.opacity.combined(with: .move(edge: .top)))
            } else {
                Button { start(nil) } label: { Label(addLabel, systemImage: "plus").font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 4) }
                    .buttonStyle(.glass).controlSize(.large)
            }
        }
        .onAppear { if items.isEmpty, editing == nil { start(nil) } }
    }

    private func row(_ item: WidgetItem, _ summary: ItemSummary) -> some View {
        HStack(spacing: 12) {
            Group {
                if let emoji = summary.emoji { Text(emoji).font(.title3) }
                else if let symbol = summary.symbol { Image(systemName: symbol).font(.system(size: 15, weight: .medium)).foregroundStyle(summary.color.map(Color.init(hex:)) ?? .secondary) }
                else { Circle().fill(Color(hex: summary.color ?? "#888888")).frame(width: 12, height: 12) }
            }
            .frame(width: 36, height: 36)
            .background(Circle().fill((summary.color.map(Color.init(hex:)) ?? .primary).opacity(0.14)))
            VStack(alignment: .leading, spacing: 1) {
                Text(summary.title).font(.body.weight(.medium)).lineLimit(1)
                Text(summary.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            Button { start(item) } label: { Image(systemName: "pencil") }.buttonStyle(.borderless).accessibilityLabel("Edit \(summary.title)")
            Button(role: .destructive) { remove(item) } label: { Image(systemName: "trash") }.buttonStyle(.borderless).accessibilityLabel("Remove \(summary.title)")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(editing == item.id ? Color.primary.opacity(0.06) : .clear)
    }

    private func start(_ item: WidgetItem?) {
        withAnimation(Tiles.spring) {
            draft = item.flatMap { $0.decoded(T.self) } ?? blank()
            editing = item?.id ?? "new"
            error = nil
        }
    }

    private func save() {
        guard let draft, let editing else { return }
        busy = true
        Task {
            do {
                if editing == "new" { try await store.perform("saveWidgetItem", .string(kind), JSONValue(draft)) }
                else { try await store.perform("saveWidgetItem", .string(kind), JSONValue(draft), .string(editing)) }
                Haptics.success()
                withAnimation(Tiles.spring) { self.editing = nil }
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            busy = false
        }
    }

    private func remove(_ item: WidgetItem) {
        Haptics.tap()
        if editing == item.id { editing = nil }
        Task { try? await store.perform("deleteWidgetItem", .string(item.id)) }
    }
}

/// Ports the web editor's `Single`: one form for the countdown or Wi-Fi a tile shows, linking a new one to its tile.
struct SingleItemForm<T: Codable & Hashable & Sendable, Fields: View>: View {
    let kind: String
    let tile: Tile
    let item: WidgetItem?
    let initial: T
    var submitLabel = "Save"
    @ViewBuilder let fields: (Binding<T>) -> Fields
    var onSaved: () -> Void = {}
    @Environment(HomeStore.self) private var store
    @State private var draft: T?
    @State private var error: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            fields(Binding { draft ?? initial } set: { draft = $0 })
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
            Button { save() } label: { Text(busy ? "Saving" : submitLabel).font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 4) }
                .buttonStyle(.glassProminent).tint(.onInk).controlSize(.large).disabled(busy)
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 20))
        .onChange(of: item?.id) { draft = nil }
    }

    private func save() {
        busy = true
        Task {
            do {
                let data = JSONValue(draft ?? initial)
                if let item { try await store.perform("saveWidgetItem", .string(kind), data, .string(item.id)) }
                else if let id = try await store.perform("saveWidgetItem", .string(kind), data) { try? await link(id) }
                Haptics.success()
                error = nil
                draft = nil
                onSaved()
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            busy = false
        }
    }

    private func link(_ id: String) async throws {
        guard !store.isDemo, !["timer"].contains(kind), let page = store.snapshot?.pages.first(where: { $0.layout.contains { $0.id == tile.id } }) else { return }
        let layout = page.layout.map { saved in
            guard saved.id == tile.id else { return saved }
            var next = saved
            var options = next.options ?? TileOptions()
            options.itemId = id
            next.options = options
            return next
        }
        try await store.perform("saveLayout", JSONValue(store.portable(layout, page: page.id)), .string(page.id))
    }
}

struct FieldBox<Content: View>: View {
    let label: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct InputField: View {
    let label: String
    @Binding var text: String
    var prompt = ""
    var limit = 40

    var body: some View {
        FieldBox(label: label) {
            TextField(label, text: $text, prompt: Text(prompt))
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
                .onChange(of: text) { _, value in if value.count > limit { text = String(value.prefix(limit)) } }
        }
    }
}

struct Chip: View {
    let title: String
    var symbol: String?
    var tint: Color?
    let on: Bool
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tick()
            action()
        } label: {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol).foregroundStyle(tint ?? .primary) }
                Text(title)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(on ? Color.primary.opacity(0.16) : Color.primary.opacity(0.05)))
            .overlay(Capsule().strokeBorder(on ? Color.primary.opacity(0.5) : .clear, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// A row of chips: wrapped onto lines in an iPad's card, which has the room, and scrolling sideways on a phone.
struct ChipFlow<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            FlowLayout(spacing: 8) { content }
        } else {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { content } }.scrollClipDisabled()
        }
    }
}

struct ColorChoice: View {
    @Binding var value: String
    var label = "Colour"
    static let colors = ["#22c55e", "#3b82f6", "#a16207", "#6b7280", "#f59e0b", "#ef4444", "#ec4899", "#8b5cf6", "#14b8a6", "#111827"]

    var body: some View {
        FieldBox(label: label) {
            HStack(spacing: 8) {
                ForEach(Self.colors, id: \.self) { color in
                    Button {
                        Haptics.tick()
                        value = color
                    } label: {
                        Circle().fill(Color(hex: color)).frame(width: 28, height: 28)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(value.lowercased() == color ? 0.85 : 0), lineWidth: 2.5).padding(-4))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(color)
                }
            }
            .padding(.leading, 4)
        }
    }
}

struct WeekdayChoice: View {
    @Binding var value: [Int]
    var multiple = false
    var label = "Day"

    var body: some View {
        FieldBox(label: label) {
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { day in
                    let on = value.contains(day)
                    Button {
                        Haptics.tick()
                        value = multiple ? (on ? value.filter { $0 != day } : (value + [day]).sorted()) : [day]
                    } label: {
                        Text(Day.weekdays[day].prefix(1))
                            .font(.subheadline.weight(.medium))
                            .frame(width: 36, height: 36)
                            .foregroundStyle(on ? Color(uiColor: .systemBackground) : .primary)
                            .background(Circle().fill(on ? Color.primary : Color.primary.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Day.weekdays[day])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
}

struct EmojiChoice: View {
    @Binding var value: String
    let options: [String]

    var body: some View {
        FieldBox(label: "Emoji") {
            ChipFlow {
                ForEach(options, id: \.self) { emoji in
                    Button {
                        Haptics.tick()
                        value = emoji
                    } label: {
                        Text(emoji).font(.title2).frame(width: 44, height: 44)
                            .background(Circle().fill(Color.primary.opacity(value == emoji ? 0.16 : 0.04)))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// A `YYYY-MM-DD` string as a date picker.
struct DayField: View {
    let label: String
    @Binding var day: String

    var body: some View {
        DatePicker(label, selection: Binding { Day.noon(day) } set: { day = Day.key($0) }, displayedComponents: .date)
            .font(.subheadline)
    }
}
