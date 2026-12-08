import CoreImage.CIFilterBuiltins
import SwiftUI

/// Who shares this home. Owners invite members and guests, choose what guests see, and remove people; members can leave.
struct HouseholdSettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @State private var role = "member"
    @State private var guestPages: [String] = []
    @State private var link: String?
    @State private var removing: HomeSettings.Member?
    @State private var leaving = false

    var body: some View {
        Form {
            if let settings = model.settings {
                if settings.owner { owner(settings) } else { member(settings) }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            SettingsError()
        }
        .navigationTitle("Household")
        .onAppear { guestPages = model.settings?.pages.prefix(1).map(\.id) ?? [] }
        .confirmationDialog("Remove \(removing?.name.split(separator: " ").first.map(String.init) ?? "")?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                guard let removing else { return }
                Task { await model.send("household/members", "DELETE", ["id": .string(removing.id)]) { $0.members.removeAll { $0.id == removing.id } } }
            }
        }
    }

    @ViewBuilder private func member(_ settings: HomeSettings) -> some View {
        let first = settings.ownerName.split(separator: " ").first.map(String.init) ?? settings.ownerName
        Section {
            SettingRow(title: "You share \(first)'s home", detail: "Leave to go back to your own dashboard and devices.")
            Button("Leave", role: .destructive) { leaving = true }
                .confirmationDialog("Leave \(first)'s home?", isPresented: $leaving, titleVisibility: .visible) {
                    Button("Leave", role: .destructive) { Task { await model.send("household/leave", "POST") } }
                }
        }
    }

    @ViewBuilder private func owner(_ settings: HomeSettings) -> some View {
        Section {
            if settings.members.isEmpty { Text("Just you so far.").foregroundStyle(.secondary) }
            ForEach(settings.members) { person in
                VStack(alignment: .leading, spacing: 8) {
                    SettingRow(title: person.name, detail: person.email) {
                        Text(person.role == "member" ? "Member" : "Guest")
                            .font(.caption.weight(.medium))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(person.role == "member" ? Color.blue.opacity(0.15) : Color.primary.opacity(0.08)))
                    }
                    if person.role == "guest" {
                        PageChoice(pages: settings.pages, chosen: person.pages ?? []) { next in
                            guard !next.isEmpty else { return }
                            Task { await model.send("household/members", "PATCH", ["id": .string(person.id), "pages": .array(next.map(JSONValue.string))]) { s in s.members = s.members.map { $0.id == person.id ? HomeSettings.Member(id: $0.id, name: $0.name, email: $0.email, role: $0.role, pages: next) : $0 } } }
                        }
                    }
                }
                .swipeActions { Button("Remove", role: .destructive) { removing = person } }
            }
        } header: {
            Text("People")
        } footer: {
            Text("Invite the people you live with. Swipe someone to remove them.")
        }
        Section {
            Picker("As", selection: $role) {
                Text("Member").tag("member")
                Text("Guest").tag("guest")
            }
            .pickerStyle(.segmented)
            if role == "guest" { PageChoice(pages: settings.pages, chosen: guestPages) { guestPages = $0 } }
            Button("Make an invite link") { invite() }
            if let link {
                HStack(alignment: .top, spacing: 16) {
                    if let qr = Self.qr(link) {
                        Image(uiImage: qr).interpolation(.none).resizable().frame(width: 120, height: 120).accessibilityLabel("QR code for the invite link")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text(link).font(.footnote.monospaced()).textSelection(.enabled)
                        ShareLink(item: link) { Label("Share link", systemImage: "square.and.arrow.up") }
                        Button("Copy link", systemImage: "doc.on.doc") { UIPasteboard.general.string = link }
                    }
                }
                .padding(.vertical, 6)
            }
        } header: {
            Text("Invite someone")
        } footer: {
            Text(role == "guest" ? "Guests see only the pages chosen here, and open doors with the household PIN when one is set in Doors and alarm. The link works once and lasts a week." : "Members share everything. The link works once and lasts a week.")
        }
        if !settings.invites.isEmpty {
            Section("Waiting to be accepted") {
                ForEach(settings.invites) { item in
                    Text("\(item.role == "member" ? "Member" : "Guest") invite · expires \((ISO8601.parse(item.expiresAt) ?? Date()).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))")
                        .swipeActions {
                            Button("Revoke", role: .destructive) {
                                Task { await model.send("household/invites", "DELETE", ["code": .string(item.code)]) { $0.invites.removeAll { $0.code == item.code } } }
                            }
                        }
                }
            }
        }
    }

    private func invite() {
        let role = role, pages = guestPages
        guard role == "member" || !pages.isEmpty else { model.error = "Choose at least one page for the guest."; return }
        var body: [String: JSONValue] = ["role": .string(role)]
        if role == "guest" { body["pages"] = .array(pages.map(JSONValue.string)) }
        let demoCode = String(UUID().uuidString.prefix(12)).lowercased()
        Task {
            let reply = await model.send("household/invites", "POST", body) {
                $0.invites.append(.init(code: demoCode, role: role, expiresAt: ISO8601.string(Date().addingTimeInterval(7 * 86_400))))
            }
            guard let reply else { return }
            link = "\(model.demo ? "https://hearth.example.com" : app.server)/join/\(reply.code ?? demoCode)"
        }
    }

    private static func qr(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let image = filter.outputImage, let cg = CIContext().createCGImage(image, from: image.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

/// The pages a guest sees, as checkboxes.
private struct PageChoice: View {
    let pages: [HomeSettings.Named]
    let chosen: [String]
    let change: ([String]) -> Void

    var body: some View {
        ForEach(pages) { page in
            Toggle(page.name, isOn: Binding(get: { chosen.contains(page.id) }, set: { on in change(on ? chosen + [page.id] : chosen.filter { $0 != page.id }) }))
                .toggleStyle(CheckToggle())
        }
    }
}

private struct CheckToggle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square").foregroundStyle(configuration.isOn ? Color.accentColor : .secondary)
                configuration.label.foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
    }
}
