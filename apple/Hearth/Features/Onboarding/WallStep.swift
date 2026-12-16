import SwiftUI

/// On iPad, whether it is someone's own or a display on the wall, which the first run turns into wall tablet mode once it
/// ends. Personal is chosen until Wall display is.
struct WallStep: View {
    @Binding var wall: Bool
    let back: (() -> Void)?
    let done: () -> Void

    var body: some View {
        OnboardingPage(back: back) {
            OnboardingCard(title: "Will this iPad live on a wall?", detail: "A wall display stays on, dims at night, and rests as a clock between touches. You can change this in Settings.", width: 560) {
                HStack(spacing: Space.s) {
                    choice("Personal", symbol: "person", line: "An iPad of your own", wall: false)
                    choice("Wall display", symbol: "ipad.landscape", line: "Shared by the household", wall: true)
                }
                Button { Haptics.tap(); done() } label: { Text("Continue").onboardingButton() }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("wallContinue")
            }
        }
    }

    private func choice(_ title: String, symbol: String, line: String, wall value: Bool) -> some View {
        let selected = wall == value
        let shape = RoundedRectangle(cornerRadius: Radius.inside(Radius.large, padding: Space.l), style: .continuous)
        return Button {
            withAnimation(Motion.reduced(Motion.snappy)) { wall = value }
        } label: {
            VStack(alignment: .leading, spacing: Space.m) {
                Image(systemName: symbol).font(.system(size: 30, weight: .light)).frame(height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline.weight(.medium))
                    Text(line).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .bottomLeading)
            .padding(Space.m)
            .background(shape.fill(.primary.opacity(selected ? 0.08 : 0.03)))
            .overlay(shape.strokeBorder(.primary.opacity(selected ? 0.7 : 0.1), lineWidth: selected ? 1.5 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(value ? "wallDisplay" : "wallPersonal")
    }
}
