import SwiftUI

/// On iPad, whether it is someone's own or a display on the wall, which the first run turns into wall tablet mode once it
/// ends. Personal is chosen until Wall display is.
struct WallStep: View {
    @Binding var wall: Bool
    let back: (() -> Void)?
    let done: () -> Void

    var body: some View {
        OnboardingPage(
            symbol: .system("ipad.landscape"),
            title: "Will this iPad live on a wall?",
            subtitle: "It stays on, dims at night and rests as a clock.",
            back: back,
            primary: OnboardingAction(title: "Continue", id: "wallContinue") {
                Haptics.tap()
                done()
            }
        ) {
            VStack(spacing: Space.xs) {
                OnboardingGroup {
                    choice("Personal", symbol: "person", line: "An iPad of your own", wall: false)
                    choice("Wall display", symbol: "person.2", line: "Shared by the household", wall: true)
                }
                OnboardingNote("You can change this in Settings.")
            }
        }
    }

    private func choice(_ title: String, symbol: String, line: String, wall value: Bool) -> some View {
        let selected = wall == value
        return Button {
            withAnimation(Motion.fade) { wall = value }
        } label: {
            OnboardingRow(symbol: symbol, title: title, detail: line, accessory: selected ? .check : nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(value ? "wallDisplay" : "wallPersonal")
    }
}
