import SwiftUI

struct HearthSplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var markVisible = false
    @State private var glowVisible = false
    @State private var wordmarkReveal = 0.0
    let onFinish: () -> Void

    private var dark: Bool { colorScheme == .dark }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color("LaunchBackground").ignoresSafeArea()
                RadialGradient(
                    colors: [Color(red: 0.55, green: 0.69, blue: 0.79).opacity(glowVisible ? (dark ? 0.2 : 0.24) : 0), .clear],
                    center: .center,
                    startRadius: 8,
                    endRadius: 240
                )
                .frame(width: min(geometry.size.width, 660), height: 540)
                .blur(radius: 14)
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)

                VStack(spacing: 18) {
                    Image(dark ? "HearthBrandMarkLight" : "HearthBrandMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 96, height: 96)
                        .offset(y: markVisible ? 0 : -10)
                        .opacity(markVisible ? 1 : 0)

                    Text("Hearth")
                        .font(.custom("NotoSerif-Regular", size: 48, relativeTo: .largeTitle).weight(.medium))
                        .foregroundStyle(wordmarkGradient)
                        .fixedSize()
                        .mask(alignment: .leading) {
                            GeometryReader { proxy in
                                Rectangle().frame(width: proxy.size.width * wordmarkReveal)
                            }
                        }
                }
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
        .task {
            guard !reduceMotion else {
                onFinish()
                return
            }
            withAnimation(.easeOut(duration: 0.28)) {
                glowVisible = true
                markVisible = true
            }
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { wordmarkReveal = 1 }
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.18)) { onFinish() }
        }
    }

    private var wordmarkGradient: LinearGradient {
        let colors = dark
            ? [Color.white, Color(red: 0.82, green: 0.89, blue: 0.94), Color(red: 0.68, green: 0.75, blue: 0.8)]
            : [Color(red: 0.102, green: 0.169, blue: 0.263), Color(red: 0.392, green: 0.522, blue: 0.647), Color(red: 0.267, green: 0.302, blue: 0.31)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}
