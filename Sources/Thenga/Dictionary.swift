import Foundation
import SQLite3
import NaturalLanguage

// MARK: - Models

struct SenseGroup: Identifiable, Hashable {
    let pos: PartOfSpeech
    let meanings: [String]
    var id: String { pos.rawValue }
}

struct WordEntry: Identifiable, Hashable {
    let id: Int64
    let word: String
    let groups: [SenseGroup]
    var meaningCount: Int { groups.reduce(0) { $0 + $1.meanings.count } }
}

struct WordSummary: Identifiable, Hashable {
    let id: Int64
    let word: String
    let preview: String
}

enum PartOfSpeech: String, CaseIterable {
    case noun = "n", verb = "v", adjective = "a", adverb = "adv", phrasalVerb = "phrv",
         idiom = "idm", phrase = "phr", pronoun = "pron", preposition = "prep",
         conjunction = "conj", interjection = "interj", abbreviation = "abbr",
         properNoun = "propn", auxiliaryVerb = "auxv", prefix = "pfx", suffix = "sfx",
         other = "-"

    init(code: String) { self = PartOfSpeech(rawValue: code) ?? .other }

    var label: String {
        switch self {
        case .noun: "noun"
        case .verb: "verb"
        case .adjective: "adjective"
        case .adverb: "adverb"
        case .phrasalVerb: "phrasal verb"
        case .idiom: "idiom"
        case .phrase: "phrase"
        case .pronoun: "pronoun"
        case .preposition: "preposition"
        case .conjunction: "conjunction"
        case .interjection: "interjection"
        case .abbreviation: "abbreviation"
        case .properNoun: "proper noun"
        case .auxiliaryVerb: "auxiliary verb"
        case .prefix: "prefix"
        case .suffix: "suffix"
        case .other: "other senses"
        }
    }

    var symbol: String {
        switch self {
        case .noun, .properNoun: "cube"
        case .verb, .auxiliaryVerb, .phrasalVerb: "figure.walk"
        case .adjective: "paintpalette"
        case .adverb: "gauge.with.dots.needle.33percent"
        case .idiom, .phrase: "quote.bubble"
        case .pronoun: "person"
        case .preposition, .conjunction: "link"
        case .interjection: "exclamationmark.bubble"
        case .abbreviation: "textformat.abc"
        case .prefix, .suffix: "puzzlepiece"
        case .other: "ellipsis.circle"
        }
    }

    /// Display order: the most common senses first, "other" last.
    var order: Int { PartOfSpeech.allCases.firstIndex(of: self) ?? 99 }
}

/// Result of resolving free text (a selection, a search query) against the dictionary.
enum LookupResult: Equatable {
    case empty
    case entry(WordEntry, matchedFrom: String?)        // matchedFrom: original form when a lemma was used
    case reverse(query: String, matches: [WordSummary]) // Malayalam → English
    case suggestions(query: String, words: [WordSummary])
}

// MARK: - Database

/// Read-only access to the bundled dictionary. All queries are indexed and run in well under a millisecond,
/// so they are executed synchronously on the main thread.
final class ThengaDictionary {
    static let shared = ThengaDictionary()

    private var db: OpaquePointer?
    private var statements: [String: OpaquePointer] = [:]
    private(set) var wordCount: Int = 0

    private init() {
        guard let url = Bundle.main.url(forResource: "thenga", withExtension: "db")
            ?? Self.devDatabaseURL() else {
            NSLog("Thenga: dictionary database not found")
            return
        }
        let uri = "file:\(url.path)?immutable=1"
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
        if sqlite3_open_v2(uri, &db, flags, nil) != SQLITE_OK {
            NSLog("Thenga: cannot open database: %@", String(cString: sqlite3_errmsg(db)))
            db = nil
            return
        }
        sqlite3_exec(db, "PRAGMA cache_size = -2048;", nil, nil, nil) // cap page cache at ~2 MB
        wordCount = Int(scalar("SELECT max(id) FROM words") ?? 0)
    }

    /// Fallback used when running the bare binary from `swift run` during development.
    private static func devDatabaseURL() -> URL? {
        let exe = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        var dir = exe.deletingLastPathComponent()
        for _ in 0..<6 {
            let candidate = dir.appendingPathComponent("Resources/thenga.db")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            dir = dir.deletingLastPathComponent()
        }
        return nil
    }

    // MARK: Statement helpers

