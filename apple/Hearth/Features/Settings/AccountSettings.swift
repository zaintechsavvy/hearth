import SwiftUI

/// Who is signed in: change the password, sign out, or delete the account and everything it keeps on this Hearth.
struct AccountSettings: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @State private var changing = false
    @State private var deleting = false
    @State private var leaving = false
    @State private var signingOut = false
    @State private var away = ""
    @State private var editingAway = false
    @Environment(\.scenePhase) private var phase
    @ScaledMetric(relativeTo: .largeTitle) private var side = 76.0

    private var server: String {
        guard !store.isDemo else { return "Demo" }
        guard let url = URL(string: app.server), let host = url.host() else { return app.server }
        return url.port.map { "\(host):\($0)" } ?? host
    }

    var body: some View {
        GlassForm {
            if let account = app.account {
                Section {
                    VStack(spacing: Space.s) {
                        ShuffledAvatar(account: account, side: side)
                        VStack(spacing: 2) {
                            Text(account.name).font(.title2.weight(.semibold))
                            Text(account.email).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .multilineTextAlignment(.center)
                        .accessibilityElement(children: .combine)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.s)
                    .listRowBackground(Color.clear)
                }
            }
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Server")
                    Text(store.isDemo ? server : app.server).font(.subheadline).foregroundStyle(.secondary).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .contextMenu {
                    if !store.isDemo { Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = app.server } }
                }
                if !store.isDemo {
                    ConnectionTest(label: "Home", address: app.server)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: Space.xs) {
                            Text("Away")
                            if app.awayFound && away == app.away { Text("Found automatically").font(.caption).foregroundStyle(.secondary) }
                        }
                        TextField("Away", text: Binding(get: { away }, set: { away = $0; editingAway = true }), prompt: Text("Optional"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .keyboardType(.URL)
                            .textContentType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit(saveAway)
                    }
                    if editingAway {
                        Button(away.isEmpty ? "Remove Away address" : "Save Away address", action: saveAway)
                            .disabled(!away.isEmpty && APIClient.normalize(away) == nil)
                    }
                    ConnectionTest(label: "Away", address: away)
                    if HearthProbe.usesTailscale(APIClient.normalize(away)) { TailscaleHelp() }
                }
            } footer: {
                if !store.isDemo { GlassFooter("Away is optional. Hearth tries Home first, then Away. Use the full address that opens Hearth over your VPN or HTTPS.") }
            }
            Section {
                if !store.isDemo { Button("Change Password") { changing = true } }
                Button(store.isDemo ? "Leave Demo Home" : "Sign Out") { Haptics.tap(); leaving = true }
                    .disabled(signingOut)
                    .confirmationDialog(store.isDemo ? "Leave the demo home?" : "Sign out of Hearth?", isPresented: $leaving, titleVisibility: .visible) {
                        Button(store.isDemo ? "Leave" : "Sign Out", role: .destructive) {
                            signingOut = true
                            Task { await app.signOut(); signingOut = false }
                        }
                    } message: {
                        if store.isDemo { Text("Changes you made to it are not kept.") }
                    }
                if !store.isDemo { Button("Delete Account") { deleting = true } }
            } footer: {
                if store.isDemo { GlassFooter("Sign in to your own Hearth to manage an account.") }
            }
            .foregroundStyle(.primary)
            .listRowInsets(.vertical, Space.xxs)
        }
        .calmChange(app.account)
        .onAppear { if !editingAway { away = app.away } }
        .onChange(of: app.away) { old, new in if !editingAway && away == old { away = new } }
        .onDisappear { if !away.isEmpty { saveAway() } }
        .onChange(of: phase) { _, phase in if phase == .background && !away.isEmpty { saveAway() } }
        .sheet(isPresented: $changing) { PasswordSheet(mode: .change) }
        .sheet(isPresented: $deleting) { PasswordSheet(mode: .delete) }
    }

    private func saveAway() {
        guard editingAway, !store.isDemo else { return }
        let url = APIClient.normalize(away)
        guard away.isEmpty || url != nil else { return }
        editingAway = false
        guard url?.absoluteString ?? "" != app.away else { return }
        app.remember(away: url)
        away = url?.absoluteString ?? ""
        if url == nil { Task { await app.checkAway() } }
    }
}

/// Your avatar, its colours shuffled by a tap and kept on this device.
private struct ShuffledAvatar: View {
    let account: Account
    let side: CGFloat
    @AppStorage private var stored: String

    init(account: Account, side: CGFloat) {
        self.account = account
        self.side = side
        _stored = AppStorage(wrappedValue: "", AvatarChoice.key(account.email))
    }

    var body: some View {
        Button {
            Haptics.tap()
            withAnimation(.smooth) { stored = AvatarChoice(seed: AvatarChoice(stored: stored).seed + 1).stored }
        } label: {
            AvatarArt(name: account.name, choice: AvatarChoice(stored: stored))
                .frame(width: side, height: side)
                .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Shuffle Avatar Colours")
    }
}

private struct PasswordSheet: View {
    enum Mode { case change, delete }
    let mode: Mode
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var next = ""
    @State private var again = ""
    @State private var busy = false
    @State private var error: String?
    @State private var done = false

    private static let minimum = 10

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(mode == .change ? "Current password" : "Password", text: $current).textContentType(.password)
                    if mode == .change {
                        SecureField("New password", text: $next).textContentType(.newPassword)
                        SecureField("Confirm new password", text: $again).textContentType(.newPassword)
                    }
                } footer: {
                    Text(mode == .change ? "At least \(Self.minimum) characters. Other devices stay signed in." : "Removes your connections, cameras and preferences from this Hearth. This cannot be undone.")
                }
                if let error { Section { Label(error, systemImage: "exclamationmark.circle") } }
                if done { Section { Label("Password changed", systemImage: "checkmark.circle.fill").foregroundStyle(.green) } }
            }
            .navigationTitle(mode == .change ? "Change Password" : "Delete Account")
            .navigationBarTitleDisplayMode(.inline)
            .calmChange([error, done ? "done" : nil])
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(mode == .change ? "Save" : "Delete", role: mode == .delete ? .destructive : nil) { submit() }
                        .disabled(busy || current.isEmpty || (mode == .change && next.isEmpty))
                }
            }
        }
    }

    private func submit() {
        if mode == .change {
            guard next.count >= Self.minimum else { error = "Use at least \(Self.minimum) characters."; return }
            guard next == again else { error = "The new passwords do not match."; return }
        }
        guard let client = app.client else { return }
        busy = true
        Task {
            do {
                if mode == .change {
                    try await client.changePassword(from: current, to: next)
                    done = true
                    error = nil
                    Haptics.success()
                    try? await Task.sleep(for: .seconds(1))
                    dismiss()
                } else {
                    try await client.deleteAccount(password: current)
                    app.store?.deleteLocalAppleHome()
                    await app.signOut()
                }
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}
