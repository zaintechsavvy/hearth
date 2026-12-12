import SwiftUI
import UniformTypeIdentifiers

/// The home's pages and background as one file to share, and a file brought back in place of the pages or after them.
struct BackupSettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @State private var importing = false
    @State private var picked: LayoutImport?
    @State private var replace = true
    @State private var busy = false

    var body: some View {
        GlassForm {
            if case .server(let client) = model.store.backend {
                Section {
                    ShareLink(item: LayoutFile(client: client), preview: SharePreview("Hearth Layout")) { Label("Export", systemImage: "square.and.arrow.up") }
                    Button { importing = true } label: { Label("Import", systemImage: "square.and.arrow.down") }
                } footer: {
                    GlassFooter("Your pages, their tiles, and your background. Connections, passwords, and people stay out.")
                }
                .foregroundStyle(.primary)
            }
            if let picked {
                Section {
                    Picker("Import", selection: $replace) {
                        Text("Replace All").tag(true)
                        Text("Add as New Pages").tag(false)
                    }
                    .pickerStyle(.segmented)
                    Button { bringIn(picked) } label: { if busy { ProgressView() } else { Text("Import") } }
                        .disabled(busy)
                } header: {
                    GlassHeader(picked.summary)
                } footer: {
                    GlassFooter(replace ? "Every page is replaced, and the background with them." : "The pages go after yours.")
                }
            }
            ErrorSection()
        }
        .calmChange(picked)
        .calmChange(model.error)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { open($0) }
    }

    private func open(_ result: Result<URL, any Error>) {
        guard case .success(let url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        picked = (try? Data(contentsOf: url)).flatMap(LayoutImport.init)
        model.error = picked == nil ? "That file is not a Hearth layout export." : nil
    }

    private func bringIn(_ file: LayoutImport) {
        busy = true
        let replace = replace
        Task {
            if await model.send("layout/import", "POST", ["file": file.json, "mode": .string(replace ? "replace" : "add")]) != nil {
                picked = nil
                if replace { await app.loadBackground() }
            }
            busy = false
        }
    }
}

/// A layout export read from a file, checked only far enough to count it; the server checks the rest.
private struct LayoutImport: Equatable {
    let json: JSONValue
    let summary: String

    init?(_ data: Data) {
        guard let json = try? JSONDecoder().decode(JSONValue.self, from: data), json["hearth"]?.string == "layout-export", json["version"]?.number == 1,
              let pages = json["pages"]?.array, !pages.isEmpty else { return nil }
        let tiles = pages.reduce(0) { $0 + ($1["layout"]?.array?.count ?? 0) }
        self.json = json
        summary = "\(pages.count) \(pages.count == 1 ? "Page" : "Pages"), \(tiles) \(tiles == 1 ? "Tile" : "Tiles")"
    }
}

/// The export, fetched only once someone picks where to send it.
private struct LayoutFile: Transferable {
    let client: APIClient

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { file in
            let url = URL.temporaryDirectory.appending(path: "Hearth Layout \(Date.now.formatted(.iso8601.year().month().day())).json")
            try await file.client.download("/api/v1/layout/export").write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}
