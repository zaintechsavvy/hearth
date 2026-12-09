import SwiftUI

/// A person's picture, or their initial on a colour of their own, ringed green while they are home.
struct PersonAvatar: View {
    let person: Entity<Person>
    var size: CGFloat = 40
    @Environment(HomeStore.self) private var store

    /// The web's `oklch(78% .08 hue)` faces with `oklch(28% .06 hue)` initials, for its six hues in order.
    private static let faces: [(fill: String, ink: String)] = [("#92bbea", "#102a45"), ("#95c69b", "#113117"), ("#e6a3aa", "#411b21"), ("#bbaee6", "#2b2243"), ("#e1a988", "#3f1f09"), ("#77c8c4", "#003230")]
    private var face: (fill: String, ink: String) { Self.faces[person.name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Self.faces.count] }

    var body: some View {
        ZStack {
            Circle().fill(Color(hex: face.fill))
            Text(person.name.prefix(1).uppercased()).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(Color(hex: face.ink))
            if let url = pictureURL {
                AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color.clear }.clipShape(.circle)
            }
        }
        .frame(width: size, height: size)
        .saturation(person.home ? 1 : 0.3)
        .opacity(person.home ? 1 : 0.62)
        .overlay(Circle().strokeBorder(person.home ? Color.green : Color.gray.opacity(0.45), lineWidth: 1.5).padding(-3.5))
        .padding(3.5)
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
