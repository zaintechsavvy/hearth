import SwiftUI

/// The home's pages in the order the dashboard shows them: add, rename, reorder, and delete.
struct PagesView: View {
    @Environment(HomeStore.self) private var store
    @AppStorage("page") private var pageId = "home"
    @State private var renaming: DashboardPage?
    @State private var adding = false
    @State private var removing: DashboardPage?
    @State private var name = ""
    @State private var error: String?

    private var pages: [DashboardPage] { store.snapshot?.pages ?? [] }
    private var trimmed: String { String(name.trimmingCharacters(in: .whitespaces).prefix(30)) }

    var body: some View {
        List {
            Section {
                ForEach(pages, id: \.id, content: row)
                    .onMove { from, to in
                        guard let index = from.first else { return }
                        Haptics.tick()
                        move(pages[index], by: (to > index ? to - 1 : to) - index)
                    }
                if pages.count < 12 { AddRow(title: "Add Page") { name = ""; adding = true } }
            } footer: {
                GlassFooter("Pages are the screens you lay out yourself, first in the row on the Home screen. Touch and hold one to rename it.")
            }
            .glassRows()
            if let error {
                Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) }.glassRows()
            }
        }
        .listStyle(.insetGrouped)
        .glassBackdrop()
        .calmChange(pages.map(\.id))
        .calmChange(error)
        .toolbar { if pages.count > 1 { EditButton() } }
        .alert(renaming.map { "Rename \($0.name)" } ?? "", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Night, Wall tablet, Kids", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let page = renaming, !trimmed.isEmpty, trimmed != page.name { run(.rename(page.id, trimmed)) }
            }
        } message: {
            Text("Up to 30 characters.")
        }
        .alert("Add Page", isPresented: $adding) {
            TextField("Night, Wall tablet, Kids", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Add") { if !trimmed.isEmpty { run(.add(trimmed)) } }
        } message: {
            Text("Up to 30 characters.")
        }
        .confirmationDialog("Delete \(removing?.name ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { page in
            Button("Delete Page", role: .destructive) { remove(page) }
        } message: { _ in
            Text("Its tiles go with it.")
        }
    }

    private func row(_ page: DashboardPage) -> some View {
        let count = page.layout.count
        return LabeledContent(page.name, value: count == 0 ? "Empty" : count == 1 ? "1 tile" : "\(count) tiles")
            .contextMenu {
                Button("Rename…", systemImage: "pencil") { rename(page) }
                if pages.count > 1 { Button("Delete Page…", systemImage: "trash", role: .destructive) { removing = page } }
            }
            .accessibilityAction(named: "Rename") { rename(page) }
            .accessibilityAction(named: "Move Up") { move(page, by: -1) }
            .accessibilityAction(named: "Move Down") { move(page, by: 1) }
            .swipeActions {
                if pages.count > 1 { Button("Delete", systemImage: "trash") { removing = page }.tint(.red) }
                Button("Rename", systemImage: "pencil") { rename(page) }.tint(.gray)
            }
    }

    private func rename(_ page: DashboardPage) {
        name = page.name
        renaming = page
    }

    /// Pages move one place at a time, so a drag takes as many steps as places it crosses.
    private func move(_ page: DashboardPage, by offset: Int) {
        guard offset != 0 else { return }
        run {
            for _ in 0..<abs(offset) { try await store.change(HomeStore.PageChange.move(page.id, offset.signum())) }
        }
    }

    /// The page shown on Home moves to another before it goes.
    private func remove(_ page: DashboardPage) {
        if pageId == page.id, let next = pages.first(where: { $0.id != page.id }) { pageId = next.id }
        run(.remove(page.id))
    }

    private func run(_ change: HomeStore.PageChange) {
        run { try await store.change(change) }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do {
                try await work()
                error = nil
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }
}