    private func prepared(_ sql: String) -> OpaquePointer? {
        if let stmt = statements[sql] {
            sqlite3_reset(stmt)
            sqlite3_clear_bindings(stmt)
            return stmt
        }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v3(db, sql, -1, UInt32(SQLITE_PREPARE_PERSISTENT), &stmt, nil) == SQLITE_OK else {
            NSLog("Thenga: SQL error %@", String(cString: sqlite3_errmsg(db)))
            return nil
        }
        statements[sql] = stmt
        return stmt
    }

    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private func bind(_ stmt: OpaquePointer, _ values: [Any]) {
        for (i, value) in values.enumerated() {
            let idx = Int32(i + 1)
            switch value {
            case let s as String: sqlite3_bind_text(stmt, idx, s, -1, transient)
            case let n as Int64: sqlite3_bind_int64(stmt, idx, n)
            case let n as Int: sqlite3_bind_int64(stmt, idx, Int64(n))
            default: sqlite3_bind_null(stmt, idx)
            }
        }
    }

    private func rows(_ sql: String, _ values: [Any] = [], _ row: (OpaquePointer) -> Void) {
        guard db != nil, let stmt = prepared(sql) else { return }
        bind(stmt, values)
        while sqlite3_step(stmt) == SQLITE_ROW { row(stmt) }
        sqlite3_reset(stmt)
    }

    private func scalar(_ sql: String, _ values: [Any] = []) -> Int64? {
        var result: Int64?
        rows(sql, values) { result = sqlite3_column_int64($0, 0) }
        return result
    }

    private func text(_ stmt: OpaquePointer, _ col: Int32) -> String {
        guard let c = sqlite3_column_text(stmt, col) else { return "" }
        return String(cString: c)
    }

    // MARK: Queries

    func entry(for word: String) -> WordEntry? {
        var found: (Int64, String)?
        rows("SELECT id, word FROM words WHERE word = ?", [word]) { found = (sqlite3_column_int64($0, 0), text($0, 1)) }
        guard let (id, display) = found else { return nil }
        return entry(id: id, word: display)
    }

    func entry(id: Int64) -> WordEntry? {
        var display: String?
        rows("SELECT word FROM words WHERE id = ?", [id]) { display = text($0, 0) }
        return display.map { entry(id: id, word: $0) }
    }

    private func entry(id: Int64, word: String) -> WordEntry {
        var byPos: [PartOfSpeech: [String]] = [:]
        rows("SELECT pos, ml FROM senses WHERE word_id = ? ORDER BY rowid", [id]) { stmt in
            byPos[PartOfSpeech(code: text(stmt, 0)), default: []].append(text(stmt, 1))
        }
        let groups = byPos
            .map { SenseGroup(pos: $0.key, meanings: $0.value) }
            .sorted { $0.pos.order < $1.pos.order }
        return WordEntry(id: id, word: word, groups: groups)
    }

    /// Words starting with `prefix`; exact match first, then shortest first.
    func prefixSearch(_ prefix: String, limit: Int = 80) -> [WordSummary] {
        let p = prefix.trimmingCharacters(in: .whitespaces)
        guard !p.isEmpty else { return [] }
        var out: [WordSummary] = []
        rows("""
            SELECT w.id, w.word, (SELECT ml FROM senses WHERE word_id = w.id ORDER BY rowid LIMIT 1)
            FROM words w WHERE w.word >= ?1 AND w.word < ?1 || char(1114111)
            ORDER BY w.word = ?1 DESC, length(w.word), w.word LIMIT ?2
            """, [p, limit]) { stmt in
            out.append(WordSummary(id: sqlite3_column_int64(stmt, 0), word: text(stmt, 1), preview: text(stmt, 2)))
        }
        return out
    }

