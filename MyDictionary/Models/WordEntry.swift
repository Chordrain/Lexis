import Foundation
import SwiftData

@Model
final class WordEntry {
    var id: UUID
    var term: String
    var normalizedTerm: String
    var noteMarkdown: String
    var createdAt: Date
    var updatedAt: Date

    init(term: String, noteMarkdown: String = "") {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        self.id = UUID()
        self.term = trimmed
        self.normalizedTerm = Self.normalize(trimmed)
        self.noteMarkdown = noteMarkdown
        self.createdAt = .now
        self.updatedAt = .now
    }

    func updateTerm(_ newTerm: String) {
        self.term = newTerm
        self.normalizedTerm = Self.normalize(newTerm)
        self.updatedAt = .now
    }

    func updateNote(_ newMarkdown: String) {
        guard noteMarkdown != newMarkdown else { return }
        self.noteMarkdown = newMarkdown
        self.updatedAt = .now
    }

    static func normalize(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
