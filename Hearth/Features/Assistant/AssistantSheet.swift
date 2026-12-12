import SwiftUI

/// Ask Hearth in words, typed or dictated with the keyboard's microphone; it answers and says what it changed. Apple's
/// on-device model answers where Apple Intelligence is ready, otherwise the server's assistant, or the demo's.
struct AssistantSheet: View {
    var first: String?
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Accent.key) private var accent = Accent.neutral
    @State private var status: AssistantStatus?
    @State private var turns: [Turn] = []
    @State private var text = ""
    @State private var thinking = false
    @State private var error: String?
    @State private var local: OnDeviceAssistant?
    @State private var shown = false
    @State private var pull: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Turn: Identifiable {
        let id = UUID()
        var role: String
        var text: String
        var actions: [AssistantReply.Action] = []
        var confirmations: [OnDeviceAssistant.Confirmation] = []
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                Color.black.opacity(shown ? 0.16 : 0)
                    .ignoresSafeArea()
                    .contentShape(.rect)
                    .onTapGesture(perform: close)
                    .accessibilityHidden(true)
                panel(messagesHeight: max(0, proxy.size.height - 190))
                    .frame(maxWidth: 560)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
                    .offset(y: pull)
                    .opacity(shown ? 1 : 0)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.94, anchor: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .background { Settled { withAnimation(reduceMotion ? Motion.fade : .smooth(duration: 0.3)) { shown = true } } }
        .presentationCompactAdaptation(.fullScreenCover)
        .presentationBackground(.clear)
        .task {
            focused = true
            if OnDeviceAssistant.available {
                let assistant = OnDeviceAssistant(store: store)
                assistant.prewarm()
                local = assistant
                status = AssistantStatus(configured: true, label: "On device")
            } else {
                do { status = try await store.assistantStatus() } catch { self.error = error.localizedDescription }
            }
            if let first, status?.configured == true { text = first; send() }
        }
    }

    private func panel(messagesHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            header
            if status?.configured == false || !turns.isEmpty || error != nil {
                messages.frame(height: min(contentHeight, messagesHeight))
            }
            composer
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 30))
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { pull = max(0, $0.translation.height) }
                .onEnded { value in
                    if value.translation.height > 90 || value.predictedEndTranslation.height > 240 { close() } else { withAnimation(Motion.gentle) { pull = 0 } }
                }
        )
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Ask Hearth").font(.headline)
            if let label = status?.label { Text(label).font(.subheadline).foregroundStyle(.secondary) }
            Spacer()
            Button("Close", systemImage: "xmark", action: close)
                .labelStyle(.iconOnly)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .contentShape(.circle)
                .buttonStyle(.plain)
        }
        .padding(.leading, 20)
        .padding(.trailing, 12)
        .padding(.top, 12)
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if status?.configured == false {
                        ContentUnavailableView("No assistant yet", systemImage: "sparkles", description: Text("This Hearth has no AI assistant connected. Its owner adds one with an API key on the server."))
                    }
                    ForEach(turns) { turn in bubble(turn).id(turn.id).transition(Motion.arrive) }
                    if thinking, turns.last?.role == "user" {
                        HStack(spacing: 8) {
                            ThinkingOrb(size: 32)
                            Text("Thinking").foregroundStyle(.secondary)
                        }
                        .id("thinking")
                        .transition(.opacity)
                    }
                    if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                .animation(Tiles.spring, value: turns.count)
                .animation(Motion.fade, value: thinking)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onChange(of: turns.count) { withAnimation(Tiles.spring) { proxy.scrollTo(turns.last?.id, anchor: .bottom) } }
            .onChange(of: turns.last?.text) { proxy.scrollTo(turns.last?.id, anchor: .bottom) }
            .onChange(of: thinking) { withAnimation(Tiles.spring) { proxy.scrollTo(turns.last?.id, anchor: .bottom) } }
        }
    }

    private var composer: some View {
        // A vertical field's Return inserts a newline rather than submitting, so a typed newline sends instead.
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask Hearth", text: $text, axis: .vertical)
                .lineLimit(1...4)
                .submitLabel(.send)
                .focused($focused)
                .onSubmit(send)
                .onChange(of: text) { _, value in
                    guard value.hasSuffix("\n") else { return }
                    text = String(value.dropLast())
                    send()
                }
                .padding(.vertical, 7)
            sendButton
        }
        .padding(.leading, 20)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .disabled(status?.configured == false)
    }

    /// Fades out in place, then leaves without the presentation's own slide.
    private func close() {
        focused = false
        withAnimation(Motion.fade) { shown = false } completion: {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { dismiss() }
        }
    }

    private var sendButton: some View {
        let ready = !thinking && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return Button("Send", systemImage: "arrow.up") { send() }
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .foregroundStyle(ready ? accent.color == nil ? Color(.systemBackground) : .white : Color.secondary)
            .frame(width: 34, height: 34)
            .background(Circle().fill(ready ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary)))
            .contentShape(.circle)
            .buttonStyle(.plain)
            .disabled(!ready)
            .animation(Motion.fade, value: ready)
    }

    private func bubble(_ turn: Turn) -> some View {
        let mine = turn.role == "user"
        return VStack(alignment: mine ? .trailing : .leading, spacing: 8) {
            if mine {
                Text(turn.text).foregroundStyle(.secondary).multilineTextAlignment(.trailing).padding(.leading, 48)
            } else {
                RevealText(text: turn.text)
            }
            ForEach(turn.actions, id: \.self) { action in
                Label("\(action.name) · \(action.summary)", systemImage: action.ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(action.ok ? Color.secondary : .red)
            }
            ForEach(turn.confirmations, id: \.self, content: confirmation)
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    /// Unlocking and opening wait here for the same hold, or PIN, as the device's own card.
    private func confirmation(_ item: OnDeviceAssistant.Confirmation) -> some View {
        VStack(spacing: 8) {
            Text(item.device.name).font(.subheadline).foregroundStyle(.secondary)
            if store.snapshot?.openMethod == "pin" {
                PinEntry(verb: item.command.actionWord) { pin in try await store.send(item.device, item.command, pin: pin) }
            } else {
                HoldButton(verb: item.command.actionWord, name: item.device.name) {
                    Task {
                        do { try await store.send(item.device, item.command) } catch { Haptics.error(); self.error = error.localizedDescription }
                    }
                }
            }
        }
        .frame(maxWidth: 320)
        .padding(.top, 4)
    }

    private func send() {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !thinking else { return }
        text = ""
        error = nil
        Haptics.tap()
        turns.append(Turn(role: "user", text: String(question.prefix(2000))))
        thinking = true
        let history = turns.suffix(20).map { AssistantTurn(role: $0.role, text: $0.text) }
        Task {
            defer { thinking = false }
            do {
                if let local {
                    let answer = try await local.ask(question) { partial in
                        if turns.last?.role == "assistant" { turns[turns.count - 1].text = partial } else { turns.append(Turn(role: "assistant", text: partial)) }
                    }
                    if turns.last?.role != "assistant" { turns.append(Turn(role: "assistant", text: answer.text)) }
                    turns[turns.count - 1].actions = answer.actions
                    turns[turns.count - 1].confirmations = answer.confirmations
                } else {
                    let reply = try await store.ask(history)
                    turns.append(Turn(role: "assistant", text: reply.reply, actions: reply.actions))
                }
                Haptics.success()
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }
}

/// Calls `action` once the presentation's own transition has finished, so the panel fades in where it rests.
private struct Settled: UIViewControllerRepresentable {
    let action: () -> Void

    func makeUIViewController(context: Context) -> Controller { Controller(action: action) }
    func updateUIViewController(_ controller: Controller, context: Context) {}

    final class Controller: UIViewController {
        let action: () -> Void

        init(action: @escaping () -> Void) {
            self.action = action
            super.init(nibName: nil, bundle: nil)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            action()
        }
    }
}

/// A reply that fades in word by word, each with a short blur, as it streams or arrives whole.
private struct RevealText: View {
    let text: String
    @State private var arrivals: [Date] = []
    @State private var revealing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let stagger = 0.035
    private static let fade = 0.4

    var body: some View {
        let words = text.split(separator: " ", omittingEmptySubsequences: false)
        let line = words.indices.reduce(Text(verbatim: "")) { line, index in
            Text("\(line)\(Text(verbatim: index < words.count - 1 ? words[index] + " " : String(words[index])).customAttribute(Word(index: index)))")
        }
        Group {
            if revealing {
                TimelineView(.animation) { context in line.textRenderer(Fade(arrivals: arrivals, now: context.date, fade: Self.fade)) }
            } else {
                line
            }
        }
        .onChange(of: words.count, initial: true) { _, count in
            guard count > arrivals.count else { return }
            if reduceMotion { arrivals += Array(repeating: .distantPast, count: count - arrivals.count); return }
            var next = max(Date(), (arrivals.last ?? .distantPast).addingTimeInterval(Self.stagger))
            while arrivals.count < count { arrivals.append(next); next.addTimeInterval(Self.stagger) }
            revealing = true
        }
        .task(id: arrivals.last) {
            guard let last = arrivals.last, revealing else { return }
            try? await Task.sleep(for: .seconds(max(0, last.timeIntervalSinceNow + Self.fade)))
            if !Task.isCancelled { revealing = false }
        }
    }

    private struct Word: TextAttribute { let index: Int }

    private struct Fade: TextRenderer {
        let arrivals: [Date]
        let now: Date
        let fade: Double

        func draw(layout: Text.Layout, in context: inout GraphicsContext) {
            for run in layout.flatMap({ $0 }) {
                var copy = context
                if let word = run[Word.self] {
                    let shown = arrivals.indices.contains(word.index) ? min(1, max(0, now.timeIntervalSince(arrivals[word.index]) / fade)) : 0
                    copy.opacity = shown
                    if shown < 1 { copy.addFilter(.blur(radius: (1 - shown) * 3)) }
                }
                copy.draw(run)
            }
        }
    }
}
