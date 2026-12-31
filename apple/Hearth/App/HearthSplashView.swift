import SwiftUI

/// Match the system launch screen down to the asset's intrinsic size. Only the
/// overlay fades. The dashboard always renders at its final size underneath.
struct HearthSplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let ready: Bool
    let onFinish: (Animation) -> Void

    var body: some View {
        Color("LaunchBackground")
            .overlay { Image("LaunchStack") }
            .ignoresSafeArea()
            .accessibilityHidden(true)
            .task(id: ready) {
                if !ready {
                    // On a slow first connection, reveal Hearth’s existing
                    // progress and retry UI instead of blocking it indefinitely.
                    do { try await Task.sleep(for: .seconds(1.5)) }
                    catch { return }
                } else {
                    // Give the first layout a chance to commit even on a warm cache.
                    await Task.yield()
                }
                guard !Task.isCancelled else { return }
                onFinish(.easeInOut(duration: reduceMotion ? 0.15 : 0.38))
            }
    }
}
