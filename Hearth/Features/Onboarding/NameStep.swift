import SwiftUI

/// The time of day's greeting, as Home's header says it.
enum Greeting {
    static func words(_ date: Date = WallClock.now) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        return hour < 5 ? "Good evening" : hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
    }
}

/// The one question the first run asks: a name for Home's greeting, previewed as it is typed and saved to the account.
struct NameStep: View {
    let back: (() -> Void)?
    let done: () -> Void
    @Environment(AppModel.self) private var app
    @State private var name = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }
    private var greeting: String {
        trimmed.isEmpty ? Greeting.words() : "\(Greeting.words()), \(trimmed.split(separator: " ").first.map(String.init) ?? trimmed)"
    }

    var body: some View {
        OnboardingPage(
            symbol: .system("hand.wave"),
            title: "What should we call you?",
            subtitle: "Hearth greets you by name on Home.",
            back: back,
            primary: OnboardingAction(title: busy ? "Saving" : "Continue", id: "nameContinue", enabled: !trimmed.isEmpty && !busy, action: save),
            secondary: OnboardingAction(title: "Not now", id: "onboardingLater", enabled: !busy, action: done)
        ) {
            VStack(spacing: Space.xs) {
                OnboardingGroup {
                    OnboardingField(title: "Name", text: $name, content: .givenName, capitalization: .words)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                }
                if let error {
                    OnboardingNote(error, error: true)
                } else {
                    OnboardingNote("Home will say \u{201C}\(greeting).\u{201D}")
                        .contentTransition(.interpolate)
                        .animation(Motion.fade, value: trimmed)
                        .accessibilityLabel("Preview")
                        .accessibilityValue(trimmed.isEmpty ? Greeting.words() : "\(Greeting.words()), \(trimmed)")
                }
            }
            .animation(Motion.fade, value: error)
        }
        .onAppear {
            if app.named, let account = app.account { name = account.name }
            focused = true
        }
    }

    private func save() {
        guard !trimmed.isEmpty, !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                try await app.rename(trimmed)
                focused = false
                done()
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}
