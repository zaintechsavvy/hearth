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
                    PageChoice(pages: settings?.pages ?? [], chosen: person.pages ?? [], onWallpaper: true) { next in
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

/// Makes a one-time invite link for a member or a guest, shown as a link and a QR code.
private struct InviteSheet: View {
    @Environment(SettingsModel.self) private var model
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var role = "member"
    @State private var pages: [String] = []
    @State private var link: String?
    @State private var busy = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            Form {
                if let link {
                    Section {
                        if let qr = Self.qr(link) {
                            Image(uiImage: qr).interpolation(.none).resizable().scaledToFit().padding(10)
                                .background(.white, in: .rect(cornerRadius: 12, style: .continuous))
                                .frame(maxWidth: 200)
                                .frame(maxWidth: .infinity)
                                .listRowBackground(Color.clear)
                                .accessibilityLabel("QR code for the invite link")
                        }
                    }
                    Section {
                        Text(link).font(.callout).textSelection(.enabled)
                        ShareLink(item: link) { Label("Share Link", systemImage: "square.and.arrow.up") }
                        Button(copied ? "Copied" : "Copy Link", systemImage: copied ? "checkmark" : "doc.on.doc") { UIPasteboard.general.string = link; copied = true; Haptics.success() }
                    } footer: {
                        Text("Works once, for a week.")
                    }
                } else {
                    Section {
                        Picker("Invite As", selection: $role) {
                            Text("Member").tag("member")
                            Text("Guest").tag("guest")
                        }
                        .pickerStyle(.segmented)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                    } footer: {
                        Text(role == "guest" ? "Guests see only the pages you choose, and open doors with the household PIN when one is set." : "Members share everything.")
                    }
                    if role == "guest" { PageChoice(pages: model.settings?.pages ?? [], chosen: pages) { pages = $0 } }
                    ErrorSection()
                }
            }
            .calmChange(role)
            .calmChange(link)
            .calmChange(model.error)
            .navigationTitle("Invite Someone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if link == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.error = nil; dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        if busy { ProgressView() } else { Button("Create") { invite() }.disabled(role == "guest" && pages.isEmpty) }
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
            .onAppear { pages = model.settings?.pages.prefix(1).map(\.id) ?? [] }
        }
    }

    private func invite() {
        let role = role, pages = pages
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

/// The pages a guest sees, ticked in a list. At least one stays ticked.
private struct PageChoice: View {
    let pages: [HomeSettings.Named]
    let chosen: [String]
    var onWallpaper = false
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
            if onWallpaper { GlassHeader("Pages They See") } else { Text("Pages They See") }
        }
    }
}
