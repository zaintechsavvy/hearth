import CoreImage.CIFilterBuiltins
import SwiftUI

/// Who shares this home. Owners invite members and guests, choose what guests see, and remove people; members can leave.
struct HouseholdSettings: View {
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @State private var inviting = false
    @State private var joining = false
    @State private var inviteText = ""

    var body: some View {
        GlassForm {
            if let settings = model.settings {
                if settings.owner { owner(settings) } else { member(settings) }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            ErrorSection()
        }
        .calmChange(model.settings)
        .sheet(isPresented: $inviting) { InviteSheet().environment(model) }
        .alert("Join a Home", isPresented: $joining) {
            TextField("Invite link or code", text: $inviteText).textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Cancel", role: .cancel) { inviteText = "" }
            Button("Join") { join() }
        } message: {
            Text("Paste the link or code you were sent.")
        }
        .onChange(of: app.joinOutcome?.joined) { _, joined in if joined == true { Task { await model.load() } } }
    }

    @ViewBuilder private func member(_ settings: HomeSettings) -> some View {
        let first = settings.ownerName.split(separator: " ").first.map(String.init) ?? settings.ownerName
        Section {
            LabeledContent("Owner", value: settings.ownerName)
            LabeledContent("You Are", value: settings.role == "guest" ? "Guest" : "Member")
        }
        Section {
            DestructiveButton(title: "Leave \(first)'s Home", question: "Leave \(first)'s home?", message: "You go back to your own dashboard and devices.", confirm: "Leave") {
                await model.send("household/leave", "POST")
            }
        }
    }

    private func join() {
        if let link = HearthLink(inviteText, bareCode: true), case .join = link { app.open(link) } else { app.joinOutcome = (false, "That isn't an invite link or code.") }
        inviteText = ""
    }

    private func person(_ name: String, detail: String?, id: String?) -> some View {
        HStack(spacing: Space.s) {
            Avatar(name: name, id: id).frame(width: 32, height: 32)
            TwoLine(title: name, detail: detail)
        }
    }

    @ViewBuilder private func owner(_ settings: HomeSettings) -> some View {
        Section {
            LabeledContent { Text("Owner") } label: { person(settings.ownerName, detail: app.account?.email, id: app.account?.email) }
            ForEach(settings.members) { person in
                NavigationLink { MemberPage(id: person.id) } label: {
                    LabeledContent { Text(person.role == "guest" ? "Guest" : "Member") } label: { self.person(person.name, detail: person.email, id: person.email == app.account?.email ? person.email : nil) }
                }
            }
            AddRow(title: "Invite Someone") { inviting = true }
        } header: {
            GlassHeader("People")
        } footer: {
            GlassFooter(settings.members.isEmpty ? "Invite the people you live with." : "Members share everything. Guests see only the pages you choose.")
        }
        if !model.demo {
            Section {
                Button("Join a Home with an Invite") { joining = true }.foregroundStyle(.primary)
            }
        }
        if !settings.invites.isEmpty {
            Section {
                ForEach(settings.invites) { invite in
                    let role = invite.role == "member" ? "Member" : "Guest"
                    let expires = (ISO8601.parse(invite.expiresAt) ?? Date()).formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
                    NavigationLink {
                        ItemPage(title: "\(role) Invite", facts: [("Expires", expires)], remove: "Revoke Invite") {
                            await model.send("household/invites", "DELETE", ["code": .string(invite.code)]) { $0.invites.removeAll { $0.code == invite.code } } != nil
                        }
                    } label: {
                        LabeledContent("\(role) Invite", value: "Expires \(expires)")
                    }
                }
            } header: {
                GlassHeader("Waiting to Join")
            }
        }
    }
}

/// Someone in the household: who they are, which pages a guest sees, and removing them.
private struct MemberPage: View {
    let id: String
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let settings = model.settings
        if let person = settings?.members.first(where: { $0.id == id }) {
            let first = person.name.split(separator: " ").first.map(String.init) ?? person.name
            GlassForm {
                Section {
                    LabeledContent("Email") { Text(person.email).textSelection(.enabled) }
                    LabeledContent("Role", value: person.role == "guest" ? "Guest" : "Member")
                }
                if person.role == "guest" {
                    PageChoice(pages: settings?.pages ?? [], chosen: person.pages ?? []) { next in
                        Task {
                            await model.send("household/members", "PATCH", ["id": .string(person.id), "pages": .array(next.map(JSONValue.string))]) { s in
                                s.members = s.members.map { $0.id == person.id ? HomeSettings.Member(id: $0.id, name: $0.name, email: $0.email, role: $0.role, pages: next) : $0 }
                            }
                        }
                    }
                }
                Section {
                    DestructiveButton(title: "Remove from Home", question: "Remove \(first)?", message: "\(first) loses access to this home.", confirm: "Remove") {
                        if await model.send("household/members", "DELETE", ["id": .string(person.id)], demo: { $0.members.removeAll { $0.id == person.id } }) != nil { dismiss() }
                    }
                }
                ErrorSection()
            }
            .calmChange(model.settings)
            .glassTitle(person.name)
        }
    }
}

