import SwiftUI

/// Today's doses for everyone at home, what is left first: tap one to mark it taken, tap again to undo.
struct MedicationsTile: View {
    let tile: Tile
    let items: [(item: WidgetItem, data: Medication)]

    var body: some View {
        if items.isEmpty {
            SetupTile(tile: tile, symbol: "pills", title: "Add a medication", hint: "Doses, times, and refills", tone: "#ec4899")
        } else {
            TimelineView(.everyMinute) { context in
                let doses = DoseList.doses(items, context.date)
                let missed = doses.filter { $0.dose.state == .missed }.count
                let next = doses.first { $0.dose.state == .due || $0.dose.state == .upcoming }
                let summary = missed > 0 ? "\(missed) missed today" : next.map { "Next: \($0.medication.name) at \($0.dose.at.formatted(date: .omitted, time: .shortened))" } ?? (doses.isEmpty ? "Nothing due today" : "All done for today")
                HouseholdPanel(tile: tile, title: "Medications", meta: summary, warn: missed > 0) {
                    DoseList(items: items, now: context.date, limit: tile.size.rows * 2 - 1)
                }
            }
        }
    }
}

struct DoseList: View {
    let items: [(item: WidgetItem, data: Medication)]
    let now: Date
    var limit = 20
    @Environment(HomeStore.self) private var store

    static func doses(_ items: [(item: WidgetItem, data: Medication)], _ now: Date) -> [(item: WidgetItem, medication: Medication, dose: Dose)] {
        items.flatMap { entry in entry.data.slots(now, since: entry.item.createdAt).map { (entry.item, entry.data, $0) } }
            .sorted { ($0.dose.state.rawValue, $0.dose.at) < ($1.dose.state.rawValue, $1.dose.at) }
    }

    var body: some View {
        let doses = Self.doses(items, now)
        let off = items.filter { entry in !doses.contains { $0.item.id == entry.item.id } }.map(\.data.name)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(doses.prefix(limit), id: \.dose.key) { entry in
                row(entry.item, entry.medication, entry.dose)
            }
            if !off.isEmpty, doses.count < limit { Text("Not today: \(off.joined(separator: ", "))").font(.caption2).foregroundStyle(.secondary) }
        }
    }

    private func row(_ item: WidgetItem, _ medication: Medication, _ dose: Dose) -> some View {
        let taken = dose.state == .taken
        let supply = medication.daysOfSupply
        let note: String? = switch dose.state {
        case .taken: dose.takenAt.flatMap(ISO8601.parse).map { "Taken at \($0.formatted(date: .omitted, time: .shortened))" } ?? "Taken"
        case .missed: "Missed"
        case .due: "Due now"
        case .upcoming: nil
        }
        let time = dose.at.formatted(date: .omitted, time: .shortened)
        let tone = dose.state == .missed ? Color(hex: "#e5546e") : dose.state == .due ? Color(hex: medication.color) : Color.secondary
        let bar = RoundedRectangle(cornerRadius: 2).fill(Color(hex: medication.color)).frame(width: 3, height: 26)
        func text(name: String, sub: [String]) -> some View {
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.subheadline.weight(.medium)).lineLimit(1).strikethrough(taken, color: .secondary)
                if !sub.isEmpty { Text(sub.joined(separator: " · ")).font(.caption2).foregroundStyle(tone).lineLimit(1) }
            }
        }
        let sub = [note, medication.person.isEmpty ? nil : medication.person, supply.flatMap { $0 <= 7 ? ($0 == 0 ? "Out, refill now" : "\($0) \($0 == 1 ? "day" : "days") left") : nil }].compactMap(\.self)
        return Button {
            Haptics.tap()
            Task { try? await store.perform("setDoseTaken", .string(item.id), .string(dose.key), .bool(!taken)) }
        } label: {
            HStack(spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        Text(time).font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(.secondary).frame(width: 62, alignment: .leading)
                        bar
                        text(name: medication.name + (medication.dose.isEmpty ? "" : " · \(medication.dose)"), sub: sub)
                            .frame(minWidth: 130, alignment: .leading)
                    }
                    HStack(spacing: 8) {
                        bar
                        text(name: medication.name, sub: [time] + sub)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: taken ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(taken ? Color(hex: medication.color) : Color.secondary.opacity(0.5))
                    .contentTransition(.symbolEffect(.replace))
            }
            .opacity(taken ? 0.6 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(medication.name) at \(dose.at.formatted(date: .omitted, time: .shortened))\(note.map { ", \($0.lowercased())" } ?? "")")
        .accessibilityAddTraits(taken ? .isSelected : [])
    }
}

struct MedicationsSheet: View {
    let items: [(item: WidgetItem, data: Medication)]

    var body: some View {
        if !items.isEmpty {
            FieldBox(label: "Today") {
                TimelineView(.everyMinute) { context in DoseList(items: items, now: context.date) }
                    .padding(14)
                    .glassEffect(.regular, in: .rect(cornerRadius: 20))
            }
        }
        ItemCollection(kind: "medication", items: items, addLabel: "Add a medication") {
            Medication(name: "", dose: "", person: "", times: ["08:00"], weekdays: [], color: "#ec4899", supply: nil, taken: [:])
        } describe: { medication in
            let days = medication.weekdays.isEmpty ? "Every day" : medication.weekdays.map { String(Day.weekdays[$0].prefix(3)) }.joined(separator: ", ")
            return ItemSummary(title: medication.name + (medication.dose.isEmpty ? "" : " · \(medication.dose)"), detail: "\(medication.person.isEmpty ? "" : "\(medication.person) · ")\(days) at \(medication.times.joined(separator: ", "))", color: medication.color)
        } fields: { $medication in
            HStack(alignment: .top, spacing: 12) {
                InputField(label: "Medication", text: $medication.name, prompt: "Vitamin D")
                InputField(label: "Dose", text: $medication.dose, prompt: "1 tablet")
            }
            InputField(label: "For", text: $medication.person, prompt: "Alex, Sam, the dog", limit: 30)
            FieldBox(label: "Times") {
                ChipFlow {
                    ForEach(medication.times.indices, id: \.self) { index in
                        HStack(spacing: 2) {
                            DatePicker("Dose \(index + 1)", selection: Binding { Day.at(Day.key(Date()), medication.times[index]) } set: { date in
                                medication.times[index] = Day.clock(date)
                            }, displayedComponents: .hourAndMinute).labelsHidden()
                            if medication.times.count > 1 {
                                Button { medication.times.remove(at: index) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }.buttonStyle(.plain)
                            }
                        }
                    }
                    if medication.times.count < 6 {
                        Button { medication.times.append(medication.times.count == 1 ? "20:00" : "12:00") } label: { Label("Add a time", systemImage: "plus") }.buttonStyle(.glass)
                    }
                }
            }
            WeekdayChoice(value: $medication.weekdays, multiple: true, label: "Days (none chosen means every day)")
            ColorChoice(value: $medication.color)
            FieldBox(label: "Doses left (optional)") {
                HStack {
                    Text(medication.supply.map { "\($0) left" } ?? "Not counting").foregroundStyle(medication.supply == nil ? .secondary : .primary)
                    Spacer()
                    if medication.supply != nil { Button("Stop counting") { medication.supply = nil }.font(.footnote) }
                    Stepper("Doses left", value: Binding { medication.supply ?? 0 } set: { medication.supply = max(0, $0) }, in: 0...10_000, step: 1).labelsHidden()
                }
                Text("Counts down as doses are taken, with a refill reminder at a week left.").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}
