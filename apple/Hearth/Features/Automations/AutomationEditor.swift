import SwiftUI

/// The when, only if, and then of one rule, with the sentence it makes shown as it is built. Unlocking and opening are left to people.
struct AutomationEditor: View {
    @State var rule: Automation
    let hasLocation: Bool
    @Environment(HomeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var saving = false
    @State private var deleting = false

    private var devices: [Device] { (store.snapshot?.devices ?? []).sorted { ($0.room ?? "~", $0.name) < ($1.room ?? "~", $1.name) } }
    private var watchable: [Device] { devices.filter { !["camera", "scene"].contains($0.kind) && !AutomationOptions.matches($0).isEmpty } }
    private var controllable: [Device] { devices.filter { !AutomationOptions.commands($0).isEmpty } }
    private var scenes: [HearthScene] { store.snapshot?.scenes ?? [] }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(AutomationOptions.summary(rule, devices: devices, scenes: scenes))
                        .font(.title3.weight(.medium))
                        .contentTransition(.interpolate)
                        .animation(.smooth, value: rule)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                }
                Section("Name") {
                    TextField("Name", text: $rule.name).textInputAutocapitalization(.sentences)
                }
                Section("When") { trigger }
                Section {
                    ForEach(rule.conditions.indices, id: \.self) { index in
                        ConditionFields(condition: $rule.conditions[index], devices: watchable)
                    }
                    .onDelete { rule.conditions.remove(atOffsets: $0) }
                    Menu {
                        Button("After dark", systemImage: "moon") { rule.conditions.append(Automation.Condition(type: "sun", when: "night")) }
                        Button("Between times", systemImage: "clock") { rule.conditions.append(Automation.Condition(type: "time", after: "22:00", before: "06:00")) }
                        if let device = watchable.first, let match = AutomationOptions.matches(device).first {
                            Button("A device is", systemImage: "sensor") { rule.conditions.append(Automation.Condition(type: "device", deviceId: device.id, match: match.match)) }
                        }
                    } label: { Label("Add a condition", systemImage: "plus") }
                        .disabled(rule.conditions.count >= 6)
                } header: { Text("Only if") } footer: { Text("Optional. Swipe a condition to remove it.") }
                Section("Then") {
                    ForEach(rule.actions.indices, id: \.self) { index in
                        ActionFields(action: $rule.actions[index], devices: controllable, scenes: scenes)
                    }
                    .onDelete { offsets in if rule.actions.count > offsets.count { rule.actions.remove(atOffsets: offsets) } }
                    Menu {
                        if let device = controllable.first, let option = AutomationOptions.commands(device).first {
                            Button("Control a device", systemImage: "lightswitch.on") { rule.actions.append(Automation.Action(type: "device", deviceId: device.id, command: option.command)) }
                        }
                        if let scene = scenes.first {
                            Button("Run a scene", systemImage: "theatermasks") { rule.actions.append(Automation.Action(type: "scene", sceneId: scene.id)) }
                        }
                        Button("Send an alert", systemImage: "bell") { rule.actions.append(Automation.Action(type: "notify", title: rule.name, body: "")) }
                    } label: { Label("Add a step", systemImage: "plus") }
                        .disabled(rule.actions.count >= 12)
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                }
                if !rule.isNew {
                    Section {
                        Button("Delete automation", role: .destructive) { deleting = true }
                            .frame(maxWidth: .infinity)
                            .confirmationDialog("Delete \(rule.name)?", isPresented: $deleting, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) { Task { await remove() } }
                            }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(rule.isNew ? "New automation" : "Edit automation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { Task { await save() } } label: { Text(rule.isNew ? "Create" : "Save") }
                        .disabled(saving || rule.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.large])
        .presentationSizing(.page)
    }

