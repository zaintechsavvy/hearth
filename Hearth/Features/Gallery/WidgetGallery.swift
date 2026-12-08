#if DEBUG
import SwiftUI
import WidgetKit

/// The widgets drawn at their iPhone sizes from the live home, for screenshots: launch with `-gallery widgets`.
struct WidgetGallery: View {
    let snapshot: HomeSnapshot

    var body: some View {
        let entry = HomeWidgetEntry(date: Date(), tiles: WidgetTile.favourites(snapshot))
        ScrollView {
            VStack(spacing: 22) {
                HStack(spacing: 22) {
                    widget(HomeWidgetView(entry: entry, family: .systemSmall), width: 170, height: 170)
                    VStack(spacing: 14) {
                        lockScreen(StatusWidgetView(entry: StatusEntry(.temperature, snapshot), family: .accessoryCircular), width: 72, height: 72)
                        lockScreen(StatusWidgetView(entry: StatusEntry(.lock, snapshot), family: .accessoryCircular), width: 72, height: 72)
                    }
                }
                widget(HomeWidgetView(entry: entry, family: .systemMedium), width: 364, height: 170)
                widget(HomeWidgetView(entry: entry, family: .systemLarge), width: 364, height: 382)
                lockScreen(StatusWidgetView(entry: StatusEntry(.garage, snapshot), family: .accessoryRectangular), width: 172, height: 76)
                lockScreen(StatusWidgetView(entry: StatusEntry(.temperature, snapshot), family: .accessoryInline), width: 300, height: 24)
            }
            .padding(.vertical, 30)
            .frame(maxWidth: .infinity)
        }
        .background(LinearGradient(colors: [Color(hex: "#5b6b8c"), Color(hex: "#c98f6b")], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func widget(_ view: some View, width: CGFloat, height: CGFloat) -> some View {
        view.padding(16)
            .frame(width: width, height: height)
            .background(LinearGradient(colors: [Color(hex: "#2b2622"), Color(hex: "#1b1917")], startPoint: .top, endPoint: .bottom))
            .clipShape(.rect(cornerRadius: 24, style: .continuous))
    }

    private func lockScreen(_ view: some View, width: CGFloat, height: CGFloat) -> some View {
        view.frame(width: width, height: height).foregroundStyle(.white).environment(\.colorScheme, .dark)
    }
}
#endif
