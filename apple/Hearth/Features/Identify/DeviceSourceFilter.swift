import SwiftUI

/// Narrows a device list to where its devices come from: everything, the server's, or this device's Apple Home.
enum DeviceSourceFilter: String, CaseIterable, Identifiable {
    case all, homeAssistant, appleHome

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "All"
        case .homeAssistant: "Home Assistant"
        case .appleHome: "Apple Home"
        }
    }

    func admits(homeKit: Bool) -> Bool {
        switch self {
        case .all: true
        case .homeAssistant: !homeKit
        case .appleHome: homeKit
        }
    }

    /// Worth offering only when a list holds devices from both sides.
    static func applies(to homeKit: some Sequence<Bool>) -> Bool {
        Set(homeKit).count == 2
    }
}

struct DeviceSourcePicker: View {
    @Binding var selection: DeviceSourceFilter

    var body: some View {
        Picker("Show", selection: $selection) {
            ForEach(DeviceSourceFilter.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("deviceSourceFilter")
    }
}
