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
    let done: () -> Void
    @Environment(AppModel.self) private var app
    @State private var name = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        OnboardingPage {
            OnboardingCard(title: "What should we call you?", detail: "Hearth greets you by name on Home.") {
                Text(trimmed.isEmpty ? Greeting.words() : "\(Greeting.words()), \(trimmed.split(separator: " ").first.map(String.init) ?? trimmed)")
                    .font(.title3)
                    .foregroundStyle(trimmed.isEmpty ? .secondary : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.interpolate)
                    .animation(Motion.fade, value: trimmed)
                    .accessibilityLabel("Preview")
                    .accessibilityValue(trimmed.isEmpty ? Greeting.words() : "\(Greeting.words()), \(trimmed)")
                OnboardingField(title: "Name", text: $name, content: .givenName, capitalization: .words)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(save)
                if let error {
                    Label(error, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true).transition(.opacity)
                }
                VStack(spacing: Space.xxs) {
                    Button(action: save) { Text(busy ? "Saving" : "Continue").contentTransition(.opacity).onboardingButton() }
                        .buttonStyle(.plain)
                        .opacity(trimmed.isEmpty || busy ? 0.4 : 1)
                        .disabled(trimmed.isEmpty || busy)
                        .accessibilityIdentifier("nameContinue")
                    OnboardingLater(action: done).disabled(busy)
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
