import SwiftUI

/// A word clock filling the screen: a grid of letters with the time lit in words to five minutes, and a dot in a corner
/// for each minute past. The grids are `src/lib/word-clock.ts`'s.
struct WordFace: View {
    let settings: WallSettings
    let night: Bool

    private struct Grid {
        var rows: [String]
        var words: [String: (Int, Int, Int)]
    }

    private static let landscape = Grid(rows: ["ITLISAQUARTERX", "TWENTYFIVEHALF", "TENRTOPASTNINE", "ONESIXTHREETWO", "FOURFIVESEVENM", "EIGHTELEVENTEN", "TWELVEROCLOCKS"], words: [
        "it": (0, 0, 2), "is": (0, 3, 2), "a": (0, 5, 1), "quarter": (0, 6, 7), "twenty": (1, 0, 6), "fiveMinutes": (1, 6, 4), "half": (1, 10, 4),
        "tenMinutes": (2, 0, 3), "to": (2, 4, 2), "past": (2, 6, 4), "nine": (2, 10, 4), "one": (3, 0, 3), "six": (3, 3, 3), "three": (3, 6, 5), "two": (3, 11, 3),
        "four": (4, 0, 4), "five": (4, 4, 4), "seven": (4, 8, 5), "eight": (5, 0, 5), "eleven": (5, 5, 6), "ten": (5, 11, 3), "twelve": (6, 0, 6), "oclock": (6, 7, 6),
    ])
    private static let portrait = Grid(rows: ["ITLISASAMPM", "ACQUARTERDC", "TWENTYFIVEX", "HALFSTENFTO", "PASTERUNINE", "ONESIXTHREE", "FOURFIVETWO", "EIGHTELEVEN", "SEVENTWELVE", "TENSEOCLOCK"], words: [
        "it": (0, 0, 2), "is": (0, 3, 2), "a": (1, 0, 1), "quarter": (1, 2, 7), "twenty": (2, 0, 6), "fiveMinutes": (2, 6, 4), "half": (3, 0, 4), "tenMinutes": (3, 5, 3),
        "to": (3, 9, 2), "past": (4, 0, 4), "nine": (4, 7, 4), "one": (5, 0, 3), "six": (5, 3, 3), "three": (5, 6, 5), "four": (6, 0, 4), "five": (6, 4, 4), "two": (6, 8, 3),
        "eight": (7, 0, 5), "eleven": (7, 5, 6), "seven": (8, 0, 5), "twelve": (8, 5, 6), "ten": (9, 0, 3), "oclock": (9, 5, 6),
    ])
    private static let hours = ["twelve", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven"]
    private static let minuteWords: [[String]] = [
        [], ["fiveMinutes", "past"], ["tenMinutes", "past"], ["a", "quarter", "past"], ["twenty", "past"], ["twenty", "fiveMinutes", "past"],
        ["half", "past"], ["twenty", "fiveMinutes", "to"], ["twenty", "to"], ["a", "quarter", "to"], ["tenMinutes", "to"], ["fiveMinutes", "to"],
    ]

    /// The words lit for `date`, and how many minutes past the last five, shown as dots.
    private static func words(_ date: Date) -> (words: [String], extra: Int) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let minute = parts.minute ?? 0, step = minute / 5
        let hour = hours[((parts.hour ?? 0) + (step > 6 ? 1 : 0)) % 12]
        return (["it", "is"] + minuteWords[step] + [hour] + (step == 0 ? ["oclock"] : []), minute % 5)
    }

    var body: some View {
        let red = night && settings.nightRed
        let ink = red ? WallPalette.nightRed : WallPalette.pick(WallPalette.clock, settings).color
        GeometryReader { proxy in
            let size = proxy.size
            let grid = size.width < size.height ? Self.portrait : Self.landscape
            let columns = grid.rows[0].count, rows = grid.rows.count
            let font = min(size.width * 0.88 / CGFloat(columns), size.height * 0.82 / CGFloat(rows)) * 0.56
            let dot = min(size.width, size.height) * 0.011
            WallTimeline { date in
                let time = Self.words(date)
                let lit = Set(time.words.flatMap { word -> [Int] in
                    guard let (row, column, length) = grid.words[word] else { return [] }
                    return (column..<column + length).map { row * 100 + $0 }
                })
                ZStack {
                    VStack(spacing: 0) {
                        ForEach(Array(grid.rows.enumerated()), id: \.offset) { r, row in
                            HStack(spacing: 0) {
                                ForEach(Array(row.enumerated()), id: \.offset) { c, letter in
                                    let on = lit.contains(r * 100 + c)
                                    Text(String(letter))
                                        .font(.system(size: font, weight: .regular))
                                        .foregroundStyle(on ? ink : ink.opacity(0.12))
                                        .shadow(color: on && !red ? ink.opacity(0.4) : .clear, radius: font * 0.3)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                            }
                        }
                    }
                    .padding(.vertical, size.height * 0.09)
                    .padding(.horizontal, size.width * 0.06)
                    ForEach(0..<4, id: \.self) { corner in
                        Circle()
                            .fill(corner < time.extra ? ink : ink.opacity(0.14))
                            .frame(width: dot, height: dot)
                            .position(x: corner == 0 || corner == 3 ? size.width * 0.03 + dot / 2 : size.width * 0.97 - dot / 2,
                                      y: corner < 2 ? size.height * 0.045 + dot / 2 : size.height * 0.955 - dot / 2)
                    }
                }
                .animation(.easeInOut(duration: 1.2), value: lit)
                .accessibilityElement()
                .accessibilityLabel(ClockWords.time(date))
            }
        }
    }
}
