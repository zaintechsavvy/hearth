#if DEBUG
import SwiftUI
import UIKit
import WidgetKit

/// The widgets drawn at their iPhone sizes from the live home, for screenshots: launch with `-gallery widgets`.
struct WidgetGallery: View {
    let snapshot: HomeSnapshot
    @Environment(HomeStore.self) private var store

    private func first(_ filter: DeviceItem.Filter) -> Device? { snapshot.devices.first { $0.available && filter.matches($0) } }

    var body: some View {
        let garage = first(.garage).map { WidgetEntry(content: AccessWidgetView.Content(device: $0)) } ?? WidgetEntry()
        let lock = first(.lock).map { WidgetEntry(content: AccessWidgetView.Content(device: $0)) } ?? WidgetEntry()
        let climate: WidgetEntry<ClimateReading> = if case .thermostat(let e)? = first(.thermostat) { WidgetEntry(content: ClimateReading(e, item: DeviceItem(.thermostat(e)))) } else { WidgetEntry() }
        let camera = snapshot.devices.first { $0.kind == "camera" }.map { device in
            WidgetEntry(content: CameraWidgetView.Content(camera: CameraItem(id: device.id, name: device.name, room: device.room), still: DemoCameras.samples[device.id].flatMap { UIImage(named: $0)?.jpegData(compressionQuality: 0.8) }, takenAt: Date()))
        } ?? WidgetEntry()
        let room = snapshot.rooms.first.map { name in
            let on = snapshot.devices.filter { $0.room == name && $0.isOn }
            return WidgetEntry(content: RoomWidgetView.Content(room: RoomItem(id: name), on: on, temperature: nil))
        } ?? WidgetEntry()
        let activity: WidgetEntry<[ActivityEntry]> = if case .demo(let demo) = store.backend { WidgetEntry(content: demo.activity) } else { WidgetEntry() }
        ScrollView {
            VStack(spacing: 22) {
                HStack(spacing: 22) {
                    widget(HomeWidgetView(entry: WidgetEntry(content: WidgetTile.favourites(snapshot)), family: .systemSmall), .systemSmall)
                    widget(DeviceWidgetView(entry: WidgetEntry(content: first(.light)), family: .systemSmall), .systemSmall)
                }
                HStack(spacing: 22) {
                    widget(AccessWidgetView(entry: garage, family: .systemSmall, placeholder: "door.garage.closed"), .systemSmall)
                    widget(ThermostatWidgetView(entry: climate, family: .systemSmall), .systemSmall)
                }
                widget(AccessWidgetView(entry: lock, family: .systemMedium, placeholder: "lock"), .systemMedium)
                widget(ThermostatWidgetView(entry: climate, family: .systemMedium), .systemMedium)
                widget(CameraWidgetView(entry: camera, family: .systemMedium), .systemMedium, margins: false)
                widget(RoomWidgetView(entry: room, family: .systemMedium), .systemMedium)
                widget(SceneWidgetView(entry: WidgetEntry(content: SceneItem.all(in: snapshot)), family: .systemMedium), .systemMedium)
                widget(ActivityWidgetView(entry: activity, family: .systemLarge), .systemLarge)
                HStack(spacing: 14) {
                    lockScreen(ThermostatWidgetView(entry: climate, family: .accessoryCircular), width: 72, height: 72)
                    lockScreen(AccessWidgetView(entry: lock, family: .accessoryCircular, placeholder: "lock"), width: 72, height: 72)
                    lockScreen(DeviceWidgetView(entry: WidgetEntry(content: first(.light)), family: .accessoryCircular), width: 72, height: 72)
                }
                lockScreen(AccessWidgetView(entry: garage, family: .accessoryRectangular, placeholder: "door.garage.closed"), width: 172, height: 76)
            }
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity)
        }
        .background(LinearGradient(colors: [Color(hex: "#5b6b8c"), Color(hex: "#c98f6b")], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func widget(_ view: some View, _ family: WidgetFamily, margins: Bool = true) -> some View {
        let size = family == .systemSmall ? CGSize(width: 170, height: 170) : family == .systemMedium ? CGSize(width: 364, height: 170) : CGSize(width: 364, height: 382)
        return view.padding(margins ? 16 : 0)
            .frame(width: size.width, height: size.height)
            .background(WidgetSurface())
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
    }

    private func lockScreen(_ view: some View, width: CGFloat, height: CGFloat) -> some View {
        view.frame(width: width, height: height).foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
}
#endif
