import Foundation

struct MarkdownDocument: Equatable, Sendable {
    let blocks: [MarkdownBlock]

    init(blocks: [MarkdownBlock]) {
        self.blocks = blocks
    }
}

struct OrderedListItem: Equatable, Sendable {
    let number: Int
    let inlines: [MarkdownInline]

    init(number: Int, inlines: [MarkdownInline]) {
        self.number = number
        self.inlines = inlines
    }
}

/// Strictly restricted block AST supporting only H1, H2, Unordered/Ordered Lists, and Paragraphs.
enum MarkdownBlock: Equatable, Sendable {
    case heading1([MarkdownInline])
    case heading2([MarkdownInline])
    case unorderedList([[MarkdownInline]])
    case orderedList([OrderedListItem])
    case paragraph([MarkdownInline])
}

/// Strictly restricted inline AST supporting only Bold, Italic, Underline, Links, and Plain Text.
enum MarkdownInline: Equatable, Sendable {
    case text(String)
    case bold([MarkdownInline])
    case italic([MarkdownInline])
    case underline([MarkdownInline])
    case link(label: [MarkdownInline], url: String)

    /// Flattens visible plain text (useful for inspection and testing).
    var plainText: String {
        switch self {
        case .text(let value):
            return value
        case .bold(let children), .italic(let children), .underline(let children):
            return children.map(\.plainText).joined()
        case .link(let label, _):
            return label.map(\.plainText).joined()
        }
    }
}
