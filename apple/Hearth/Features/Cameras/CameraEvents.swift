import AVKit
import SwiftUI

/// Something a camera's detector saw, as `/api/devices/<id>/camera/events` lists it.
struct CameraEvent: Decodable, Identifiable, Hashable, Sendable {
    var id: String
    var camera: String
    var label: String
    var subLabel: String?
    var start: String
    var end: String?
    var zones: [String]
    var snapshot: Bool
    var clip: Bool

    var title: String { subLabel.map { "\(Self.words(label)): \($0)" } ?? Self.words(label) }

    static func words(_ name: String) -> String {
        let words = name.replacingOccurrences(of: "_", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    var date: Date? { ISO8601.parse(start) }

    var when: String {
        guard let date else { return "" }
        return Calendar.current.isDateInToday(date) ? date.formatted(date: .omitted, time: .shortened) : date.formatted(.dateTime.weekday().month().day().hour().minute())
    }
}

enum EventGroup: String, CaseIterable, Identifiable {
    case person, car, animal, package

    var id: String { rawValue }
    var label: String {
        switch self {
        case .person: "People"
        case .car: "Cars"
        case .animal: "Animals"
        case .package: "Packages"
        }
    }
}

extension APIClient {
    func cameraEvents(_ deviceId: String, groups: Set<EventGroup>) async throws -> [CameraEvent] {
        struct Reply: Decodable { var events: [CameraEvent] }
        let labels = EventGroup.allCases.filter(groups.contains).map(\.rawValue).joined(separator: ",")
        return try await get("/api/devices/\(Self.escape(deviceId))/camera/events?labels=\(labels)", as: Reply.self).events
    }

    static func eventMedia(_ deviceId: String, _ event: CameraEvent, _ file: String) -> String {
        "/api/devices/\(escape(deviceId))/camera/events/\(escape(event.id))/\(file)"
    }
}

/// A camera's recent detections, kept for the full screen view. `available` stays false for cameras that keep none,
/// which Hearth answers with a 404.
@MainActor
@Observable
final class CameraEventList {
    let deviceId: String
    let client: APIClient
    private(set) var events: [CameraEvent]?
    private(set) var available = false
    private(set) var error: String?
    var groups: Set<EventGroup> = []

    init(deviceId: String, client: APIClient) {
        self.deviceId = deviceId
        self.client = client
    }

    func load() async {
        do {
            events = try await client.cameraEvents(deviceId, groups: groups)
            available = true
            error = nil
        } catch let failure as APIError where failure.status == 404 {
            available = false
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}

struct CameraEventsSheet: View {
    let list: CameraEventList

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ChipFlow {
                        ForEach(EventGroup.allCases) { group in
                            ChoiceChip(label: group.label, selected: list.groups.contains(group)) {
                                if list.groups.contains(group) { list.groups.remove(group) } else { list.groups.insert(group) }
                            }
                        }
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                }
                if let error = list.error {
                    Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                } else if let events = list.events {
                    if events.isEmpty {
                        Text(list.groups.isEmpty ? "Nothing detected recently." : "Nothing like that detected recently.").foregroundStyle(.secondary)
                    }
                    ForEach(events) { event in
                        NavigationLink(value: event) { CameraEventRow(event: event, list: list) }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Events")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: CameraEvent.self) { CameraEventDetail(event: $0, list: list) }
            .refreshable { await list.load() }
            .task(id: list.groups) { await list.load() }
        }
    }
}

private struct CameraEventRow: View {
    let event: CameraEvent
    let list: CameraEventList

    var body: some View {
        HStack(spacing: 12) {
            EventPicture(path: APIClient.eventMedia(list.deviceId, event, event.snapshot ? "snapshot.jpg?height=180" : "thumbnail.jpg"), client: list.client)
                .frame(width: 96, height: 54)
                .clipShape(.rect(cornerRadius: 8, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).font(.subheadline.weight(.medium)).lineLimit(1)
                Text("\(event.camera) · \(event.end == nil ? "Now" : event.when)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(event.clip ? "Plays the clip" : "Shows the snapshot")
    }
}

private struct CameraEventDetail: View {
    let event: CameraEvent
    let list: CameraEventList
    @State private var player: AVPlayer?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                if event.clip {
                    VideoPlayer(player: player).background(Color.black)
                } else {
                    EventPicture(path: APIClient.eventMedia(list.deviceId, event, event.snapshot ? "snapshot.jpg" : "thumbnail.jpg"), client: list.client, fit: true)
                }
            }
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 12, style: .continuous))
            Text(([event.camera, event.when] + event.zones.map(CameraEvent.words)).joined(separator: " · "))
                .font(.subheadline).foregroundStyle(.secondary)
            Spacer()
        }
        .padding()
        .navigationTitle(event.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard event.clip, player == nil else { return }
            let (url, headers) = list.client.playable(APIClient.eventMedia(list.deviceId, event, "clip.mp4"))
            let player = AVPlayer(playerItem: AVPlayerItem(asset: AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])))
            player.preventsDisplaySleepDuringVideoPlayback = false
            self.player = player
            DisplayHolds.track(player)
            player.play()
        }
        .onDisappear { player?.pause() }
    }
}

private struct EventPicture: View {
    let path: String
    let client: APIClient
    var fit = false
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.gray.opacity(0.14)
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: fit ? .fit : .fill)
            } else if failed {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
        }
        .task(id: path) {
            guard let data = try? await client.download(path),
                  let image = await Task.detached(operation: { UIImage(data: data)?.preparingForDisplay() }).value else { failed = true; return }
            self.image = image
        }
    }
}
