import SwiftUI

/// Who is signed in: change the password, sign out, or delete the account and everything it keeps on this Hearth.
struct AccountSettings: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @State private var changing = false
    @State private var deleting = false
    @ScaledMetric(relativeTo: .largeTitle) private var side = 76.0

    var body: some View {
        GlassForm {
            if let account = app.account {
                Section {
                    VStack(spacing: Space.s) {
                        Avatar(name: account.name, id: account.email).frame(width: side, height: side).shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                        VStack(spacing: 2) {
                            Text(account.name).font(.title2.weight(.semibold))
                            Text(account.email).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .multilineTextAlignment(.center)
                        .onBackground()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Space.s)
                    .accessibilityElement(children: .combine)
                    .listRowBackground(Color.clear)
                }
                AvatarPicker(account: account)
            }
            if !store.isDemo {
                Section {
                    Button { changing = true } label: { Label("Change Password", systemImage: "key") }
                }
            }
            Section {
                DestructiveButton(title: store.isDemo ? "Leave Demo Home" : "Sign Out", question: store.isDemo ? "Leave the demo home?" : "Sign out of Hearth?",
                                  message: store.isDemo ? "Changes you made to it are not kept." : nil, confirm: store.isDemo ? "Leave" : "Sign Out") { await app.signOut() }
                    .frame(maxWidth: .infinity)
            } footer: {
                if store.isDemo { GlassFooter("Sign in to your own Hearth to manage an account.") }
            }
            if !store.isDemo {
                Section {
                    Button("Delete Account", role: .destructive) { deleting = true }.frame(maxWidth: .infinity)
                }
            }
        }
        .calmChange(app.account)
        .sheet(isPresented: $changing) { PasswordSheet(mode: .change) }
        .sheet(isPresented: $deleting) { PasswordSheet(mode: .delete) }
    }
}

/// Choose how your avatar is drawn, and shuffle its colours, kept on this device.
private struct AvatarPicker: View {
    let account: Account
    @AppStorage private var stored: String
    @ScaledMetric(relativeTo: .body) private var side = 44.0

    init(account: Account) {
        self.account = account
        _stored = AppStorage(wrappedValue: "", AvatarChoice.key(account.email))
    }

    var body: some View {
        let choice = AvatarChoice(stored: stored, name: account.name)
        Section {
            HStack(spacing: Space.s) {
                ForEach(AvatarStyle.allCases) { style in
                    let chosen = choice.style == style
                    Button {
                        Haptics.tick()
                        withAnimation(.smooth) { stored = AvatarChoice(style: style, seed: choice.seed).stored }
                    } label: {
                        VStack(spacing: Space.xxs) {
                            AvatarArt(name: account.name, choice: AvatarChoice(style: style, seed: choice.seed))
                                .frame(width: side, height: side)
                                .padding(3)
                                .overlay(Circle().strokeBorder(chosen ? Color.primary : .clear, lineWidth: 2))
                            Text(style.title).font(.caption).foregroundStyle(chosen ? .primary : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(style.title)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            Button {
                Haptics.tick()
                withAnimation(.smooth) { stored = AvatarChoice(style: choice.style, seed: choice.seed + 1).stored }
            } label: {
                Label("Shuffle Colours", systemImage: "shuffle")
            }
        } header: {
            GlassHeader("Avatar")
        } footer: {
            GlassFooter("Kept on this device.")
        }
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
                if let error { Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red) } }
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
