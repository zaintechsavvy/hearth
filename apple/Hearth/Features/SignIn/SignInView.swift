import SwiftUI

struct SignInView: View {
    @Environment(AppModel.self) private var app
    @State private var server = AppModel.defaultServer
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var field: Field?

    private enum Field { case server, email, password }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 10) {
                    Image(systemName: "house")
                        .font(.system(size: 34, weight: .medium))
                        .frame(width: 76, height: 76)
                        .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    Text("Sign in to Hearth").font(.title.weight(.medium))
                    Text("Use the account you made on your Hearth server.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(.top, 60)

                VStack(spacing: 14) {
                    field("Hearth address", text: $server, focus: .server, content: .URL, keyboard: .URL)
                    field("Email", text: $email, focus: .email, content: .username, keyboard: .emailAddress)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Password").font(.footnote.weight(.medium))
                        SecureField("", text: $password)
                            .textContentType(.password)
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
                        Text(busy ? "Signing in" : "Sign in").font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(.primary)
                    .controlSize(.large)
                    .disabled(busy || email.isEmpty || password.isEmpty)

                    Button { app.startDemo() } label: {
                        Text("Open the demo home").font(.headline.weight(.medium)).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { Wallpaper(background: .studio, photo: nil) }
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
                .onSubmit { field = focus == .server ? .email : .password }
                .padding(14)
                .glassEffect(.regular, in: .rect(cornerRadius: 16))
        }
    }

    private func submit() {
        guard !busy, !email.isEmpty, !password.isEmpty else { return }
        busy = true
        error = nil
        Task {
            do { try await app.signIn(server: server, email: email, password: password) } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}
