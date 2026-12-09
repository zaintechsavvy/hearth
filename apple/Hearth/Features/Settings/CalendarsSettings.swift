import SwiftUI

/// Calendars shown on a tile, read from their secret iCal addresses.
struct CalendarsSettings: View {
    @Environment(SettingsModel.self) private var model
    @State private var adding = false

    var body: some View {
        SettingsPage(title: "Calendars", description: "Show your calendars on a tile.") {
            Button("Add", systemImage: "plus") { adding = true }.buttonStyle(.settings())
        } content: {
            SettingsPanel {
                if let calendars = model.settings?.calendars, !calendars.isEmpty {
                    ForEach(calendars) { calendar in
                        HStack(spacing: 16) {
                            Circle().fill(Color.tile(calendar.color)).frame(width: 14, height: 14).padding(.horizontal, 3)
                            RowText(title: calendar.name, meta: calendar.host)
                            ConfirmButton(label: "Remove", prompt: "Remove \(calendar.name)?") {
                                await model.send("calendars", "DELETE", ["id": .string(calendar.id)]) { $0.calendars.removeAll { $0.id == calendar.id } }
                            }
                        }
                        .rowInsets()
                    }
                } else if model.settings != nil {
                    SettingsEmpty(icon: "calendar", title: "No calendars yet", description: "Add your Google Calendar with its secret iCal address.")
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                }
            }
            SettingsError()
        }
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
                    Text("1. Open Google Calendar on a computer, then Settings.")
                    Text("2. Under Settings for my calendars, choose the calendar, then Integrate calendar.")
                    Text("3. Copy Secret address in iCal format and paste it below.")
                }
                .font(.subheadline)
                Section {
                    TextField("Family", text: $name)
                    SecureField("Secret iCal address", text: $url).textInputAutocapitalization(.never)
                } footer: {
                    Text("Anyone with this address can read the calendar, so treat it like a password. Apple and Outlook links that start with webcal:// work too. It is encrypted, and Hearth only ever reads from it.")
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
                if let error = model.error { Section { Text(error).foregroundStyle(.red).font(.footnote) } header: { Text("Could not add the calendar") } }
            }
            .navigationTitle("Add a calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { model.error = nil; dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(busy ? "Adding" : "Add") { add() }.disabled(busy || name.isEmpty || url.isEmpty) }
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