/// Makes a one-time invite link for a member or a guest, shown as a link and a QR code, in a sheet as tall as what it shows.
private struct InviteSheet: View {
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var role = "member"
    @State private var pages: [String] = []
    @State private var link: String?
    @State private var busy = false
    @State private var copied = false
    @State private var height: CGFloat = 420

    private static let well = RoundedRectangle(cornerRadius: 18, style: .continuous)

    private var address: InviteAddress { model.demo ? InviteAddress(base: "https://hearth.example.com") : InviteAddress(server: app.server, away: app.away) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let link { created(link) } else { choosing }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle(link == nil ? "Invite Someone" : role == "guest" ? "Guest Invite" : "Member Invite")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if link == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { model.error = nil; dismiss() } }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() }.accessibilityIdentifier("invite-done") }
                }
            }
            .onAppear { pages = model.settings?.pages.prefix(1).map(\.id) ?? [] }
        }
        .presentationDetents([.height(height + 112)])
        .presentationDragIndicator(.hidden)
        .animation(.smooth, value: role)
        .animation(.smooth, value: link)
    }

    @ViewBuilder private var choosing: some View {
        VStack(spacing: 10) {
            card("member", symbol: "person.2.fill", title: "Member", detail: "Shares everything at home.")
            card("guest", symbol: "person.badge.key.fill", title: "Guest", detail: "Sees only the pages you choose.\nOpens doors with the household PIN.")
        }
        if role == "guest" {
            VStack(alignment: .leading, spacing: 8) {
                Text("Pages They See").font(.footnote.weight(.medium)).foregroundStyle(.secondary).padding(.leading, 4)
                guestPages
            }
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
        if let hint = address.note { noteView(hint) }
        if let error = model.error {
            Label(error, systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
        }
        Button { invite() } label: {
            Group { if busy { ProgressView() } else { Text("Create Invite Link") } }.frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .tint(.primary)
        .foregroundStyle(Color(uiColor: .systemBackground))
        .controlSize(.large)
        .disabled(busy || role == "guest" && pages.isEmpty)
        .accessibilityIdentifier("create-invite")
    }

    private func card(_ value: String, symbol: String, title: String, detail: String) -> some View {
        let selected = role == value
        return Button {
            Haptics.tick()
            role = value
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
        .accessibilityIdentifier("invite-\(value)")
    }

    @ViewBuilder private func created(_ link: String) -> some View {
        if let qr = Self.qr(link) {
            Image(uiImage: qr).interpolation(.none).resizable().scaledToFit().padding(10)
                .background(.white, in: .rect(cornerRadius: 14, style: .continuous))
                .frame(width: 180, height: 180)
                .padding(.top, 4)
                .accessibilityLabel("QR code for the invite link")
        }
        Text(link).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).textSelection(.enabled)
        HStack(spacing: 10) {
            ShareLink(item: link) { Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
            Button { UIPasteboard.general.string = link; copied = true; Haptics.success() } label: {
                Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc").frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        Text("Works once, for a week.").font(.footnote).foregroundStyle(.secondary)
        if let hint = address.note { noteView(hint) }
    }

    /// The pages a guest sees, ticked in a list. At least one stays ticked.
    private var guestPages: some View {
        let all = model.settings?.pages ?? []
        return VStack(spacing: 0) {
            ForEach(all) { page in
                let on = pages.contains(page.id)
                if page.id != all.first?.id { Divider().padding(.leading, 16) }
                Button {
                    let next = on ? pages.filter { $0 != page.id } : pages + [page.id]
                    if !next.isEmpty { Haptics.tick(); pages = next }
                } label: {
                    HStack {
                        Text(page.name)
                        Spacer()
                        Image(systemName: "checkmark").font(.body.weight(.semibold)).opacity(on ? 1 : 0)
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 48)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .background(Self.well.fill(Color.primary.opacity(0.05)))
    }

    private func noteView(_ note: InviteAddress.Note) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(note.title).font(.footnote.weight(.medium)).foregroundStyle(.primary)
                Text(note.detail).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } icon: {
            Image(systemName: note.symbol).foregroundStyle(.orange)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Self.well.fill(Color.orange.opacity(0.12)))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("invite-note")
    }

    private func invite() {
        let role = role, pages = pages, base = address.base
        var body: [String: JSONValue] = ["role": .string(role)]
        if role == "guest" { body["pages"] = .array(pages.map(JSONValue.string)) }
        let demoCode = String(UUID().uuidString.prefix(12)).lowercased()
        busy = true
        Task {
            let reply = await model.send("household/invites", "POST", body) {
                $0.invites.append(.init(code: demoCode, role: role, expiresAt: ISO8601.string(Date().addingTimeInterval(7 * 86_400))))
            }
            busy = false
            guard let reply else { return }
            link = "\(base)/join/\(reply.code ?? demoCode)"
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

/// Where an invite link points: the away address when one is set, since the person invited is rarely at home, else the
/// server's, with a note when either opens only for some people.
struct InviteAddress: Equatable {
    struct Note: Equatable {
        var symbol: String
        var title: String
        var detail: String
    }

    let base: String
    let note: Note?

    init(base: String, note: Note? = nil) {
        self.base = base
        self.note = note
    }

    init(server: String, away: String) {
        let base = (away.isEmpty ? server : away).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let host = URL(string: base)?.host()?.lowercased() ?? ""
        self.base = base
        if Self.isPrivate(host) {
            note = Note(symbol: "house.fill", title: "Only works on your home network",
                        detail: "Add an away address in Settings › Account, such as Nabu Casa or your own domain, so the link opens from anywhere.")
        } else if Self.isTailscale(host) {
            note = Note(symbol: "network", title: "Only for people on your tailnet",
                        detail: "This is your Tailscale address. For someone you have not shared your tailnet with, use Nabu Casa or your own domain as the away address.")
        } else {
            note = nil
        }
    }

    /// RFC 1918, loopback and link-local addresses, `.local` and other LAN-only names, and a bare host with no domain.
    static func isPrivate(_ host: String) -> Bool {
        if host.isEmpty || host == "localhost" || !host.contains(".") && !host.contains(":") { return true }
        if [".local", ".lan", ".home", ".internal", ".home.arpa"].contains(where: host.hasSuffix) { return true }
        if host.contains(":") { return host == "::1" || host.hasPrefix("fe80") || host.hasPrefix("fc") || host.hasPrefix("fd") }
        guard let octets = ipv4(host) else { return false }
        return octets[0] == 10 || octets[0] == 127 || octets[0] == 192 && octets[1] == 168 || octets[0] == 172 && (16...31).contains(octets[1])
            || octets[0] == 169 && octets[1] == 254
    }

    /// A MagicDNS name or an address in Tailscale's 100.64.0.0/10.
    static func isTailscale(_ host: String) -> Bool {
        if host.hasSuffix(".ts.net") { return true }
        guard let octets = ipv4(host) else { return false }
        return octets[0] == 100 && (64...127).contains(octets[1])
    }

    private static func ipv4(_ host: String) -> [Int]? {
        let octets = host.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard octets.count == 4, octets.allSatisfy({ $0.map { (0...255).contains($0) } ?? false }) else { return nil }
        return octets.compactMap(\.self)
    }
}

/// The pages a guest sees, ticked in a list. At least one stays ticked.
private struct PageChoice: View {
    let pages: [HomeSettings.Named]
    let chosen: [String]
    let change: ([String]) -> Void

    var body: some View {
        Section {
            ForEach(pages) { page in
                let on = chosen.contains(page.id)
                Button {
                    let next = on ? chosen.filter { $0 != page.id } : chosen + [page.id]
                    if !next.isEmpty { Haptics.tick(); change(next) }
                } label: {
                    LabeledContent(page.name) { if on { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint) } }
                        .foregroundStyle(.primary)
                }
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        } header: {
            GlassHeader("Pages They See")
        }
    }
}
