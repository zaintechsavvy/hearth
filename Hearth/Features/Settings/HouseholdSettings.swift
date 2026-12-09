import CoreImage.CIFilterBuiltins
import SwiftUI

/// Who shares this home. Owners invite members and guests, choose what guests see, and remove people; members can leave.
struct HouseholdSettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @State private var role = "member"
    @State private var guestPages: [String] = []
    @State private var link: String?
    @State private var copied = false

    var body: some View {
        Group {
            if let settings = model.settings {
                if settings.owner { owner(settings) } else { member(settings) }
            } else {
                SettingsPage(title: "Household") { SettingsPanel { ProgressView().frame(maxWidth: .infinity, minHeight: 120) } }
            }
        }
        .onAppear { guestPages = model.settings?.pages.prefix(1).map(\.id) ?? [] }
    }

    private func member(_ settings: HomeSettings) -> some View {
        let first = settings.ownerName.split(separator: " ").first.map(String.init) ?? settings.ownerName
        return SettingsPage(title: "Household") {
            SettingsPanel {
                PanelRow(icon: "person.2", title: "You share \(first)'s home", meta: "Leave to go back to your own dashboard and devices.") {
                    ConfirmButton(label: "Leave", prompt: "Leave \(first)'s home?") { await model.send("household/leave", "POST") }
                }
            }
            SettingsError()
        }
    }

    private func owner(_ settings: HomeSettings) -> some View {
        SettingsPage(title: "Household", description: "Invite the people you live with.") {
            SettingsPanel {
                ForEach(settings.members) { person in
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 16) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 8) {
                                    Text(person.name).font(.callout.weight(.medium))
                                    SettingsBadge(text: person.role == "member" ? "Member" : "Guest", tone: person.role == "member" ? .info : .neutral)
                                }
                                Text(person.email).font(.subheadline).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            ConfirmButton(label: "Remove", prompt: "Remove \(person.name.split(separator: " ").first.map(String.init) ?? person.name)?") {
                                await model.send("household/members", "DELETE", ["id": .string(person.id)]) { $0.members.removeAll { $0.id == person.id } }
                            }
                        }
                        if person.role == "guest" {
                            PageChoice(pages: settings.pages, chosen: person.pages ?? []) { next in
                                guard !next.isEmpty else { return }
                                Task { await model.send("household/members", "PATCH", ["id": .string(person.id), "pages": .array(next.map(JSONValue.string))]) { s in s.members = s.members.map { $0.id == person.id ? HomeSettings.Member(id: $0.id, name: $0.name, email: $0.email, role: $0.role, pages: next) : $0 } } }
                            }
                        }
                    }
                    .rowInsets()
                }
                StackedRow(title: "Invite someone", meta: role == "guest" ? "Guests see only the pages chosen here, and open doors with the household PIN when one is set. The link works once and lasts a week." : "Members share everything. The link works once and lasts a week.") {
                    SegmentedChoice(options: [("member", "Member"), ("guest", "Guest")], selection: $role)
                    if role == "guest" { PageChoice(pages: settings.pages, chosen: guestPages) { guestPages = $0 } }
                    Button("Make an invite link") { invite() }
                        .buttonStyle(.settings())
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    if let link {
                        HStack(spacing: 16) {
                            if let qr = Self.qr(link) {
                                Image(uiImage: qr).interpolation(.none).resizable().padding(6).frame(width: 96, height: 96)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(.white))
                                    .accessibilityLabel("QR code for the invite link")
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                Text(link).font(.caption.monospaced()).textSelection(.enabled)
                                HStack(spacing: 8) {
                                    ShareLink(item: link) { Label("Share", systemImage: "square.and.arrow.up") }.buttonStyle(.settings(small: true))
                                    Button(copied ? "Copied" : "Copy link", systemImage: "doc.on.doc") { UIPasteboard.general.string = link; copied = true }.buttonStyle(.settings(small: true))
                                }
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(SettingsInk.well))
                    }
                }
                if !settings.invites.isEmpty {
                    StackedRow(title: "Waiting to be accepted") {
                        ForEach(settings.invites) { item in
                            HStack {
                                Text("\(item.role == "member" ? "Member" : "Guest") invite · expires \((ISO8601.parse(item.expiresAt) ?? Date()).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                ConfirmButton(label: "Revoke", prompt: "Revoke this invite?") {
                                    await model.send("household/invites", "DELETE", ["code": .string(item.code)]) { $0.invites.removeAll { $0.code == item.code } }
                                }
                            }
                        }
                    }
                }
            }
            SettingsError()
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
            copied = false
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
        FlowLayout(spacing: 16) {
            ForEach(pages) { page in
                Toggle(page.name, isOn: Binding(get: { chosen.contains(page.id) }, set: { on in change(on ? chosen + [page.id] : chosen.filter { $0 != page.id }) }))
                    .toggleStyle(CheckToggle())
            }
        }
    }
}
