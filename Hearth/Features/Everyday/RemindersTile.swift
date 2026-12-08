import SwiftUI

/// A household list to check off, saved to Hearth so every screen shows the same one.
struct RemindersTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.openTile) private var open
    @State private var model = RemindersModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Reminders").font(.subheadline.weight(.medium))
                Spacer()
                if let items = model.items { Text(RemindersModel.count(items)).font(.caption).foregroundStyle(.secondary) }
            }
            if let error = model.error, model.items == nil {
                Text(error).font(.footnote).foregroundStyle(.secondary)
            } else if let items = model.items {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(items.prefix(tile.size.rows * 3 - 2)) { item in ReminderRow(item: item, model: model, compact: true) }
                }
                .animation(Tiles.spring, value: items)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
            ReminderField(model: model)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .tileSurface(.rest)
        .tileGesture(onTap: { open(tile.id) }, onHold: { open(tile.id) })
        .task(id: store.changes) { await model.load(store) }
    }
}

struct RemindersSheet: View {
    @Environment(HomeStore.self) private var store
    @State private var model = RemindersModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ReminderField(model: model, large: true)
            if let error = model.problem ?? (model.items == nil ? model.error : nil) { Text(error).font(.footnote).foregroundStyle(.red) }
            if let items = model.items {
                if items.isEmpty {
                    ContentUnavailableView("Nothing to remember", systemImage: "checklist", description: Text("Add something above and it shows on every screen."))
                }
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        ReminderRow(item: item, model: model, compact: false).padding(.vertical, 12)
                        if item.id != items.last?.id { Divider() }
                    }
                }
                .padding(.horizontal, 16)
                .glassEffect(.regular, in: .rect(cornerRadius: 22))
                .opacity(items.isEmpty ? 0 : 1)
                .animation(Tiles.spring, value: items)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(40)
            }
        }
        .padding(.top, 8)
        .task(id: store.changes) { await model.load(store) }
    }
}

@MainActor
@Observable
final class RemindersModel {
    var items: [Reminder]?
    var error: String?
    var problem: String?

    static func count(_ items: [Reminder]) -> String {
        let open = items.filter { $0.doneAt == nil }.count
        return open == 0 ? "All done" : "\(open) to do"
    }

    func load(_ store: HomeStore) async {
        do {
            items = try await store.fetch("/api/reminders") { home in DemoHome.reminders(home) }
            error = nil
        } catch {
            self.error = "Reminders are unavailable."
        }
    }

    func run(_ store: HomeStore, optimistic: [Reminder], _ name: String, _ args: JSONValue...) {
        let before = items
        withAnimation(Tiles.spring) { items = optimistic }
        Task {
            do {
                switch args.count {
                case 1: try await store.perform(name, args[0])
                default: try await store.perform(name, args[0], args[1])
                }
                problem = nil
            } catch {
                Haptics.error()
                items = before
                problem = error.localizedDescription
            }
        }
    }
}

private struct ReminderRow: View {
    let item: Reminder
    let model: RemindersModel
    let compact: Bool
    @Environment(HomeStore.self) private var store

    var body: some View {
        let done = item.doneAt != nil
        HStack(alignment: .top, spacing: 10) {
            Button {
                Haptics.tick()
                let now = ISO8601.string(Date())
                model.run(store, optimistic: (model.items ?? []).map { $0.id == item.id ? Reminder(id: $0.id, title: $0.title, dueAt: $0.dueAt, doneAt: done ? nil : now) : $0 },
                          "setReminderDone", .string(item.id), .bool(!done))
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: compact ? 17 : 22))
                    .foregroundStyle(done ? Color.tile("amber") : .secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.title)
            .accessibilityValue(done ? "Done" : "Not done")
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(compact ? .footnote : .body).strikethrough(done).foregroundStyle(done ? .secondary : .primary).lineLimit(compact ? 1 : 3)
                if let due = item.dueAt.flatMap(ISO8601.parse), !done {
                    let overdue = due < Date()
                    Text((overdue ? "Overdue · " : "") + (Calendar.current.isDateInToday(due) ? due.formatted(date: .omitted, time: .shortened) : due.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())))
                        .font(.caption2).foregroundStyle(overdue ? Color.tile("rose") : .secondary)
                }
            }
            Spacer(minLength: 0)
            if !compact {
                Button {
                    Haptics.tap()
                    model.run(store, optimistic: (model.items ?? []).filter { $0.id != item.id }, "removeReminder", .string(item.id))
                } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.medium)).foregroundStyle(.secondary).frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(item.title)")
            }
        }
    }
}

private struct ReminderField: View {
    let model: RemindersModel
    var large = false
    @Environment(HomeStore.self) private var store
    @State private var title = ""

    var body: some View {
        TextField("Add a reminder", text: $title)
            .font(large ? .body : .footnote)
            .submitLabel(.done)
            .padding(.horizontal, large ? 16 : 12)
            .padding(.vertical, large ? 14 : 8)
            .background(RoundedRectangle(cornerRadius: large ? 16 : 12, style: .continuous).fill(Color.primary.opacity(0.06)))
            .onSubmit {
                let text = title.trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty else { return }
                title = ""
                Haptics.tap()
                model.run(store, optimistic: [Reminder(id: "pending-\(text)", title: text)] + (model.items ?? []), "addReminder", ["title": .string(text)])
            }
    }
}
