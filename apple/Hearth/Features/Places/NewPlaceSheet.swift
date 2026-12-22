import SwiftUI

/// One flow for a new place: a name, and whether it is a page laid out by hand or a room that gathers its devices' tiles.
struct NewPlaceSheet: View {
    let add: (Place.Kind, String) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var kind = Place.Kind.page
    @State private var name = ""
    @State private var busy = false
    @State private var error: String?
    @State private var height: CGFloat = 360
    @FocusState private var focused: Bool

    private static let well = RoundedRectangle(cornerRadius: 18, style: .continuous)
    private var trimmed: String { String(name.trimmingCharacters(in: .whitespaces).prefix(30)) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 10) {
                        card(.page, symbol: "square.grid.2x2", title: "Page", detail: "Tiles you arrange yourself, such as Night or Cameras.")
                        card(.room, symbol: "sofa", title: "Room", detail: "Gathers the tiles of its devices from every page.")
                    }
                    TextField(kind == .page ? "Night, Wall tablet, Kids" : "Kitchen, Office, Nursery", text: $name)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 48)
                        .background(Self.well.fill(Color.primary.opacity(0.05)))
                        .accessibilityIdentifier("place-name")
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button(action: save) {
                        Group { if busy { ProgressView() } else { Text(kind == .page ? "Add Page" : "Add Room") } }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.primary)
                    .foregroundStyle(Color(uiColor: .systemBackground))
                    .controlSize(.large)
                    .disabled(busy || trimmed.isEmpty)
                    .accessibilityIdentifier("add-place")
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("New Place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.height(height + 112)])
        .presentationDragIndicator(.hidden)
        .animation(.smooth, value: error)
    }

    private func card(_ value: Place.Kind, symbol: String, title: String, detail: String) -> some View {
        let selected = kind == value
        return Button {
            Haptics.tick()
            kind = value
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 42, height: 42)
                    .foregroundStyle(selected ? .black : .white)
                    .background(Circle().fill(selected ? Color.white : Color.white.opacity(0.1)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium))
                    Text(detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.primary)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Self.well.fill(Color.primary.opacity(selected ? 0.08 : 0.04)))
            .overlay(Self.well.strokeBorder(Color.primary.opacity(selected ? 0.9 : 0.1), lineWidth: selected ? 2 : 1))
            .contentShape(Self.well)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("new-\(value == .page ? "page" : "room")")
    }

    private func save() {
        guard !trimmed.isEmpty, !busy else { return }
        busy = true
        Task {
            do {
                try await add(kind, trimmed)
                dismiss()
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}
