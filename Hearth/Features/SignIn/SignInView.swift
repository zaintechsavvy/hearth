import SwiftUI

struct SignInView: View {
    @Environment(AppModel.self) private var app
    @State private var server = AppModel.defaultServer
    @State private var name = ""
    @State private var creating = false
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var field: Field?

    private enum Field { case server, name, email, password }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 10) {
                    Image(systemName: "house")
                        .font(.system(size: 34, weight: .medium))
                        .frame(width: 76, height: 76)
                        .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    Text(creating ? "Make your Hearth account" : "Sign in to Hearth").font(.title.weight(.medium)).contentTransition(.interpolate)
                    Text(creating ? "Your home, rooms, and dashboard live on your Hearth server." : "Use the account you made on your Hearth server.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(.top, 60)

                VStack(spacing: 14) {
                    field("Hearth address", text: $server, focus: .server, content: .URL, keyboard: .URL)
                    if creating { field("Name", text: $name, focus: .name, content: .name, keyboard: .default) }
                    field("Email", text: $email, focus: .email, content: .username, keyboard: .emailAddress)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Password").font(.footnote.weight(.medium))
                        SecureField("", text: $password)
                            .textContentType(creating ? .newPassword : .password)
                            .focused($field, equals: .password)
                            .submitLabel(.go)
                            .onSubmit(submit)
                            .padding(14)
                            .glassEffect(.regular, in: .rect(cornerRadius: 16))
                    }
                }

                if let error {
                    Text(error).font(.footnote).foregroundStyle(.red).frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(spacing: 12) {
                    Button(action: submit) {
                        Text(busy ? (creating ? "Making your account" : "Signing in") : creating ? "Make my account" : "Sign in").font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.primary)
                    .controlSize(.large)
                    .disabled(busy || email.isEmpty || password.isEmpty || (creating && name.isEmpty))

                    Button { app.startDemo() } label: {
                        Text("Open the demo home").font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)

                    Button(creating ? "Have an account? Sign in" : "New to Hearth? Make an account") {
                        withAnimation(Tiles.spring) { creating.toggle() }
                        error = nil
                    }
                    .font(.subheadline)
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .onBackground()
        .background { Wallpaper(background: .lake, photo: nil) }
        #if DEBUG
        .task {
            let defaults = UserDefaults.standard
            guard let email = defaults.string(forKey: "signInEmail"), let password = defaults.string(forKey: "signInPassword") else { return }
            server = defaults.string(forKey: "signInServer") ?? server
            self.email = email
            self.password = password
            submit()
        }
        #endif
    }

    private func field(_ title: String, text: Binding<String>, focus: Field, content: UITextContentType, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.footnote.weight(.medium))
            TextField("", text: text)
                .textContentType(content)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($field, equals: focus)
                .submitLabel(.next)
                .onSubmit { field = focus == .server ? (creating ? .name : .email) : focus == .name ? .email : .password }
                .padding(14)
                .glassEffect(.regular, in: .rect(cornerRadius: 16))
        }
    }

    private func submit() {
        guard !busy, !email.isEmpty, !password.isEmpty else { return }
        if creating, password.count < 10 { error = "Use a password of at least 10 characters."; return }
        busy = true
        error = nil
        Task {
            do { try await app.signIn(server: server, name: creating ? name.trimmingCharacters(in: .whitespaces) : nil, email: email, password: password) } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}
