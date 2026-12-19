import SwiftUI

/// Ask Hearth in words, typed or spoken and transcribed on the device; it answers and says what it changed.
struct AssistantSheet: View {
    let local: OnDeviceAssistant
    let onClose: () -> Void
    @Environment(HomeStore.self) private var store
    @Environment(WallController.self) private var wall
    @AppStorage(Accent.key) private var accent = Accent.neutral
    @State private var status: AssistantStatus?
    @State private var server = false
    @State private var turns: [Turn] = []
    @State private var text = ""
    @State private var thinking = false
    @State private var error: String?
    @State private var voice = VoiceInput()
    @State private var shown = false
    @State private var pull: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The floating tab bar's and its accessory's side inset on iPhone, so the panel shares their edges.
    private static let barInset: CGFloat = 21

    /// The demo home keeps Ask Hearth visible but does not answer; UI tests launch with `-demoAsk YES` to exercise it.
    private var unavailableInDemo: Bool { store.isDemo && !UserDefaults.standard.bool(forKey: "demoAsk") }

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
                Color.clear
                    .ignoresSafeArea()
                    .contentShape(.rect)
                    .onTapGesture(perform: close)
                    .accessibilityHidden(true)
                panel(messagesHeight: max(0, proxy.size.height - 190))
                    .frame(maxWidth: 560)
                    .padding(.horizontal, Self.barInset)
                    .padding(.bottom, 8)
                    .offset(y: pull)
                    .opacity(shown ? 1 : 0)
                    .scaleEffect(shown || reduceMotion ? 1 : 0.94, anchor: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .onAppear { withAnimation(reduceMotion ? Motion.fade : .smooth(duration: 0.3)) { shown = true } }
        .task {
            guard !unavailableInDemo else { return }
            local.prewarm()
            if wall.settings.enabled { listen() }
            if OnDeviceAssistant.available { status = AssistantStatus(configured: true, label: "On device") }
            do {
                let remote = try await store.assistantStatus()
                server = remote.configured
                if !OnDeviceAssistant.available { status = remote }
            } catch {
                if !OnDeviceAssistant.available { self.error = error.localizedDescription }
            }
        }
    }

