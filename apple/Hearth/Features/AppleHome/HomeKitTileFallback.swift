import SwiftUI

/// HomeKit can finish discovery before HomeStore publishes the matching tile
/// (updates are batched for 100 ms). Only defer the fallback, never a live tile.
enum HomeKitTileWait: Equatable {
    case immediate, discovery, matching

    static func device(enabled: Bool, access: HomeKitCameras.Access, loaded: Bool) -> Self {
        guard enabled, access != .denied, access != .restricted else { return .immediate }
        return loaded ? .matching : .discovery
    }

    static func camera(_ missing: HomeKitCameras.Missing) -> Self {
        switch missing {
        case .off, .denied, .restricted: .immediate
        case .asking, .looking: .discovery
        case .unmatched: .matching
        }
    }

    var delay: Duration {
        switch self {
        case .immediate: .zero
        case .matching: .milliseconds(220)
        case .discovery: .milliseconds(1500)
        }
    }
}

struct HomeKitTileFallback<Content: View>: View {
    let wait: HomeKitTileWait
    @ViewBuilder let content: () -> Content
    @State private var elapsed: HomeKitTileWait?

    var body: some View {
        Group {
            if wait == .immediate || elapsed == wait {
                content()
            } else {
                Color.clear.tileSurface(.rest).opacity(0.8)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .task(id: wait) {
            elapsed = nil
            guard wait != .immediate else { return }
            do {
                try await Task.sleep(for: wait.delay)
                try Task.checkCancellation()
                elapsed = wait
            } catch { return }
        }
    }
}
