import SwiftUI

/// Where a press and hold to open the home has got to, kept by the view that draws it.
struct HoldState {
    var progress: Double = 0
    var hint = false
    var done = false
    var faded = false
    var confirming = false
    var pressedAt: Date?
    var heldAt: Date?

    static let tap = 0.25

    /// A tap shows how to act instead; VoiceOver, which cannot hold, asks first. The tap a parent view sees when a
    /// press is let go is ignored when that press was a hold.
    @MainActor mutating func tapped() {
        let now = Date()
        if let pressedAt, now.timeIntervalSince(pressedAt) >= Self.tap { return }
        if let heldAt, now.timeIntervalSince(heldAt) < 0.3 { return }
        if UIAccessibility.isVoiceOverRunning { confirming = true } else { hint = true }
    }
}

/// Opening the home in one deliberate press: held for `duration` it acts, let go early it rewinds, and a tap shows a hint.
/// Haptics build while it fills. The dashboard's hold to edit yields to it through the scroll lock. Disabled, it lets
/// every touch through, so a button keeps its identity, and its animations, as its command changes.
struct HoldToAct: ViewModifier {
    static let duration = 0.6
    static let calm = Motion.gentle
    /// `-holdHint <seconds>` keeps the hint up longer, for UI tests on a busy machine.
    static let hintDuration = UserDefaults.standard.object(forKey: "holdHint") as? Double ?? 1.5

    let verb: String
    let name: String
    var enabled = true
    @Binding var state: HoldState
    let perform: () -> Void

    @Environment(\.scrollLock) private var lock
    @State private var build: Task<Void, Never>?
    @State private var settle: Task<Void, Never>?
    @State private var step = 0
    /// Set once this touch has acted or slid off, so the rest of it does nothing.
    @State private var spent = false

    func body(content: Content) -> some View {
        content
            .gesture(HoldThenDrag(duration: 0, enabled: enabled, changed: press, ended: {
                spent = false
                end()
            }))
            .task(id: state.hint) {
                guard state.hint else { return }
                try? await Task.sleep(for: .seconds(Self.hintDuration))
                withAnimation(Self.calm) { state.hint = false }
            }
            .haptic(trigger: step) { _, step in step > 0 ? .impact(flexibility: .soft, intensity: 0.35 + Double(step - 1) * 0.18) : nil }
            .haptic(.success, trigger: state.done, when: { !$0 && $1 })
            .alert("\(verb) \(name)?", isPresented: enabled ? $state.confirming : .constant(false)) {
                Button(verb) { succeed() }
                Button("Cancel", role: .cancel) {}
            }
    }

    /// A press on UIKit's long press, which a touch reaches at once, so a quick tap still shows the hint: SwiftUI's
    /// press beside the dashboard's hold to edit sees a tap only after it has ended.
    private func press(_ value: HoldThenDrag.Value) {
        guard !spent else { return }
        guard hypot(value.translation.width, value.translation.height) <= 12 else {
            spent = true
            return end()
        }
        begin()
    }

    private func begin() {
        guard enabled, state.pressedAt == nil else { return }
        settle?.cancel()
        state.pressedAt = Date()
        lock?.holding = true
        withAnimation(Self.calm) { state.hint = false; state.done = false; state.faded = false }
        withAnimation(.linear(duration: Self.duration * (1 - state.progress))) { state.progress = 1 }
        step = 0
        build = Task {
            for _ in 0..<4 {
                step += 1
                try? await Task.sleep(for: .seconds(Self.duration / 4))
                if Task.isCancelled { return }
            }
            spent = true
            stop()
            succeed()
        }
    }

    private func end() {
        guard let pressedAt = state.pressedAt else { return }
        let tapped = Date().timeIntervalSince(pressedAt) < HoldState.tap
        stop()
        withAnimation(Self.calm) {
            state.progress = 0
            if tapped { state.hint = true }
        }
    }

    private func stop() {
        build?.cancel()
        build = nil
        if let pressedAt = state.pressedAt, Date().timeIntervalSince(pressedAt) >= HoldState.tap { state.heldAt = Date() }
        state.pressedAt = nil
        lock?.holding = false
    }

    /// The fill stays full under a checkmark, then fades away while the button settles on what it does next.
    private func succeed() {
        perform()
        withAnimation(Self.calm) { state.progress = 1; state.done = true }
        settle = Task {
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled else { return }
            withAnimation(Self.calm) { state.done = false; state.faded = true }
            try? await Task.sleep(for: .seconds(0.45))
            guard !Task.isCancelled else { return }
            var quiet = Transaction()
            quiet.disablesAnimations = true
            withTransaction(quiet) { state.progress = 0; state.faded = false }
        }
    }
}

/// The fill that sweeps across whatever is held, from the leading edge; with Reduce Motion it fades in instead.
struct HoldFill<S: Shape>: View {
    let state: HoldState
    let shape: S
    var color: Color = .primary.opacity(0.14)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        shape.fill(color)
            .scaleEffect(x: reduceMotion ? 1 : state.progress, anchor: .leading)
            .opacity(state.faded ? 0 : reduceMotion ? state.progress : 1)
            .clipShape(shape)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// What a held button says: its action, how to do it after a tap, and a checkmark once done, each blending into the next.
struct HoldLabel: View {
    let word: String
    let state: HoldState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let change = reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace)
        ZStack {
            if state.done {
                Image(systemName: "checkmark").fontWeight(.semibold).transition(change)
            } else if state.hint {
                Text("Hold to \(word.lowercased())").transition(change)
            } else {
                Text(word).contentTransition(.opacity).transition(change)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
}

/// A sheet's action button. With `holds` it opens the home on a press and hold; without, a tap does it, so the same
/// button carries on as the command changes.
struct HoldButton: View {
    let verb: String
    let name: String
    var holds = true
    let action: () -> Void
    @State private var hold = HoldState()
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let dark = scheme == .dark
        HoldLabel(word: verb, state: hold)
            .font(.headline.weight(.medium))
            .foregroundStyle(dark ? .black : .white)
            .frame(maxWidth: 260, minHeight: 50)
            .padding(.horizontal, 20)
            .background { HoldFill(state: hold, shape: Capsule(), color: dark ? .black.opacity(0.16) : .white.opacity(0.22)) }
            .glassEffect(.regular.tint(dark ? .white : .onInk).interactive(), in: .capsule)
            .contentShape(.capsule)
            .onTapGesture { if !holds { Haptics.tap(); action() } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(verb) \(name)")
            .accessibilityValue(hold.hint ? "Hold to \(verb.lowercased())" : "")
            .accessibilityHint(holds ? "Touch and hold to \(verb.lowercased())." : "")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if holds { hold.tapped() } else { action() } }
            .accessibilityIdentifier("action-\(verb.lowercased())")
            .holdToAct(verb, name, enabled: holds, state: $hold, perform: action)
    }
}

extension View {
    func holdToAct(_ verb: String, _ name: String, enabled: Bool = true, state: Binding<HoldState>, perform: @escaping () -> Void) -> some View {
        modifier(HoldToAct(verb: verb, name: name, enabled: enabled, state: state, perform: perform))
    }
}