    private func panel(messagesHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            header
            if unavailableInDemo || status?.configured == false || !turns.isEmpty || error != nil {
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
            Text(Self.greeting).font(.subheadline).foregroundStyle(.secondary)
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

    private static var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        return "How can I help \(hour < 5 ? "tonight" : hour < 12 ? "this morning" : hour < 18 ? "this afternoon" : "this evening")?"
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if unavailableInDemo {
                        Text("Not available in the demo home").foregroundStyle(.secondary)
                    } else if status?.configured == false {
                        ContentUnavailableView("No assistant yet", systemImage: "apple.intelligence", description: Text("This Hearth has no AI assistant connected. Its owner adds one with an API key on the server."))
                    }
                    ForEach(turns) { turn in bubble(turn).id(turn.id).transition(turn.role == "user" ? Motion.arrive : .opacity) }
                    if thinking, turns.last?.role == "user" {
                        HStack(spacing: 8) {
                            ThinkingOrb(size: 32)
                            Text(local.doing ?? "One moment…")
                                .foregroundStyle(.secondary)
                                .contentTransition(.opacity)
                                .animation(Motion.fade, value: local.doing)
                        }
                        .id("thinking")
                        .transition(.asymmetric(insertion: .opacity, removal: .identity))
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
            ZStack(alignment: .topLeading) {
                TextField("Ask about your home", text: $text, axis: .vertical)
                    .accessibilityIdentifier("Ask Hearth")
                    .lineLimit(1...4)
                    .submitLabel(.send)
                    .focused($focused)
                    .onSubmit { send() }
                    .onChange(of: text) { _, value in if value.contains("\n") { send() } }
                    .opacity(voice.listening ? 0 : 1)
                if voice.listening {
                    ZStack(alignment: .topLeading) {
                        Text("Listening…").foregroundStyle(.secondary).opacity(voice.transcript.isEmpty ? 1 : 0)
                        RevealText(text: voice.transcript)
                    }
                    .animation(Motion.fade, value: voice.transcript.isEmpty)
                    .lineLimit(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture {
                        voice.cancel()
                        focused = true
                    }
                    .transition(.opacity)
                }
            }
            .animation(Motion.fade, value: voice.listening)
            .padding(.vertical, 7)
            trailingButton
        }
        .padding(.leading, 20)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .disabled(unavailableInDemo || status?.configured == false)
    }

    private func close() {
        focused = false
        voice.cancel()
        withAnimation(Motion.fade) { shown = false } completion: { onClose() }
    }

    /// The microphone while the field is empty, send once there is text, and stop while it listens.
    @ViewBuilder private var trailingButton: some View {
        let typed = !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        Group {
            if voice.listening {
                round("Stop listening", "waveform", prominent: true) { voice.transcript.isEmpty ? voice.cancel() : voice.send() }
                    .symbolEffect(.variableColor.iterative, isActive: !voice.transcript.isEmpty)
            } else if typed {
                round("Send", "arrow.up", prominent: !thinking) { send() }.disabled(thinking)
            } else {
                round("Speak", "mic.fill", prominent: !thinking, action: listen).disabled(thinking)
            }
        }
        .contentTransition(.symbolEffect(.replace))
        .animation(Motion.fade, value: typed)
    }

    private func round(_ title: String, _ symbol: String, prominent: Bool, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .font(.body.weight(.semibold))
            .foregroundStyle(prominent ? accent.color == nil ? Color(.systemBackground) : .white : Color.secondary)
            .frame(width: 34, height: 34)
            .background(Circle().fill(prominent ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary)))
            .contentShape(.circle)
            .buttonStyle(.plain)
    }

    private func listen() {
        focused = false
        error = nil
        Haptics.press()
        Task {
            do { try await voice.listen { send($0) } } catch { Haptics.error(); self.error = error.localizedDescription }
        }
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
        VStack(alignment: .leading, spacing: 8) {
            Text(item.device.name).font(.subheadline).foregroundStyle(.secondary)
            if store.snapshot?.openMethod == "pin", !item.device.isHomeKit {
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

    /// The keyboard can commit a prediction or an autocorrection into the field after this update, so it is emptied again on the next.
    private func clear() {
        text = ""
        Task { text = "" }
    }

    /// Sends what was typed, or `spoken`. Plain commands and questions about the home's state are answered on this
    /// device, then Apple's on-device model tries; the server's assistant answers only what the device could not.
    private func send(_ spoken: String? = nil) {
        let question = (spoken ?? text).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !thinking else { return }
        clear()
        error = nil
        Haptics.tap()
        let earlier = turns.suffix(12).map { AssistantTurn(role: $0.role, text: $0.text) }
        local.recall(turns.last { $0.role == "assistant" && !$0.actions.isEmpty }?.actions ?? [])
        turns.append(Turn(role: "user", text: String(question.prefix(2000))))
        thinking = true
        let history = turns.suffix(20).map { AssistantTurn(role: $0.role, text: $0.text) }
        Task {
            defer { thinking = false }
            if let answer = await local.quick(question) {
                show(answer)
            } else if let answer = await think(question, earlier: earlier) {
                show(answer)
            } else if server {
                do {
                    let reply = try await store.ask(history)
                    if reply.actions.isEmpty, OnDeviceAssistant.claims(reply.reply) {
                        show(await local.correct(question))
                    } else {
                        local.remember(reply.actions)
                        turns.append(Turn(role: "assistant", text: reply.reply, actions: reply.actions))
                    }
                } catch {
                    Haptics.error()
                    self.error = error.localizedDescription
                    return
                }
            } else {
                turns.append(Turn(role: "assistant", text: "Sorry, I can't help with that."))
            }
            Haptics.success()
        }
    }

    /// The on-device model's answer, or nil when it is unavailable, fails, declines or gives nothing to show.
    private func think(_ question: String, earlier: [AssistantTurn]) async -> OnDeviceAssistant.Answer? {
        guard OnDeviceAssistant.available else { return nil }
        let start = turns.count
        let answer = try? await local.think(question, earlier: earlier) { partial in
            if turns.count > start { turns[turns.count - 1].text = partial } else { turns.append(Turn(role: "assistant", text: partial)) }
        }
        guard let answer, !answer.actions.isEmpty || !answer.confirmations.isEmpty || !OnDeviceAssistant.declines(answer.text) else {
            if turns.count > start { turns.removeLast(turns.count - start) }
            return nil
        }
        return answer
    }

    private func show(_ answer: OnDeviceAssistant.Answer) {
        if turns.last?.role == "assistant" { turns[turns.count - 1].text = answer.text } else { turns.append(Turn(role: "assistant", text: answer.text)) }
        turns[turns.count - 1].actions = answer.actions
        turns[turns.count - 1].confirmations = answer.confirmations
    }
}

/// A reply or a live transcript that fades in word by word, each with a short blur, as it streams or arrives whole.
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
            if count < arrivals.count { arrivals.removeLast(arrivals.count - count) }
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
