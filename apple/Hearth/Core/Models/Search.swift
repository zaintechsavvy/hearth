import Foundation

/// The words of a query, folded for matching, as the demo home's assistant reads a request.
enum Search {
    private static func fold(_ text: String) -> String { text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }

    static func terms(_ query: String) -> [String] { fold(query).split(whereSeparator: \.isWhitespace).map(String.init) }
}
