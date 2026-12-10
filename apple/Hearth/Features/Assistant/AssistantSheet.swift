import SwiftUI

/// Ask Hearth in words, typed or dictated with the keyboard's microphone; it answers and says what it changed.
struct AssistantSheet: View {
    var first: String?
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var status: AssistantStatus?
    @State private var turns: [Turn] = []
    @State private var text = ""
    @State private var thinking = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private static let suggestions = ["Turn off the downstairs lights", "Set the living room to 21", "Is the garage closed?", "Make a movie scene"]

    private struct Turn: Identifiable {
        let id = UUID()
        var role: String
        var text: String
        var actions: [AssistantReply.Action] = []
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if status?.configured == false {
                            ContentUnavailableView("No assistant yet", systemImage: "sparkles", description: Text("This Hearth has no AI assistant connected. Its owner adds one with an API key on the server."))
                        } else if turns.isEmpty {
                            VStack(alignment: .leading, spacing: 12) {
                                Text("Ask for what you want, or try one of these.").font(.subheadline).foregroundStyle(.secondary)
                                FlowLayout(spacing: 8) {
                                    ForEach(Self.suggestions, id: \.self) { suggestion in
                                        Button(suggestion) { text = suggestion; send() }
                                            .font(.subheadline)
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, Space.xs)
                                            .background(.primary.opacity(0.06), in: .capsule)
                                            .contentShape(.capsule)
                                            .buttonStyle(.plain)
                                    }
                                }
                            }
                            .padding(.top, 4)
                        }
                        ForEach(turns) { turn in bubble(turn).id(turn.id).transition(Motion.arrive) }
                        if thinking { ProgressView().padding(.leading, 6).id("thinking").transition(.opacity) }
                        if let error { Text(error).font(.footnote).foregroundStyle(.red) }
                    }
                    .padding(20)
                    .animation(Tiles.spring, value: turns.count)
                    .animation(Motion.fade, value: thinking)
                }
                .onChange(of: turns.count) { withAnimation(Tiles.spring) { proxy.scrollTo(turns.last?.id, anchor: .bottom) } }
            }
            .safeAreaInset(edge: .bottom) { composer }
            .navigationTitle("Ask Hearth")
            .navigationSubtitle(status?.label ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(role: .close) { dismiss() } } }
        }
        .frame(idealHeight: 460)
        .presentationDetents([.medium, .large])
        .presentationSizing(.form.fitted(horizontal: false, vertical: true))
        .presentationDragIndicator(.visible)
        .task {
            do { status = try await store.assistantStatus() } catch { self.error = error.localizedDescription }
            if let first, status?.configured == true { text = first; send(); return }
            guard UIDevice.current.userInterfaceIdiom == .phone else { return }
            try? await Task.sleep(for: .milliseconds(450))
            focused = true
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Ask Hearth", text: $text, axis: .vertical)
                .lineLimit(1...4)
                .focused($focused)
                .submitLabel(.send)
                .onSubmit(send)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
            Button("Send", systemImage: "arrow.up") { send() }
                .labelStyle(.iconOnly)
                .font(.headline.weight(.medium))
                .frame(width: 44, height: 44)
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .tint(.onInk)
                .disabled(thinking || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 10)
        .disabled(status?.configured == false)
    }

    private func bubble(_ turn: Turn) -> some View {
        let mine = turn.role == "user"
        return VStack(alignment: mine ? .trailing : .leading, spacing: 8) {
            Text(turn.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Radius.card(20).fill(mine ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.06)))
            ForEach(turn.actions, id: \.self) { action in
                Label("\(action.name) · \(action.summary)", systemImage: action.ok ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(action.ok ? Color.secondary : .red)
            }
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    private func send() {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !thinking else { return }
        text = ""
        error = nil
        turns.append(Turn(role: "user", text: String(question.prefix(2000))))
        thinking = true
        let history = turns.suffix(20).map { AssistantTurn(role: $0.role, text: $0.text) }
        Task {
            defer { thinking = false }
            do {
                let reply = try await store.ask(history)
                Haptics.success()
                turns.append(Turn(role: "assistant", text: reply.reply, actions: reply.actions))
            } catch {
                Haptics.error()
                self.error = error.localizedDescription
            }
        }
    }
}
