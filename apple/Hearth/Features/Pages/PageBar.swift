import SwiftUI

/// The dashboard's pages while editing: tap one to edit it, and the open one's menu renames, moves, or deletes it.
struct PageBar: View {
    let pages: [DashboardPage]
    let current: String
    let select: (String) -> Void
    @Environment(HomeStore.self) private var store
    @State private var naming: Naming?
    @State private var name = ""
    @State private var deleting: DashboardPage?
    @State private var error: String?
    @ScaledMetric(relativeTo: .subheadline) private var chevron: CGFloat = 14

    private enum Naming: Identifiable {
        case add, rename(DashboardPage)
        var id: String { if case .rename(let page) = self { page.id } else { "add" } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                            if page.id == current { menu(page, index) } else {
                                Button { Haptics.tick(); select(page.id) } label: { Text(page.name).padding(.horizontal, chevron / 2) }.buttonStyle(.glass)
                            }
                        }
                        Button("New page", systemImage: "plus") { name = ""; naming = .add }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glass)
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.vertical, 4)
                }
            }
            .scrollClipDisabled()
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .alert(naming.map { if case .rename(let page) = $0 { "Rename \(page.name)" } else { "New page" } } ?? "", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Kitchen, Wall tablet, Kids", text: $name)
            Button("Cancel", role: .cancel) {}
            Button(naming.map { if case .add = $0 { "Add page" } else { "Save" } } ?? "Save") { save() }
        } message: {
            Text("Up to 30 characters.")
        }
        .confirmationDialog("Delete \(deleting?.name ?? "")?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                guard let page = deleting else { return }
                if let next = pages.first(where: { $0.id != page.id }) { select(next.id) }
                run(.remove(page.id))
            }
        } message: {
            Text("Its tiles go with it.")
        }
    }

    private func menu(_ page: DashboardPage, _ index: Int) -> some View {
        Menu {
            Button("Rename", systemImage: "pencil") { name = page.name; naming = .rename(page) }
            Button("Move left", systemImage: "arrow.left") { run(.move(page.id, -1)) }.disabled(index == 0)
            Button("Move right", systemImage: "arrow.right") { run(.move(page.id, 1)) }.disabled(index == pages.count - 1)
            if pages.count > 1 {
                Button("Delete", systemImage: "trash", role: .destructive) { deleting = page }
            }
        } label: {
            Text(page.name)
                .padding(.trailing, chevron)
                .overlay(alignment: .trailing) { Image(systemName: "chevron.down").font(.caption2.weight(.semibold)) }
        }
        .buttonStyle(.glassProminent)
        .tint(Color(uiColor: .label))
        .foregroundStyle(Color(uiColor: .systemBackground))
    }

    private func save() {
        let trimmed = String(name.trimmingCharacters(in: .whitespaces).prefix(30))
        guard !trimmed.isEmpty else { error = "Give the page a name."; return }
        switch naming {
        case .add?:
            Task {
                do {
                    if let id = try await store.change(.add(trimmed)) { select(id) }
                    error = nil
                } catch { fail(error) }
            }
        case .rename(let page)? where page.name != trimmed: run(.rename(page.id, trimmed))
        default: break
        }
    }

    private func run(_ change: HomeStore.PageChange) {
        Task {
            do { try await store.change(change); error = nil } catch { fail(error) }
        }
    }

    private func fail(_ error: Error) {
        Haptics.error()
        self.error = error.localizedDescription
    }
}
