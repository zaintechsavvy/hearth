import SwiftUI

/// Calendars shown on a tile, read from their secret iCal addresses.
struct CalendarsSettings: View {
    @Environment(SettingsModel.self) private var model
    @State private var adding = false

    var body: some View {
        GlassForm {
            Section {
                ForEach(model.settings?.calendars ?? []) { calendar in
                    NavigationLink {
                        ItemPage(title: calendar.name, facts: [("From", calendar.host)], remove: "Remove Calendar") {
                            await model.send("calendars", "DELETE", ["id": .string(calendar.id)]) { $0.calendars.removeAll { $0.id == calendar.id } } != nil
                        }
                    } label: {
                        Label {
                            TwoLine(title: calendar.name, detail: calendar.host)
                        } icon: {
                            Circle().fill(Color.tile(calendar.color)).frame(width: 12, height: 12)
                        }
                    }
                }
                if !model.demo { AddRow(title: "Add Calendar") { adding = true } }
            } footer: {
                if model.demo { GlassFooter(SettingsModel.demoNote) } else if model.settings?.calendars.isEmpty == true { GlassFooter("Show a Google, Apple or Outlook calendar on a tile.") }
            }
            ErrorSection()
        }
        .calmChange(model.settings)
        .sheet(isPresented: $adding) { AddCalendarSheet().environment(model) }
    }
}

private struct AddCalendarSheet: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var url = ""
    @State private var color = "rose"
    @State private var busy = false

    private static let colors = ["amber", "orange", "rose", "violet", "blue", "teal", "green", "graphite"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("Family"))
                    SecureField("Secret iCal Address", text: $url).textInputAutocapitalization(.never)
                } footer: {
                    Text("In Google Calendar on the web, open the calendar's settings, then Integrate calendar, and copy Secret address in iCal format. Apple and Outlook webcal:// links work too. Keep it private, like a password.")
                }
                Section("Colour") {
                    HStack {
                        ForEach(Self.colors, id: \.self) { option in
                            Button { color = option } label: {
                                Circle().fill(Color.tile(option)).frame(width: 28, height: 28)
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(color == option ? 0.8 : 0), lineWidth: 2.5).padding(-4))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option.capitalized)
                            .accessibilityAddTraits(color == option ? .isSelected : [])
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 6)
                }
                ErrorSection()
            }
            .calmChange(color)
            .calmChange(model.error)
            .navigationTitle("Add Calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.error = nil; dismiss() } }
                ToolbarItem(placement: .confirmationAction) { if busy { ProgressView() } else { Button("Add") { add() }.disabled(name.isEmpty || url.isEmpty) } }
            }
        }
    }

    private func add() {
        busy = true
        let name = name.trimmingCharacters(in: .whitespaces), url = url.trimmingCharacters(in: .whitespaces), color = color
        Task {
            let done = await model.send("calendars", "POST", ["name": .string(name), "url": .string(url), "color": .string(color)]) {
                $0.calendars.append(.init(id: UUID().uuidString, name: name, color: color, host: URL(string: url)?.host ?? "calendar"))
            }
            busy = false
            if done != nil { dismiss() }
        }
    }
}
