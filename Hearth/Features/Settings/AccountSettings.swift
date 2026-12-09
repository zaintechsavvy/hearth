import SwiftUI

/// Who is signed in: change the password, sign out, or delete the account and everything it keeps on this Hearth.
struct AccountSettings: View {
    @Environment(AppModel.self) private var app
    @Environment(HomeStore.self) private var store
    @State private var changing = false
    @State private var deleting = false
    @State private var signingOut = false

    var body: some View {
        SettingsPage(title: "Account", description: store.isDemo ? "The demo home lives on this device." : "Sign out, change your password, or delete your account.") {
            SettingsPanel {
                if let account = app.account {
                    StackedRow(title: account.name, meta: account.email) {
                        Button(store.isDemo ? "Leave the demo home" : "Sign out") { signingOut = true }.buttonStyle(.settings())
                    }
                }
                if store.isDemo {
                    PanelRow(title: "Your own Hearth", meta: "Sign in to your own Hearth to change a password or delete an account.")
                } else {
                    PanelRow(title: "Password", meta: "At least 10 characters. Other devices stay signed in.") {
                        Button("Change password") { changing = true }.buttonStyle(.settings())
                    }
                    PanelRow(title: "Delete account", meta: "Removes your connections, cameras, and preferences from this Hearth.") {
                        Button("Delete account") { deleting = true }.buttonStyle(.settings(.danger))
                    }
                }
            }
        }
        .confirmationDialog(store.isDemo ? "Leave the demo home?" : "Sign out of Hearth?", isPresented: $signingOut, titleVisibility: .visible) {
            Button(store.isDemo ? "Leave" : "Sign out") { Task { await app.signOut() } }
        }
        .sheet(isPresented: $changing) { PasswordSheet(mode: .change) }
        .sheet(isPresented: $deleting) { PasswordSheet(mode: .delete) }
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
                        SecureField("New password again", text: $again).textContentType(.newPassword)
                    }
                } footer: {
                    Text(mode == .change ? "At least \(Self.minimum) characters. Other devices stay signed in." : "Deleting your account removes your connections, cameras, and preferences from this Hearth. It cannot be undone.")
                }
                if let error { Section { Text(error).foregroundStyle(.red).font(.footnote) } }
                if done { Section { Label("Password changed", systemImage: "checkmark").foregroundStyle(.green) } }
            }
            .navigationTitle(mode == .change ? "Change password" : "Delete account")
            .navigationBarTitleDisplayMode(.inline)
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