    @ViewBuilder private var trigger: some View {
        Picker("Starts", selection: Binding(get: { rule.trigger.type }, set: pickTrigger)) {
            Text("A time").tag("time")
            Text("Sun").tag("sun")
            if !watchable.isEmpty { Text("A device").tag("device") }
        }
        .pickerStyle(.segmented)
        switch rule.trigger.type {
        case "time":
            DatePicker("Time", selection: RuleClock.binding($rule.trigger.at, default: "07:00"), displayedComponents: .hourAndMinute)
            RuleWeekdays(days: Binding(get: { rule.trigger.days ?? [] }, set: { rule.trigger.days = $0 }))
        case "sun":
            if !hasLocation {
                Label("Set your home's location in Hearth on the web so it knows when the sun rises and sets.", systemImage: "mappin.slash").font(.footnote).foregroundStyle(.orange)
            }
            Picker("Event", selection: Binding(get: { rule.trigger.event ?? "sunset" }, set: { rule.trigger.event = $0 })) {
                Label("Sunrise", systemImage: "sunrise").tag("sunrise")
                Label("Sunset", systemImage: "sunset").tag("sunset")
            }
            .pickerStyle(.segmented)
            RuleSlider(title: "Offset", value: Binding(get: { Double(rule.trigger.offset ?? 0) }, set: { rule.trigger.offset = Int($0) }), range: -120...120, step: 5) { value in
                value == 0 ? "Right then" : "\(Int(abs(value))) min \(value < 0 ? "before" : "after")"
            }
            RuleWeekdays(days: Binding(get: { rule.trigger.days ?? [] }, set: { rule.trigger.days = $0 }))
        default:
            RuleDevicePicker(title: "Device", devices: watchable, selection: Binding(get: { rule.trigger.deviceId ?? "" }, set: { id in
                rule.trigger.deviceId = id
                rule.trigger.match = devices.first { $0.id == id }.flatMap { AutomationOptions.matches($0).first?.match }
            }))
            MatchFields(device: devices.first { $0.id == rule.trigger.deviceId }, match: Binding(get: { rule.trigger.match ?? .init(is: "offline") }, set: { rule.trigger.match = $0 }))
            if rule.trigger.match?.is != "rang" {
                RuleSlider(title: "And stays that way for", value: Binding(get: { Double(rule.trigger.forMinutes ?? 0) }, set: { rule.trigger.forMinutes = Int($0) }), range: 0...60, step: 1) { value in
                    value == 0 ? "Straight away" : "\(Int(value)) min"
                }
            }
        }
    }

    private func pickTrigger(_ type: String) {
        guard type != rule.trigger.type else { return }
        Haptics.tick()
        switch type {
        case "time": rule.trigger = .time()
        case "sun": rule.trigger = .sun()
        default:
            guard let device = watchable.first, let match = AutomationOptions.matches(device).first else { return }
            rule.trigger = .device(device.id, match.match)
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            if rule.isNew { try await store.perform("saveAutomation", JSONValue(rule.input)) } else { try await store.perform("saveAutomation", JSONValue(rule.input), .string(rule.id)) }
            Haptics.success()
            dismiss()
        } catch {
            Haptics.error()
            withAnimation { self.error = error.localizedDescription }
        }
    }

