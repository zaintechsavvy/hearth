import SwiftUI

/// Signing in, or creating an account, on the web's glass card. The address stays on this app's Hearth until "Use
/// another Hearth" asks for one.
struct SignInView: View {
    var back: () -> Void = {}
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var server = AppModel.defaultServer
    @State private var name = ""
    @State private var creating = false
    @State private var email = ""
    @State private var password = ""
    @State private var revealed = false
    @State private var busy = false
    @State private var error: String?
    @State private var choosingServer = false
    @FocusState private var field: Field?

    private enum Field { case server, name, email, password }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: Space.xl)
                card
                    .dynamicTypeSize(sizeClass == .regular ? .xLarge ... .accessibility5 : .xSmall ... .accessibility5)
                    .frame(maxWidth: sizeClass == .regular ? 520 : 440)
                Spacer(minLength: Space.xl)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .containerRelativeFrame(.vertical)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .top, spacing: 0) {
            Button {
                field = nil
                back()
            } label: {
                Image(systemName: "chevron.left").font(.title3.weight(.medium)).frame(width: 32, height: 32)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Back")
            .padding(.leading, Space.m)
            .padding(.top, Space.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
                Text(creating ? "Create your account" : "Sign in").font(.largeTitle.weight(.medium)).contentTransition(.opacity).accessibilityAddTraits(.isHeader)
                Text(creating ? "One account for every screen in your home." : "Welcome back to your home.")
                    .font(.subheadline).foregroundStyle(.secondary).contentTransition(.opacity)
            }

            VStack(alignment: .leading, spacing: 14) {
                if choosingServer {
                    VStack(alignment: .leading, spacing: 6) {
                        input("Hearth address", text: $server, focus: .server, content: .URL, keyboard: .URL)
                        if APIClient.normalize(server).map(Self.local) == true {
                            Text("Hearth will ask to find devices on your local network, so it can reach this address.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .transition(.opacity)
                        }
                    }
                }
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
                    .frame(maxWidth: .infinity, minHeight: sizeClass == .regular ? 56 : 50)
                    .background(Capsule().fill(Color(uiColor: .label)))
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .opacity(canSubmit ? 1 : 0.4)
            .disabled(!canSubmit)
            .accessibilityIdentifier("signInSubmit")

            VStack(spacing: 10) {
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
                if !choosingServer {
                    Button("Use another Hearth") {
                        withAnimation(Tiles.spring) { choosingServer = true }
                        field = .server
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(sizeClass == .regular ? Space.xl : Space.l)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.large))
        .animation(Motion.fade, value: error)
        .animation(Motion.fade, value: APIClient.normalize(server).map(Self.local))
    }

    /// An address only the local network reaches, which iOS asks about the first time Hearth connects to it.
    private static func local(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        let privateIP = parts.count == 4 && (parts[0] == 10 || parts[0] == 192 && parts[1] == 168 || parts[0] == 172 && (16...31).contains(parts[1]))
        return host.hasSuffix(".local") || host == "localhost" || privateIP
    }

    private var canSubmit: Bool { !busy && !email.isEmpty && !password.isEmpty && (!creating || (!name.isEmpty && PasswordRules.strong(password))) }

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

/// A text field on a glass card: near white in light, a faint lift in dark, with a hairline edge.
struct GlassField: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.field, style: .continuous)
        content
            .padding(.horizontal, 16)
            .frame(minHeight: sizeClass == .regular ? 56 : 50)
            .background(shape.fill(scheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.75)))
            .overlay(shape.strokeBorder(.primary.opacity(0.1)))
    }
}

extension View {
    func fieldBox() -> some View { modifier(GlassField()) }
}
