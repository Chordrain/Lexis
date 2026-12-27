import Foundation

/// Pure value-based search & ranking engine for word entries.
/// Ranking order when a query is present:
/// 1. Exact match (`normalizedTerm == query`)
/// 2. Prefix match (`normalizedTerm.hasPrefix(query)`), sorted alphabetically
/// 3. Substring match (`normalizedTerm.contains(query)`), sorted alphabetically
enum WordSearchRanker {
    enum MatchTier: Int, Comparable {
        case exact = 0
        case prefix = 1
        case substring = 2

        static func < (lhs: MatchTier, rhs: MatchTier) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    static func tier(for normalizedTerm: String, normalizedQuery: String) -> MatchTier? {
        guard !normalizedQuery.isEmpty else { return nil }
        if normalizedTerm == normalizedQuery {
            return .exact
        }
        if normalizedTerm.hasPrefix(normalizedQuery) {
            return .prefix
        }
        if normalizedTerm.contains(normalizedQuery) {
            return .substring
        }
        return nil
    }

    static func filterAndRank(_ entries: [WordEntry], query: String) -> [WordEntry] {
        let normalizedQuery = WordEntry.normalize(query)

        if normalizedQuery.isEmpty {
            return entries.sorted { lhs, rhs in
                compareAlphabetically(lhs, rhs)
            }
        }

        var matched: [(entry: WordEntry, tier: MatchTier)] = []
        matched.reserveCapacity(entries.count)

        for entry in entries {
            let candidate = entry.normalizedTerm.isEmpty
                ? WordEntry.normalize(entry.term)
                : entry.normalizedTerm
            if let matchTier = tier(for: candidate, normalizedQuery: normalizedQuery) {
                matched.append((entry, matchTier))
            }
        }

        matched.sort { lhs, rhs in
            if lhs.tier != rhs.tier {
                return lhs.tier < rhs.tier
            }
            return compareAlphabetically(lhs.entry, rhs.entry)
        }

        return matched.map(\.entry)
    }

    static func subtitleText(totalCount: Int, filteredCount: Int, query: String) -> String {
        let normalizedQuery = WordEntry.normalize(query)
        if normalizedQuery.isEmpty {
            return totalCount == 1 ? "1 word" : "\(totalCount) words"
        } else {
            return "\(filteredCount) found"
        }
    }

    private static func compareAlphabetically(_ lhs: WordEntry, _ rhs: WordEntry) -> Bool {
        if lhs.normalizedTerm != rhs.normalizedTerm {
            return lhs.normalizedTerm < rhs.normalizedTerm
        }
        let termOrder = lhs.term.localizedCompare(rhs.term)
        if termOrder != .orderedSame {
            return termOrder == .orderedAscending
        }
        return lhs.createdAt < rhs.createdAt
    }
}
