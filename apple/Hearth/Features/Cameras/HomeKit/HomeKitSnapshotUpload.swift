import OSLog
import UIKit

/// Sends the server, which can't reach HomeKit, a still of an Apple Home camera on screen so the web can show it, at most
/// once a minute per camera. It goes under the id in the tile's link, which the web knows it by, even where this device
/// matched that link to its own camera under another id. HomeKit hands out no image data, so the still is drawn from the camera's view, and a drawing
/// that comes out blank, as `HMCameraView` can draw, is dropped.
@MainActor
enum HomeKitSnapshotUpload {
    private static let every: TimeInterval = 60
    nonisolated private static let width: CGFloat = 960
    nonisolated private static let largest = 614_400
    nonisolated private static let log = Logger(subsystem: "Hearth", category: "HomeKitSnapshotUpload")
    private static var sentAt: [String: Date] = [:]

    static func send(_ feed: CameraFeed, as link: String?, to backend: Backend, now: Bool = false) {
        guard case .server(let client) = backend, feed.homeKit?.sample == nil, let id = HomeKitCameras.id(link), id.wholeMatch(of: /[\w-]{1,100}/) != nil,
              now || Date().timeIntervalSince(sentAt[id] ?? .distantPast) >= every,
              let image = feed.homeKitStill() else { return }
        sentAt[id] = Date()
        Task.detached(priority: .utility) {
            guard let jpeg = jpeg(image) else { return log.debug("Skipped a blank or oversized still of Apple Home camera \(id)") }
            do {
                try await client.uploadHomeKitSnapshot(id, jpeg: jpeg)
            } catch {
                log.debug("Couldn't upload a still of Apple Home camera \(id): \(error.localizedDescription)")
            }
        }
    }

    nonisolated private static func jpeg(_ image: UIImage) -> Data? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        guard pixels.width > 0 else { return nil }
        let ratio = min(1, width / pixels.width)
        let size = CGSize(width: (pixels.width * ratio).rounded(), height: (pixels.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard !blank(small), let data = small.jpegData(compressionQuality: 0.6), data.count <= largest, data.starts(with: [0xFF, 0xD8, 0xFF]) else { return nil }
        return data
    }

    /// Whether an 8 by 8 reduction of the picture is all one shade.
    nonisolated private static func blank(_ image: UIImage) -> Bool {
        guard let picture = image.cgImage else { return true }
        let side = 8
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return true }
        let levels = stride(from: 0, to: bytes.count, by: 4).map { Int(bytes[$0]) + Int(bytes[$0 + 1]) + Int(bytes[$0 + 2]) }
        return (levels.max() ?? 0) - (levels.min() ?? 0) < 24
    }
}
