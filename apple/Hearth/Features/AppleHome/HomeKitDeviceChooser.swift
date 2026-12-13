import SwiftUI

/// Settings, Cameras, Apple Home, Choose Devices: which of the devices found in Apple Home Hearth shows, by room.
struct HomeKitDeviceChooser: View {
    private var devices: HomeKitDevices { .shared }

    var body: some View {
        let allShown = devices.choices.allSatisfy(devices.shows)
        GlassForm {
            ForEach(groups, id: \.title) { group in
                Section {
                    ForEach(group.choices) { choice in
                        let shown = devices.shows(choice)
                        Button {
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
                        .accessibilityAddTraits(shown ? .isSelected : [])
                    }
                } header: {
                    GlassHeader(group.title)
                }
            }
        }
        .glassTitle("Choose Devices")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(allShown ? "Select None" : "Select All") { devices.showAll(!allShown) }
                    .disabled(devices.choices.isEmpty)
            }
        }
    }

    private var groups: [(title: String, choices: [HomeKitDevices.Choice])] {
        let homes = Set(devices.choices.map(\.home)).count
        var groups: [(title: String, choices: [HomeKitDevices.Choice])] = []
        for choice in devices.choices {
            let title = [homes > 1 ? choice.home : nil, choice.device.room ?? "Default Room"].compactMap(\.self).joined(separator: " · ")
            if groups.last?.title == title { groups[groups.count - 1].choices.append(choice) } else { groups.append((title, [choice])) }
        }
        return groups
    }
}
