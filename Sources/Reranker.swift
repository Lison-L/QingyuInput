import Foundation

struct RankedCandidate: Equatable {
    let text: String
    let comment: String
    let originalIndex: Int
    let score: Double
}

struct LearningState: Codable {
    var version: Int = 1
    // raw pinyin -> chosen text -> count
    var inputChoices: [String: [String: Int]] = [:]
    // context suffix + unit separator + raw pinyin -> chosen text -> count
    var contextualChoices: [String: [String: Int]] = [:]
    // previous character -> first character of the next committed word -> count
    var characterBigrams: [String: [String: Int]] = [:]
}

/// Small, fully local adaptation layer. Rime's dictionary and grammar model
/// provide the general ranking. This layer remembers the user's own choices,
/// especially when they deliberately picked an alternative to the default.
final class PersonalReranker {
    static let shared = PersonalReranker()

    private let fileURL: URL
    private var state: LearningState

    private init() {
        let directory = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Rime", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("qingyu-learning.json")
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(LearningState.self, from: data) {
            state = decoded
        } else {
            state = LearningState()
        }
    }

    private func contextKey(_ context: String) -> String {
        String(context.suffix(3)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func contextualKey(context: String, raw: String) -> String? {
        let suffix = contextKey(context)
        guard !suffix.isEmpty else { return nil }
        return suffix + "\u{1f}" + raw
    }

    func rank(_ candidates: [RimeCandidate], raw: String, context: String) -> [RankedCandidate] {
        let inputCounts = state.inputChoices[raw] ?? [:]
        let contextualCounts = contextualKey(context: context, raw: raw).flatMap { state.contextualChoices[$0] } ?? [:]
        let previous = context.last.flatMap { $0.isWhitespace ? nil : String($0) }
        let followingCounts = previous.flatMap { state.characterBigrams[$0] } ?? [:]

        return candidates.map { candidate in
            // A gentle log prior keeps Rime's ordering unless there is learned evidence.
            var score = -0.38 * log2(Double(candidate.originalIndex) + 1.0)
            if let count = inputCounts[candidate.text], count > 0 {
                score += 2.2 * log1p(Double(count))
            }
            if let count = contextualCounts[candidate.text], count > 0 {
                score += 3.0 * log1p(Double(count))
            }
            if let first = candidate.text.first, let count = followingCounts[String(first)], count > 0 {
                // Character continuations are weaker evidence than a full remembered word.
                score += min(1.4, 0.42 * log1p(Double(count)))
            }
            return RankedCandidate(text: candidate.text, comment: candidate.comment,
                                   originalIndex: candidate.originalIndex, score: score)
        }.sorted {
            if abs($0.score - $1.score) > 0.000_001 { return $0.score > $1.score }
            return $0.originalIndex < $1.originalIndex
        }
    }

    func record(raw: String, chosen: String, context: String) {
        guard !raw.isEmpty, !chosen.isEmpty else { return }
        increment(&state.inputChoices, outer: raw, inner: chosen)
        if let key = contextualKey(context: context, raw: raw) {
            increment(&state.contextualChoices, outer: key, inner: chosen)
        }
        if let previous = context.last, !previous.isWhitespace, let first = chosen.first {
            increment(&state.characterBigrams, outer: String(previous), inner: String(first))
        }
        persist()
    }

    private func increment(_ storage: inout [String: [String: Int]], outer: String, inner: String) {
        var values = storage[outer] ?? [:]
        values[inner] = min(9_999, (values[inner] ?? 0) + 1)
        storage[outer] = values
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(state) else { return }
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            QingyuLog.debug("could not persist learning: \(error)")
        }
    }

    func reset() {
        state = LearningState()
        try? FileManager.default.removeItem(at: fileURL)
    }
}

