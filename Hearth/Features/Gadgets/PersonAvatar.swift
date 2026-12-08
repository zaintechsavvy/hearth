import SwiftUI

/// A person's picture, or their initial on a colour of their own, ringed green while they are home.
struct PersonAvatar: View {
    let person: Entity<Person>
    var size: CGFloat = 40
    @Environment(HomeStore.self) private var store

    private static let hues: [Double] = [252, 148, 12, 295, 52, 192]
    private var hue: Double { Self.hues[person.name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Self.hues.count] }

    var body: some View {
        ZStack {
            Circle().fill(Color(hue: hue / 360, saturation: 0.42, brightness: 0.86).gradient)
            Text(person.name.prefix(1).uppercased()).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white)
            if let url = pictureURL {
                AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }.clipShape(.circle)
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(person.home ? Color.green : Color.primary.opacity(0.12), lineWidth: person.home ? 2.5 : 1).padding(-3))
        .padding(3)
        .accessibilityHidden(true)
    }

    private var pictureURL: URL? {
        guard let picture = person.picture else { return nil }
        if picture.hasPrefix("http") { return URL(string: picture) }
        if case .server(let client) = store.backend { return URL(string: client.server.absoluteString + picture) }
        return nil
    }
}

extension Entity<Person> {
    var whereabouts: String { fields.home ? "Home" : fields.place ?? "Away" }
}
