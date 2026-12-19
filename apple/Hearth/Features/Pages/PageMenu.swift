import SwiftUI

/// The dashboard's page switcher: the current page's name, opening a menu of every page and New Page.
struct PageMenu: View {
    let pages: [DashboardPage]
    let current: String
    let select: (String) -> Void
    @Environment(HomeStore.self) private var store
    @State private var naming = false
    @State private var name = ""
    @State private var error: String?

    var body: some View {
        Menu {
            Picker("Pages", selection: Binding(get: { current }, set: { select($0) })) {
                ForEach(pages) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
            Button("New Page", systemImage: "plus") { name = ""; naming = true }
        } label: {
            HStack(spacing: Space.xxs) {
                Text(pages.first { $0.id == current }?.name ?? "Pages").font(.subheadline.weight(.medium)).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, Space.s)
            .frame(height: 32)
            .glassEffect(.regular.interactive(), in: .capsule)
        }
        .accessibilityLabel("Page: \(pages.first { $0.id == current }?.name ?? "")")
        .alert("New page", isPresented: $naming) {
            TextField("Kitchen, Wall tablet, Kids", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Add page") { add() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        } message: {
            Text("Up to 30 characters.")
        }
        .alert("Could not add the page", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(error ?? "")
        }
    }

    private func add() {
        let trimmed = String(name.trimmingCharacters(in: .whitespaces).prefix(30))
        Task {
            do {
                if let id = try await store.change(.add(trimmed)) { select(id) }
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }
}
