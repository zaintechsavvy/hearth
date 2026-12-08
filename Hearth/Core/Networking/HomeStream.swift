import Foundation

enum StreamMessage: Sendable {
    case snapshot(HomeSnapshot)
    case timers([HouseholdTimer])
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
                    let (bytes, response) = try await APIClient.streamSession.bytes(for: urlRequest)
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
                                let data = Data(line.dropFirst(5).utf8)
                                continuation.yield(.snapshot(try decoder.decode(HomeSnapshot.self, from: data)))
                                if let feed = try? decoder.decode(TimerFeed.self, from: data) { continuation.yield(.timers(feed.timers)) }
                            } else {
                                continuation.yield(.ping)
                            }
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
