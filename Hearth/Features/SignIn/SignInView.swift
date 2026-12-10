import SwiftUI

/// The web's sign-in card, led by the demo home, which needs no server or account.
struct SignInView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var server = AppModel.defaultServer
    @State private var name = ""
    @State private var creating = false
    @State private var email = ""
    @State private var password = ""
    @State private var revealed = false
    @State private var busy = false
    @State private var error: String?
    @State private var shown = false
    @State private var choosingServer = false
    @FocusState private var field: Field?

    private enum Field { case server, name, email, password }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Label("Hearth", systemImage: "house")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.top, 12)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 40)
                card
                    .frame(maxWidth: 440)
                    .frame(maxWidth: .infinity)
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : 12)
                Spacer(minLength: 40)
            }
            .padding(.horizontal, 20)
            .containerRelativeFrame(.vertical, alignment: .top)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .background { Wallpaper(background: .lake, photo: nil) }
        .onAppear { withAnimation(.smooth(duration: 0.5)) { shown = true } }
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

    private var card: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(creating ? "Make yourself at home" : "Welcome home").font(.largeTitle.bold()).contentTransition(.opacity)
                Text(creating ? "Create an account to start connecting your devices." : "Sign in to see your rooms, cameras, and climate.")
                    .font(.subheadline).foregroundStyle(.secondary).contentTransition(.opacity)
            }

            if !creating {
                Button { app.startDemo() } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "sparkles").font(.title3).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Try the demo home").font(.body.weight(.medium))
                            Text("No account needed.").font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(Space.m)
                    .contentShape(.rect(cornerRadius: Radius.inside(Radius.large, padding: Space.s)))
                }
                .buttonStyle(.plain)
                .background(.primary.opacity(0.06), in: .rect(cornerRadius: Radius.inside(Radius.large, padding: Space.s)))
                .accessibilityIdentifier("tryDemo")

                HStack(spacing: 12) {
                    line
                    Text("or sign in").font(.footnote).foregroundStyle(.secondary).fixedSize()
                    line
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                if choosingServer { input("Hearth address", text: $server, focus: .server, content: .URL, keyboard: .URL) }
                if creating { input("Name", text: $name, focus: .name, content: .name, keyboard: .default) }
                input("Email", text: $email, focus: .email, content: .username, keyboard: .emailAddress)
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
                    if creating { PasswordRules(password: password) }
                }
            }

            if let error {
                Label(error, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(.red).transition(.opacity)
            }

            Button(action: submit) {
                Text(busy ? (creating ? "Creating your account" : "Signing in") : creating ? "Create account" : "Sign in")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color(uiColor: .systemBackground))
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Capsule().fill(Color(uiColor: .label)))
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .opacity(canSubmit ? 1 : 0.4)
            .disabled(!canSubmit)

            HStack(spacing: 4) {
                Text(creating ? "Already have an account?" : "New to Hearth?").foregroundStyle(.secondary)
                Button(creating ? "Sign in" : "Create an account") {
                    withAnimation(Tiles.spring) { creating.toggle() }
                    error = nil
                }
                .foregroundStyle(.primary)
                .underline()
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity)

            if !choosingServer {
                Button {
                    withAnimation(Tiles.spring) { choosingServer = true }
                    field = .server
                } label: {
                    Text("Your own Hearth? \(Text("Use a different address").underline().foregroundStyle(.primary))").foregroundStyle(.secondary)
                }
                .font(.footnote)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
            }
        }
        .padding(Space.l)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.large))
        .animation(Motion.fade, value: error)
    }

    private var canSubmit: Bool { !busy && !email.isEmpty && !password.isEmpty && (!creating || (!name.isEmpty && PasswordRules.strong(password))) }

    private var line: some View { Rectangle().fill(.primary.opacity(0.12)).frame(height: 1) }

    private func input(_ title: String, text: Binding<String>, focus: Field, content: UITextContentType, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.medium))
            TextField("", text: text)
                .textContentType(content)
                .keyboardType(keyboard)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($field, equals: focus)
                .submitLabel(.next)
                .onSubmit { field = focus == .server ? (creating ? .name : .email) : focus == .name ? .email : .password }
                .accessibilityLabel(title)
                .fieldBox()
        }
    }

    private func submit() {
        guard canSubmit else { return }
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

private struct SignInField: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
        content
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .background(shape.fill(scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.75)))
            .overlay(shape.strokeBorder(.primary.opacity(0.1)))
    }
}

private extension View {
    func fieldBox() -> some View { modifier(SignInField()) }
}