    /// English words whose Malayalam meaning starts with `query`.
    func reverseSearch(_ query: String, limit: Int = 80) -> [WordSummary] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        var out: [WordSummary] = []
        var seen = Set<Int64>()
        rows("""
            SELECT w.id, w.word, s.ml FROM senses s JOIN words w ON w.id = s.word_id
            WHERE s.ml >= ?1 AND s.ml < ?1 || char(1114111)
            ORDER BY s.ml = ?1 DESC, length(s.ml), length(w.word) LIMIT ?2
            """, [q, limit * 2]) { stmt in
            let id = sqlite3_column_int64(stmt, 0)
            if seen.insert(id).inserted, out.count < limit {
                out.append(WordSummary(id: id, word: text(stmt, 1), preview: text(stmt, 2)))
            }
        }
        return out
    }

    /// Phrases built on a word, e.g. "run" → "run away", "run down".
    func phrases(startingWith word: String, limit: Int = 24) -> [String] {
        var out: [String] = []
        rows("SELECT word FROM words WHERE word >= ?1 AND word < ?1 || char(1114111) ORDER BY length(word), word LIMIT ?2",
             [word + " ", limit]) { out.append(text($0, 0)) }
        return out
    }

    /// A stable "word of the day": single-word entries only, rotating daily.
    func wordOfTheDay(_ date: Date = .now) -> WordEntry? {
        let day = Int(date.timeIntervalSince1970 / 86_400)
        return randomWord(seed: day &* 7_919)
    }

    func randomWord(seed: Int = Int.random(in: 0..<Int.max)) -> WordEntry? {
        guard wordCount > 0 else { return nil }
        var s = seed
        for _ in 0..<40 {
            let id = Int64(abs(s % wordCount) + 1)
            if let e = entry(id: id), e.word.count > 3,
               e.word.allSatisfy({ $0.isLetter && $0.isASCII }), e.meaningCount >= 2 {
                return e
            }
            s = s &* 31 &+ 17
        }
        return nil
    }

    // MARK: Free-text resolution (selections, quick lookup)

    static func containsMalayalam(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x0D00...0x0D7F).contains($0.value) }
    }

    /// Cleans an arbitrary selection down to something we can look up.
    static func normalize(_ raw: String) -> String {
        let trimSet = CharacterSet.whitespacesAndNewlines
            .union(.punctuationCharacters).union(.symbols)
            .subtracting(CharacterSet(charactersIn: "-'.")) // keep inner hyphen/apostrophe/abbrev dots
        var s = raw.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        s = s.trimmingCharacters(in: trimSet.union(.whitespacesAndNewlines))
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "-'.\u{2019}\u{2018}\"“”"))
        s = s.replacingOccurrences(of: "\u{2019}", with: "'")
        return String(s.prefix(80))
    }

    func resolve(_ raw: String) -> LookupResult {
        let query = Self.normalize(raw)
        guard !query.isEmpty else { return .empty }

        if Self.containsMalayalam(query) {
            return .reverse(query: query, matches: reverseSearch(query, limit: 30))
        }
        if let e = entry(for: query) { return .entry(e, matchedFrom: nil) }

        for candidate in Self.baseForms(of: query) where candidate.caseInsensitiveCompare(query) != .orderedSame {
            if let e = entry(for: candidate) { return .entry(e, matchedFrom: query) }
        }
        // Fall back to the longest prefix that yields suggestions.
        var prefix = query
        while prefix.count > 1 {
            let words = prefixSearch(prefix, limit: 12)
            if !words.isEmpty { return .suggestions(query: query, words: words) }
            prefix.removeLast()
        }
        return .suggestions(query: query, words: [])
    }

    /// Candidate dictionary forms for an inflected word: NL lemma first, then suffix heuristics.
    static func baseForms(of word: String) -> [String] {
        let w = word.lowercased()
        var out: [String] = []
        func add(_ s: String) { if s.count > 1, !out.contains(s) { out.append(s) } }

        if !w.contains(" ") {
            let tagger = NLTagger(tagSchemes: [.lemma])
            tagger.string = w
            if let lemma = tagger.tag(at: w.startIndex, unit: .word, scheme: .lemma).0?.rawValue { add(lemma.lowercased()) }
        }
        if w.hasSuffix("'s") { add(String(w.dropLast(2))) }
        let rules: [(String, [String])] = [
            ("ies", ["y"]), ("ied", ["y"]), ("ier", ["y"]), ("iest", ["y"]), ("ily", ["y"]),
            ("sses", ["ss"]), ("xes", ["x"]), ("ches", ["ch"]), ("shes", ["sh"]), ("oes", ["o"]),
            ("ing", ["", "e"]), ("ed", ["", "e"]), ("es", ["", "e"]), ("s", [""]),
            ("est", ["", "e"]), ("er", ["", "e"]), ("ly", [""]), ("ness", [""]), ("ment", [""]),
        ]
        for (suffix, replacements) in rules where w.hasSuffix(suffix) && w.count > suffix.count + 2 {
            let stem = String(w.dropLast(suffix.count))
            for r in replacements { add(stem + r) }
            // running → run, stopped → stop
            if ["ing", "ed", "er", "est"].contains(suffix), let last = stem.last,
               stem.count > 2, stem.dropLast().last == last, !"aeiouls".contains(last) {
                add(String(stem.dropLast()))
            }
        }
        return out
    }
}
