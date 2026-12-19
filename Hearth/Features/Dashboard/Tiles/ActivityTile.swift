import SwiftUI

/// The latest changes at home, read again whenever the home changes. A tap opens Activity. Rows keep their natural
/// height and only those that fit whole are shown, so a tall line is never squeezed or cut and the header never moves;
/// a wide tile reads in two columns, and a narrow one drops the icons before the words.
struct ActivityTile: View {
    let tile: Tile
    @Environment(HomeStore.self) private var store
    @Environment(\.showActivity) private var showActivity
    @State private var entries: [ActivityEntry]?
    @State private var error: String?
    @State private var narrow = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Activity").font(.subheadline.weight(.medium))
                Spacer()
                Text("See all").font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.secondary)
            } else if let entries, entries.isEmpty {
                Text("Nothing yet today.").font(.caption).foregroundStyle(.secondary)
            } else if let entries {
                WholeRows(spacing: 8) { rows(entries) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onGeometryChange(for: Bool.self) { $0.size.width - 36 <= 230 } action: { narrow = $0 }
        .tileSurface(.rest)
        .tileGesture(onTap: { showActivity(()) }, onHold: nil)
        .task(id: store.changes) {
            do {
                let latest = Array(ActivityGrouping.group(try await store.activity().entries).prefix(12))
                if latest != entries { entries = latest }
                error = nil
            } catch {
                if entries == nil { self.error = "The activity log is unavailable." }
            }
        }
    }

    @ViewBuilder private func rows(_ entries: [ActivityEntry]) -> some View {
        if tile.size.columns >= 4 {
            ForEach(Array(stride(from: 0, to: entries.count, by: 2)), id: \.self) { start in
                HStack(alignment: .top, spacing: 20) {
                    row(entries[start]).frame(maxWidth: .infinity, alignment: .leading)
                    Group { if start + 1 < entries.count { row(entries[start + 1]) } else { Color.clear } }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            ForEach(entries) { row($0) }
        }
    }

    private func row(_ entry: ActivityEntry) -> some View {
        ActivityRow(entry: entry, device: store.snapshot?.device(entry.deviceId), style: .tile, showsIcon: !narrow)
    }
}

/// Stacks rows at their natural height from the top, leaving out every row from the first that would not fit whole.
private struct WholeRows: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let heights = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height }
        return CGSize(width: proposal.width ?? 0, height: proposal.height ?? heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        var fits = true
        for subview in subviews {
            let height = subview.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil)).height
            fits = fits && y + height <= bounds.maxY + 0.5
            if fits {
                subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: height))
                y += height + spacing
            } else {
                subview.place(at: CGPoint(x: bounds.minX, y: bounds.maxY + 1), proposal: .zero)
            }
        }
    }
}

extension EnvironmentValues {
    @Entry var showActivity = EnvironmentAction<Void> { _ in }
}
