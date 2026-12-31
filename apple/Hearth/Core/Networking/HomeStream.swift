import Foundation

enum StreamMessage: Sendable {
    case snapshot(HomeSnapshot)
    /// The server wrote a line to Activity, which a snapshot sent before could not show yet.
    case activity
    case ping
}

extension APIClient {
    /// The `/api/home/stream` Server-Sent Events, decoded off the main actor. The server sends one `data:` line per event,
    /// so each one is dispatched as it arrives under the last `event:` name seen.
    func homeStream() -> AsyncThrowingStream<StreamMessage, any Error> {
        var request = request("/api/home/stream")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 60
        let urlRequest = request
        return AsyncThrowingStream { continuation in
            let task = Task.detached(priority: .userInitiated) {
                do {
                    let (bytes, response) = try await APIClient.streamSession.bytes(for: try await routed(urlRequest))
                    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                        throw APIError(status: (response as? HTTPURLResponse)?.statusCode ?? 0, message: "The live connection was refused.")
                    }
                    let decoder = JSONDecoder()
                    var event = "message"
                    for try await line in bytes.lines {
                        if line.hasPrefix("event:") {
                            event = line.dropFirst(6).trimmingCharacters(in: .whitespaces)
                        } else if line.hasPrefix("data:") {
                            if event == "snapshot" {
                                let snapshot = try decoder.decode(HomeSnapshot.self, from: Data(line.dropFirst(5).utf8))
                                continuation.yield(.snapshot(snapshot))
                            } else if event == "activity" {
                                continuation.yield(.activity)
                            } else {
                                continuation.yield(.ping)
                            }
                        }
                    }
                    continuation.finish()
                } catch {
                    if let error = error as? URLError, error.code != .networkConnectionLost, ServerRoute.connectionErrors.contains(error.code) { ServerRoute.shared.forget() }
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