    private func remove() async {
        do {
            try await store.perform("deleteAutomation", .string(rule.id))
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// `HH:mm` text as a `Date` for a time picker.
enum RuleClock {
    static func binding(_ text: Binding<String?>, default fallback: String) -> Binding<Date> {
        Binding {
            let parts = (text.wrappedValue ?? fallback).split(separator: ":").compactMap { Int($0) }
            return Calendar.current.date(bySettingHour: parts.first ?? 7, minute: parts.dropFirst().first ?? 0, second: 0, of: Date()) ?? Date()
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            text.wrappedValue = String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
        }
    }
}

/// The seven days as round toggles; none chosen means every day.
struct RuleWeekdays: View {
    @Binding var days: [Int]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(days.isEmpty ? "Every day" : AutomationOptions.dayWords(days).capitalizedFirst).font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 6) {
                ForEach(0..<7, id: \.self) { day in
                    let on = days.contains(day)
                    Button {
                        Haptics.tick()
                        days = on ? days.filter { $0 != day } : (days + [day]).sorted()
                    } label: {
                        Text(Calendar.current.veryShortWeekdaySymbols[day])
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .foregroundStyle(on ? Color(uiColor: .systemBackground) : .primary)
                            .background(Circle().fill(on ? Color.primary : Color.primary.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Calendar.current.weekdaySymbols[day])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct RuleSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LabeledContent(title) { Text(format(value)).monospacedDigit().contentTransition(.numericText(value: value)) }
            Slider(value: $value, in: range, step: step)
        }
    }
}

struct RuleDevicePicker: View {
    let title: String
    let devices: [Device]
    @Binding var selection: String

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(devices) { device in
                Text(device.room.map { "\(device.name) · \($0)" } ?? device.name).tag(device.id)
            }
        }
    }
}

private struct MatchFields: View {
    let device: Device?
    @Binding var match: Automation.Match
    var conditional = false

    var body: some View {
        let options = device.map(AutomationOptions.matches)?.filter { !conditional || $0.key != "rang" } ?? []
        Picker(conditional ? "Is" : "State", selection: Binding(get: { match.is }, set: { key in if let option = options.first(where: { $0.key == key }) { match = option.match } })) {
            ForEach(options, id: \.key) { option in Text(conditional ? Self.state(option.label) : option.label).tag(option.key) }
        }
        if let value = match.value {
            LabeledContent("Value") {
                TextField("Value", value: Binding(get: { value }, set: { match.value = $0 }), format: .number)
                    .keyboardType(.numbersAndPunctuation)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    private static func state(_ label: String) -> String {
        ["opens": "open", "closes": "closed", "locks": "locked", "unlocks": "unlocked"][label] ?? label.replacingOccurrences(of: "turns ", with: "")
    }
}

private struct ConditionFields: View {
    @Binding var condition: Automation.Condition
    let devices: [Device]

    var body: some View {
        switch condition.type {
        case "sun":
            Picker("Only", selection: Binding(get: { condition.when ?? "night" }, set: { condition.when = $0 })) {
                Text("After dark").tag("night")
                Text("In daylight").tag("day")
            }
            .pickerStyle(.segmented)
        case "time":
            VStack {
                DatePicker("From", selection: RuleClock.binding($condition.after, default: "22:00"), displayedComponents: .hourAndMinute)
                DatePicker("Until", selection: RuleClock.binding($condition.before, default: "06:00"), displayedComponents: .hourAndMinute)
            }
        default:
            VStack {
                RuleDevicePicker(title: "Device", devices: devices, selection: Binding(get: { condition.deviceId ?? "" }, set: { id in
                    condition.deviceId = id
                    condition.match = devices.first { $0.id == id }.flatMap { AutomationOptions.matches($0).first { $0.key != "rang" }?.match }
                }))
                MatchFields(device: devices.first { $0.id == condition.deviceId }, match: Binding(get: { condition.match ?? .init(is: "offline") }, set: { condition.match = $0 }), conditional: true)
            }
        }
    }
}

private struct ActionFields: View {
    @Binding var action: Automation.Action
    let devices: [Device]
    let scenes: [HearthScene]

    var body: some View {
        switch action.type {
        case "scene":
            Picker("Run scene", selection: Binding(get: { action.sceneId ?? "" }, set: { action.sceneId = $0 })) {
                ForEach(scenes) { Text($0.name).tag($0.id) }
            }
        case "notify":
            VStack(alignment: .leading) {
                TextField("Alert", text: Binding(get: { action.title ?? "" }, set: { action.title = String($0.prefix(80)) }))
                    .font(.body.weight(.medium))
                Divider()
                TextField("Details", text: Binding(get: { action.body ?? "" }, set: { action.body = String($0.prefix(200)) }), axis: .vertical)
                    .foregroundStyle(.secondary)
            }
        default:
            let device = devices.first { $0.id == action.deviceId }
            let options = device.map(AutomationOptions.commands) ?? []
            let key = AutomationOptions.key(options, action.command)
            VStack {
                RuleDevicePicker(title: "Device", devices: devices, selection: Binding(get: { action.deviceId ?? "" }, set: { id in
                    action.deviceId = id
                    action.command = devices.first { $0.id == id }.flatMap { AutomationOptions.commands($0).first?.command }
                }))
                Picker("Do", selection: Binding(get: { key ?? "" }, set: { next in action.command = options.first { $0.key == next }?.command })) {
                    ForEach(options, id: \.key) { Text($0.label).tag($0.key) }
                }
                if let option = options.first(where: { $0.key == key }), let range = option.value, let command = action.command {
                    RuleSlider(title: option.label.replacingOccurrences(of: "Set ", with: "").capitalizedFirst, value: Binding(get: { command.amount ?? range.min }, set: { action.command = command.with(amount: $0) }),
                                  range: range.min...range.max, step: range.step) { "\(AutomationOptions.number($0))\(range.unit)" }
                }
            }
        }
    }
}

extension DeviceCommand {
    /// The number a command carries, for the commands a rule or scene sets with a slider.
    var amount: Double? {
        switch self {
        case .brightness(let value), .fanSpeed(let value), .coverPosition(let value), .targetTemperature(let value): value
        case .temperature(let kelvin): kelvin
        default: nil
        }
    }

    func with(amount value: Double) -> DeviceCommand {
        switch self {
        case .brightness: .brightness(value)
        case .fanSpeed: .fanSpeed(value)
        case .coverPosition: .coverPosition(value)
        case .targetTemperature: .targetTemperature(value)
        case .temperature: .temperature(kelvin: value)
        default: self
        }
    }
}
