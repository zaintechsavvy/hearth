import AppIntents
import SwiftUI
import WidgetKit

struct CameraConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Camera"
    static let description = IntentDescription("Choose a camera.")

    @Parameter(title: "Camera") var camera: CameraItem?
}

struct CameraWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.camera", intent: CameraConfiguration.self, provider: HomeProvider<CameraConfiguration, CameraWidgetView.Content>(
            make: { configuration, snapshot in
                let cameras = snapshot.cameras.map { CameraItem(id: "camera:\($0.id)", name: $0.name, room: nil) }
                    + snapshot.devices.filter { $0.kind == "camera" && $0.available }.map { CameraItem(id: $0.id, name: $0.name, room: $0.room) }
                let camera = configuration.camera.map { chosen in cameras.first { $0.id == chosen.id } } ?? cameras.first
                return camera.map { CameraWidgetView.Content(camera: $0, takenAt: Date()) }
            },
            finish: { content in
                var content = content
                content.still = await WidgetImages.still(content.camera)
                return content
            },
            refresh: { _ in 10 * 60 }
        )) { entry in
            FamilyView { CameraWidgetView(entry: entry, family: $0) }
        }
        .configurationDisplayName("Camera")
        .description("See a camera's latest picture, and open it live with a tap.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
        .contentMarginsDisabled()
    }
}

struct SceneConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Scenes"
    static let description = IntentDescription("Choose the scenes to show, in order.")

    @Parameter(title: "Scenes", size: [.systemSmall: 3, .systemMedium: 4]) var scenes: [SceneItem]?
}

struct SceneWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.scenes", intent: SceneConfiguration.self, provider: HomeProvider<SceneConfiguration, [SceneItem]>(
            make: { configuration, snapshot in
                let all = SceneItem.all(in: snapshot)
                guard let picked = configuration.scenes, !picked.isEmpty else { return Array(all.prefix(4)) }
                return picked.compactMap { scene in all.first { $0.id == scene.id } }
            }
        )) { entry in
            FamilyView { SceneWidgetView(entry: entry, family: $0) }
        }
        .configurationDisplayName("Scenes")
        .description("Run a scene, or a few of them, with a tap.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct RoomConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Room"
    static let description = IntentDescription("Choose a room.")

    @Parameter(title: "Room") var room: RoomItem?
}

struct RoomWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.room", intent: RoomConfiguration.self, provider: HomeProvider<RoomConfiguration, RoomWidgetView.Content>(
            make: { configuration, snapshot in
                func on(_ room: String) -> [Device] { snapshot.devices.filter { $0.room == room && $0.available && $0.isOn } }
                guard let room = configuration.room?.id ?? snapshot.rooms.first(where: { !on($0).isEmpty }) ?? snapshot.rooms.first, snapshot.rooms.contains(room) else { return nil }
                let inRoom = snapshot.devices.filter { $0.room == room && $0.available }
                let temperature: Double? = inRoom.lazy.compactMap { device -> Double? in
                    switch device {
                    case .thermostat(let e): e.current
                    case .sensor(let e) where e.sensorClass == "temperature": e.value
                    default: nil
                    }
                }.first
                let lit = on(room)
                return RoomWidgetView.Content(room: RoomItem(id: room), on: lit, temperature: temperature)
            }
        )) { entry in
            FamilyView { RoomWidgetView(entry: entry, family: $0) }
        }
        .configurationDisplayName("Room")
        .description("See what is on in a room and how warm it is, and turn it all off.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NowPlayingConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Now playing"
    static let description = IntentDescription("Choose a speaker, or leave it empty for whatever plays on your starred speakers.")

    @Parameter(title: "Speaker", optionsProvider: SpeakerOptions()) var speaker: DeviceItem?
}

struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.nowplaying", intent: NowPlayingConfiguration.self, provider: HomeProvider<NowPlayingConfiguration, NowPlayingWidgetView.Content>(
            make: { configuration, snapshot in
                let players = Speakers.players(snapshot.devices)
                if let speaker = configuration.speaker { return players.first { $0.id == speaker.id }.map { NowPlayingWidgetView.Content(player: $0) } }
                let starred = players.filter { Speakers.playsOnFavourite($0, AppGroup.favouriteSpeakers) }
                return (starred.first { $0.playing && $0.title != nil } ?? starred.first { $0.title != nil }).map { NowPlayingWidgetView.Content(player: $0) }
            },
            finish: { content in
                var content = content
                content.cover = await WidgetImages.cover(content.player.artwork)
                return content
            },
            refresh: { $0.player.playing ? 5 * 60 : 15 * 60 }
        )) { entry in
            FamilyView { NowPlayingWidgetView(entry: entry, family: $0) }
        }
        .configurationDisplayName("Now playing")
        .description("Play, pause and skip the music playing at home.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct ActivityFeedConfiguration: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Activity"
    static let description = IntentDescription("Choose a room, or leave it empty for the whole home.")

    @Parameter(title: "Room") var room: RoomItem?
}

struct ActivityWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "com.zaintechsavvy.hearth.activity", intent: ActivityFeedConfiguration.self, provider: HomeProvider<ActivityFeedConfiguration, ActivityFeed>(
            make: { configuration, _ in ActivityFeed(room: configuration.room?.id) },
            finish: { feed in
                var feed = feed
                feed.entries = (try? await HomeService.activity(room: feed.room)) ?? []
                return feed
            },
            refresh: { _ in 10 * 60 }
        )) { entry in
            FamilyView { ActivityWidgetView(entry: WidgetEntry(date: entry.date, content: entry.content?.entries, message: entry.message), family: $0) }
        }
        .configurationDisplayName("Activity")
        .description("See the latest things that happened at home, and who did them.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct ActivityFeed: Sendable {
    var room: String?
    var entries: [ActivityEntry] = []
}
