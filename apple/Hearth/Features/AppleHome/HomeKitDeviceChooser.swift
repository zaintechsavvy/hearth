import SwiftUI

/// Settings, Cameras, Apple Home, Choose Devices: which of the devices found in Apple Home Hearth shows, by room.
struct HomeKitDeviceChooser: View {
    private var devices: HomeKitDevices { .shared }
    @State private var identifier = DeviceIdentifier()

    var body: some View {
        let allShown = devices.choices.allSatisfy(devices.shows)
        let found = identifier.identified(devices.choices)
        GlassForm {
            if !devices.choices.isEmpty {
                Section { IdentifyControls(identifier: identifier) }
            }
            if !found.isEmpty {
                Section {
                    ForEach(found, content: row)
                } header: {
                    GlassHeader("Identified")
                }
            }
            ForEach(groups, id: \.title) { group in
                Section {
                    ForEach(group.choices, content: row)
                } header: {
                    GlassHeader(group.title)
                }
            }
        }
        .identifying(identifier, among: devices.choices.map(\.device))
        .glassTitle("Choose Devices")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(allShown ? "Select None" : "Select All") { devices.showAll(!allShown) }
                    .disabled(devices.choices.isEmpty)
            }
        }
    }

    private func row(_ choice: HomeKitDevices.Choice) -> some View {
        let shown = devices.shows(choice)
        return Button {
            Haptics.tick()
            devices.show(choice, !shown)
        } label: {
            HStack {
                Text(choice.device.name).foregroundStyle(.primary)
                Spacer()
                if shown { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint) }
            }
            .contentShape(Rectangle())
        }
        .identifiedRow(identifier.isFlashing(choice.id), background: .clear)
        .accessibilityAddTraits(shown ? .isSelected : [])
    }

    private var groups: [(title: String, choices: [HomeKitDevices.Choice])] {
        let homes = Set(devices.choices.map(\.home)).count
        var groups: [(title: String, choices: [HomeKitDevices.Choice])] = []
        for choice in devices.choices where !identifier.found.contains(choice.id) {
            let title = [homes > 1 ? choice.home : nil, choice.device.room ?? "Default Room"].compactMap(\.self).joined(separator: " · ")
            if groups.last?.title == title { groups[groups.count - 1].choices.append(choice) } else { groups.append((title, [choice])) }
        }
        return groups
    }
}
