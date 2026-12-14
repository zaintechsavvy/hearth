import Foundation

extension HomeStore {
    /// Saves new options for one tile by saving its page's layout, as the web's tile editor does.
    func saveOptions(_ tileId: String, _ change: (inout TileOptions) -> Void) async throws {
        guard let page = snapshot?.pages.first(where: { $0.layout.contains { $0.id == tileId } }) else { return }
        let layout = page.layout.map { saved in
            guard saved.id == tileId else { return saved }
            var next = saved
            var options = saved.options ?? TileOptions()
            change(&options)
            next.options = options
            return next
        }
        try await perform("saveLayout", JSONValue(portable(layout, page: page.id)), .string(page.id))
    }
}
