import SwiftUI

/// Signing in, or creating an account, on the Hearth the previous step reached. A new account gets its name in the
/// first run, so this asks only for an email and a password.
struct SignInView: View {
    let server: URL
    var back: () -> Void = {}
    @Environment(AppModel.self) private var app
    @State private var creating = false
    @State private var email = ""
    @State private var password = ""
    @State private var revealed = false
    @State private var busy = false
    @State private var error: String?
    @FocusState private var field: Field?

    private enum Field { case email, password }

    var body: some View {
        OnboardingPage(back: back) {
            OnboardingCard(title: creating ? "Create your account" : "Sign in", detail: server.host() ?? server.absoluteString) {
                VStack(alignment: .leading, spacing: 14) {
                    OnboardingField(title: "Email", text: $email, content: .username, keyboard: .emailAddress)
                        .focused($field, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { field = .password }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Password").font(.subheadline.weight(.medium))
                        HStack {
                            Group {
                                if revealed { TextField("", text: $password) } else { SecureField("", text: $password) }
                            }
                            .textContentType(creating ? .newPassword : .password)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($field, equals: .password)
                            .submitLabel(.go)
                            .onSubmit(submit)
                            .accessibilityLabel("Password")
                            Button(revealed ? "Hide password" : "Show password", systemImage: revealed ? "eye.slash" : "eye") { revealed.toggle() }
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.secondary)
                        }
                        .fieldBox()
                        if creating { PasswordRules(password: password).transition(.opacity) }
                    }
                }

                if let error {
                    Label(error, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true).transition(.opacity)
                }

                Button(action: submit) {
                    Text(busy ? (creating ? "Creating your account" : "Signing in") : creating ? "Create account" : "Sign in").contentTransition(.opacity).onboardingButton()
                }
                .buttonStyle(.plain)
                .opacity(canSubmit ? 1 : 0.4)
                .disabled(!canSubmit)
                .accessibilityIdentifier("signInSubmit")

                HStack(spacing: 4) {
                    Text(creating ? "Already have an account?" : "New to Hearth?").foregroundStyle(.secondary)
                    Button(creating ? "Sign in" : "Create an account") {
                        withAnimation(Motion.reduced(Motion.spring)) { creating.toggle() }
                        error = nil
                    }
                    .foregroundStyle(.primary)
                    .underline()
                }
                .font(.subheadline)
                .frame(maxWidth: .infinity)
            }
            .animation(Motion.fade, value: error)
        }
        #if DEBUG
        .task {
            let defaults = UserDefaults.standard
            guard let email = defaults.string(forKey: "signInEmail"), let password = defaults.string(forKey: "signInPassword") else { return }
            self.email = email
            self.password = password
            submit(defaults.string(forKey: "signInServer").flatMap(APIClient.normalize))
        }
        #endif
    }

    private var canSubmit: Bool { !busy && !email.isEmpty && !password.isEmpty && (!creating || PasswordRules.strong(password)) }

    private func submit() { submit(nil) }

    private func submit(_ override: URL?) {
        guard canSubmit else { return }
        busy = true
        error = nil
        Task {
            do { try await app.signIn(server: override ?? server, creating: creating, email: email, password: password) } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}

/// The web's password strength: what makes a good password, ticked off as it is typed.
private struct PasswordRules: View {
    let password: String

    private static func checks(_ password: String) -> [(String, Bool)] {
        [
            ("At least 10 characters", password.count >= 10),
            ("Upper and lower case letters", password.contains(where: \.isUppercase) && password.contains(where: \.isLowercase)),
            ("A number or a symbol", password.contains { $0.isNumber || $0.isPunctuation || $0.isSymbol }),
        ]
    }

    static func strong(_ password: String) -> Bool {
        let met = checks(password)
        return met[0].1 && met.filter(\.1).count >= 2
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Self.checks(password), id: \.0) { rule, met in
                Label(rule, systemImage: met ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(met ? Color.primary : .secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .font(.footnote)
        .padding(.top, 2)
        .animation(.smooth(duration: 0.2), value: password)
    }
}
