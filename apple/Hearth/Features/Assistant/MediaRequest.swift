import Foundation

/// A request about music read from a question's words: "pause the music", "skip this song", "turn it up", "set the
/// kitchen speaker volume to 30". `target` holds the words left that may name a speaker or room, empty for whatever plays.
struct MediaRequest: Equatable {
    enum Action: String, CaseIterable {
        case play, pause, next, previous, louder, quieter, volume, mute, unmute
    }

    var action: Action
    var target: String
    var value: Double?

    private static let generic: Set<String> = [
        "the", "my", "our", "music", "song", "songs", "track", "tracks", "tune", "tunes", "it", "this", "that", "playback", "audio", "sound", "volume", "spotify",
        "please", "a", "bit", "little", "some", "in", "on", "at", "of", "playing", "to", "next", "previous", "again", "back", "up", "down", "current", "one",
    ]

    init(action: Action, target: String = "", value: Double? = nil) {
        self.action = action
        self.target = Self.speaker(target)
        self.value = value
    }

    /// The speaker or room words left once the words that only mean "the music" are gone.
    private static func speaker(_ words: String) -> String {
        words.split(separator: " ").map(String.init).filter { !generic.contains($0) }.joined(separator: " ")
    }

    /// `line` is the question's words, lowercased and joined by single spaces.
    static func parse(_ line: String) -> MediaRequest? {
        if let match = line.wholeMatch(of: /(?:set|turn|put|change) (?:the )?volume(?: (?:of|on|in|for) (.+?))? to (\d+)(?: ?%| percent)?/), let value = Double(match.2) {
            return MediaRequest(action: .volume, target: match.1.map(String.init) ?? "", value: value)
        }
        if let match = line.wholeMatch(of: /(?:set|turn|put|change) (?:the )?(.+?) volume to (\d+)(?: ?%| percent)?/), let value = Double(match.2) {
            return MediaRequest(action: .volume, target: String(match.1), value: value)
        }
        if let match = line.wholeMatch(of: /volume (?:to |at )?(\d+)(?: ?%| percent)?/), let value = Double(match.1) {
            return MediaRequest(action: .volume, value: value)
        }
        if let match = line.wholeMatch(of: /(?:turn|crank|bring) (?:up|down) (.+)/) ?? line.wholeMatch(of: /(?:turn|crank|bring) (.+?) (?:up|down)/),
           mentionsSound(String(match.1)) {
            return MediaRequest(action: line.contains(" down") ? .quieter : .louder, target: String(match.1))
        }
        if let match = line.wholeMatch(of: /(?:make )?(?:(.+?) )?(louder|quieter|softer)/) {
            return MediaRequest(action: match.2 == "louder" ? .louder : .quieter, target: match.1.map(String.init) ?? "")
        }
        if let match = line.wholeMatch(of: /(?:the )?(?:volume|music|sound) (up|down)/) {
            return MediaRequest(action: match.1 == "up" ? .louder : .quieter)
        }
        let power = line.wholeMatch(of: /(?:turn|switch|put) (on|off) (.+)/).map { (String($0.1), String($0.2)) }
            ?? line.wholeMatch(of: /(?:turn|switch|put) (.+) (on|off)/).map { (String($0.2), String($0.1)) }
        if let (state, target) = power, mentionsMusic(target) {
            return MediaRequest(action: state == "on" ? .play : .pause, target: target)
        }
        if let match = line.wholeMatch(of: /(?:play|skip to|go to|go) (?:the )?(next|previous|last) (?:song|track|one)(?: (?:on|in) (.+))?/) {
            return MediaRequest(action: match.1 == "next" ? .next : .previous, target: match.2.map(String.init) ?? "")
        }
        if let match = line.wholeMatch(of: /(?:skip|next)(?: (?:this|the|that))?(?: (?:song|track|one))?(?: (?:on|in) (.+))?(?: please)?/) {
            return MediaRequest(action: .next, target: match.1.map(String.init) ?? "")
        }
        if let match = line.wholeMatch(of: /(?:previous|go back|back)(?: (?:a |one )?(?:song|track))?(?: (?:on|in) (.+))?(?: please)?/) {
            return MediaRequest(action: .previous, target: match.1.map(String.init) ?? "")
        }
        if let match = line.wholeMatch(of: /(pause|stop|resume|unpause|continue|play|mute|unmute|silence)(?: (.+))?/) {
            let target = match.2.map(String.init) ?? ""
            if match.1 == "continue", !target.isEmpty, !mentionsMusic(target) { return nil }
            let action: Action = switch match.1 {
            case "pause", "stop": .pause
            case "mute", "silence": .mute
            case "unmute": .unmute
            default: .play
            }
            return MediaRequest(action: action, target: target)
        }
        return nil
    }

    private static func mentionsMusic(_ words: String) -> Bool {
        !Set(words.split(separator: " ").map(String.init)).isDisjoint(with: ["music", "song", "songs", "track", "spotify", "speaker", "speakers", "playback", "playing", "audio"])
    }

    private static func mentionsSound(_ words: String) -> Bool {
        mentionsMusic(words) || !Set(words.split(separator: " ").map(String.init)).isDisjoint(with: ["volume", "sound", "it"])
    }
}
