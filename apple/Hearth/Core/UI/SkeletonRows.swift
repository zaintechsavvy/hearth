import SwiftUI

/// Placeholder rows shaped like a list's while it loads: redacted lines with a soft light drifting across them, held
/// still under Reduce Motion.
struct SkeletonRows: View {
    var count = 5
    var icon = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var phase: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                if index > 0 { Divider().padding(.leading, icon ? 32 : 0) }
                HStack(spacing: 12) {
                    if icon { Circle().frame(width: 20, height: 20) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(index.isMultiple(of: 2) ? "Kitchen pendants turned on" : "Front door was unlocked").font(.subheadline)
                        Text("Kitchen · by Alex").font(.caption)
                    }
                    Spacer(minLength: 8)
                    Text("6:42 PM").font(.caption)
                }
                .padding(.vertical, 10)
            }
        }
        .redacted(reason: .placeholder)
        .foregroundStyle(.secondary)
        .mask {
            LinearGradient(colors: [.black.opacity(0.45), .black, .black.opacity(0.45)], startPoint: UnitPoint(x: phase - 1, y: 0.5), endPoint: UnitPoint(x: phase, y: 0.5))
        }
        .onAppear {
            guard !reduce else { return }
            withAnimation(.linear(duration: 1.8).repeatForever(autoreverses: false)) { phase = 2 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}
