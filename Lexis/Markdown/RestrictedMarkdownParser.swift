import Foundation

/// Lightweight whitelist-only Markdown parser.
///
/// Supported syntax (7 categories ONLY):
/// 1. Heading 1 (`# `)
/// 2. Heading 2 (`## `)
/// 3. Bold (`**text**` / `__text__`)
/// 4. Italic (`*text*` / `_text_`)
/// 5. Underline (`++text++` / `<u>text</u>`)
/// 6. Lists (`- item`, `* item`, `1. item`)
/// 7. Links (`[label](url)`)
///
/// Everything else (images `![alt](url)`, formulas `$...$`, blockquotes `> `,
/// inline code `` `code` ``, fenced code blocks ```` ``` ````, H3+ `### `,
/// strikethrough `~~...~~`, tables, horizontal rules, HTML tags other than `<u>`)
/// is preserved verbatim as plain literal text.
enum RestrictedMarkdownParser {

    // MARK: - Public Entry Point

    static func parse(_ markdown: String) -> MarkdownDocument {
        guard !markdown.isEmpty else {
            return MarkdownDocument(blocks: [])
        }

        let normalized = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let lines = normalized.components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []

        var paragraphBuffer: [[MarkdownInline]] = []
        var unorderedBuffer: [[MarkdownInline]] = []
        var orderedBuffer: [OrderedListItem] = []

        func flushParagraph() {
            guard !paragraphBuffer.isEmpty else { return }
            var combined: [MarkdownInline] = []
            for (idx, lineInlines) in paragraphBuffer.enumerated() {
                if idx > 0 {
                    combined.append(.text("\n"))
                }
                combined.append(contentsOf: lineInlines)
            }
            blocks.append(.paragraph(mergeAdjacentText(combined)))
            paragraphBuffer.removeAll(keepingCapacity: true)
        }

        func flushUnordered() {
            guard !unorderedBuffer.isEmpty else { return }
            blocks.append(.unorderedList(unorderedBuffer))
            unorderedBuffer.removeAll(keepingCapacity: true)
        }

        func flushOrdered() {
            guard !orderedBuffer.isEmpty else { return }
            blocks.append(.orderedList(orderedBuffer))
            orderedBuffer.removeAll(keepingCapacity: true)
        }

        func flushAll() {
            flushParagraph()
            flushUnordered()
            flushOrdered()
        }

        var index = 0
        while index < lines.count {
            let line = lines[index]

            // Blank line separates blocks
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                flushAll()
                index += 1
                continue
            }

            // Non-whitelisted fenced code blocks (` ``` `): keep every character verbatim as plain text
            if let fenceTickCount = leadingBacktickFenceCount(in: line),
               let closingIndex = findClosingFence(in: lines, from: index + 1, minTicks: fenceTickCount) {
                flushAll()
                let verbatimFence = lines[index...closingIndex].joined(separator: "\n")
                blocks.append(.paragraph([.text(verbatimFence)]))
                index = closingIndex + 1
                continue
            }

            // Thematic breaks (`---`, `***`, `___`, `- - -`, `* * *`) are NOT whitelisted -> keep literal
            if isThematicBreakLine(line) {
                flushUnordered()
                flushOrdered()
                paragraphBuffer.append([.text(line)])
                index += 1
                continue
            }

            // 1. Heading 1: strictly `# ` (one `#` followed by space and non-empty text)
            if let h1Content = matchHeading(line, level: 1) {
                flushAll()
                blocks.append(.heading1(parseInlines(h1Content)))
                index += 1
                continue
            }

            // 2. Heading 2: strictly `## ` (two `#` followed by space and non-empty text)
            if let h2Content = matchHeading(line, level: 2) {
                flushAll()
                blocks.append(.heading2(parseInlines(h2Content)))
                index += 1
                continue
            }

            // 6a. Unordered list item: `- ` or `* ` at start of line
            if let unorderedItem = matchUnorderedListItem(line) {
                flushParagraph()
                flushOrdered()
                unorderedBuffer.append(parseInlines(unorderedItem))
                index += 1
                continue
            }

            // 6b. Ordered list item: `<digits>. ` at start of line
            if let (number, orderedItem) = matchOrderedListItem(line) {
                flushParagraph()
                flushUnordered()
                orderedBuffer.append(OrderedListItem(number: number, inlines: parseInlines(orderedItem)))
                index += 1
                continue
            }

            // Everything else (including `### H3+`, `> blockquote`, tables, plain paragraphs)
            flushUnordered()
            flushOrdered()
            paragraphBuffer.append(parseInlines(line))
            index += 1
        }

        flushAll()
        return MarkdownDocument(blocks: blocks)
    }

    // MARK: - Block Helpers

    private static func leadingBacktickFenceCount(in line: String) -> Int? {
        guard line.hasPrefix("```") else { return nil }
        var count = 0
        for ch in line {
            if ch == "`" {
                count += 1
            } else {
                break
            }
        }
        return count >= 3 ? count : nil
    }

    private static func findClosingFence(in lines: [String], from startIndex: Int, minTicks: Int) -> Int? {
        guard startIndex < lines.count else { return nil }
        for idx in startIndex..<lines.count {
            let candidate = lines[idx]
            var ticks = 0
            var onlyWhitespaceAfter = true
            for ch in candidate {
                if ch == "`" && onlyWhitespaceAfter {
                    ticks += 1
                } else if ch.isWhitespace {
                    onlyWhitespaceAfter = true
                    break
                } else {
                    ticks = 0
                    break
                }
            }
            if ticks >= minTicks {
                let remainder = candidate.dropFirst(ticks)
                if remainder.allSatisfy(\.isWhitespace) {
                    return idx
                }
            }
        }
        return nil
    }

    private static func isThematicBreakLine(_ line: String) -> Bool {
        let stripped = line.filter { !$0.isWhitespace }
        guard stripped.count >= 3, let first = stripped.first else { return false }
        guard first == "-" || first == "*" || first == "_" else { return false }
        return stripped.allSatisfy { $0 == first }
    }

    private static func matchHeading(_ line: String, level: Int) -> String? {
        let prefix = String(repeating: "#", count: level) + " "
        guard line.hasPrefix(prefix) else { return nil }
        let rest = line.dropFirst(prefix.count).drop { $0 == " " }
        guard !rest.isEmpty else { return nil }
        return String(rest)
    }

    private static func matchUnorderedListItem(_ line: String) -> String? {
        if line.hasPrefix("- ") || line.hasPrefix("* ") {
            return String(line.dropFirst(2))
        }
        return nil
    }

    private static func matchOrderedListItem(_ line: String) -> (Int, String)? {
        let chars = Array(line)
        var idx = 0
        while idx < chars.count, chars[idx].isASCII, chars[idx].isNumber {
            idx += 1
        }
        guard idx > 0, idx + 1 < chars.count, chars[idx] == ".", chars[idx + 1] == " " else {
            return nil
        }
        let digits = String(chars[0..<idx])
        guard let number = Int(digits) else { return nil }
        let content = String(chars[(idx + 2)..<chars.count])
        return (number, content)
    }

    // MARK: - Inline Scanner

    static func parseInlines(_ input: String) -> [MarkdownInline] {
        guard !input.isEmpty else { return [] }
        let chars = Array(input)
        let parsed = parseInlineSlice(chars, range: 0..<chars.count)
        return mergeAdjacentText(parsed)
    }

    private static func parseInlineSlice(_ chars: [Character], range: Range<Int>) -> [MarkdownInline] {
        var result: [MarkdownInline] = []
        var i = range.lowerBound
        let end = range.upperBound

        while i < end {
            let ch = chars[i]

            // 1. Protect non-whitelisted inline code `` `...` `` verbatim (including backticks)
            if ch == "`" {
                let tickLen = runLength(of: "`", in: chars, from: i, limit: end)
                if let closeIdx = findExactRun(of: "`", length: tickLen, in: chars, from: i + tickLen, limit: end) {
                    let literal = String(chars[i..<(closeIdx + tickLen)])
                    result.append(.text(literal))
                    i = closeIdx + tickLen
                } else {
                    let literal = String(chars[i..<(i + tickLen)])
                    result.append(.text(literal))
                    i += tickLen
                }
                continue
            }

            // 2. Protect non-whitelisted inline formulas `$$...$$` and `$...$` verbatim
            if ch == "$" {
                if let mathEnd = matchInlineMathSpan(in: chars, at: i, limit: end) {
                    result.append(.text(String(chars[i..<mathEnd])))
                    i = mathEnd
                    continue
                }
            }

            // 3. Protect non-whitelisted image syntax `![alt](url)` so it is NEVER misparsed as a link
            if ch == "!", i + 1 < end, chars[i + 1] == "[" {
                if let (_, _, afterImage) = matchBracketParenLink(in: chars, at: i + 1, limit: end) {
                    result.append(.text(String(chars[i..<afterImage])))
                    i = afterImage
                } else {
                    result.append(.text("!["))
                    i += 2
                }
                continue
            }

            // 4. Whitelisted Link: `[label](url)`
            if ch == "[" {
                if let (labelRange, urlString, afterLink) = matchBracketParenLink(in: chars, at: i, limit: end) {
                    let labelNodes = mergeAdjacentText(parseInlineSlice(chars, range: labelRange))
                    result.append(.link(label: labelNodes, url: urlString))
                    i = afterLink
                    continue
                }
            }

            // 5a. Whitelisted Underline: `++text++`
            if ch == "+", i + 1 < end, chars[i + 1] == "+" {
                let plusLen = runLength(of: "+", in: chars, from: i, limit: end)
                if plusLen == 2,
                   i + 2 < end,
                   !chars[i + 2].isWhitespace,
                   let closeIdx = findClosingDoublePlus(in: chars, from: i + 2, limit: end) {
                    let inner = mergeAdjacentText(parseInlineSlice(chars, range: (i + 2)..<closeIdx))
                    result.append(.underline(inner))
                    i = closeIdx + 2
                    continue
                }
            }

            // 5b. Whitelisted HTML Underline: `<u>text</u>` (all other HTML tags remain plain text)
            if ch == "<", matchesTag("<u>", in: chars, at: i, limit: end) {
                if let closeIdx = findClosingUTag(in: chars, from: i + 3, limit: end), closeIdx > i + 3 {
                    let inner = mergeAdjacentText(parseInlineSlice(chars, range: (i + 3)..<closeIdx))
                    result.append(.underline(inner))
                    i = closeIdx + 4
                    continue
                }
            }

            // 6. Whitelisted Bold & Italic: `**`, `*`, `__`, `_`
            if ch == "*" || ch == "_" {
                if let (node, nextIndex) = matchEmphasis(delimiter: ch, in: chars, at: i, limit: end) {
                    result.append(node)
                    i = nextIndex
                    continue
                }
            }

            // Fallback: emit single literal character
            result.append(.text(String(ch)))
            i += 1
        }

        return result
    }

    // MARK: - Inline Matchers

    private static func runLength(of target: Character, in chars: [Character], from start: Int, limit: Int) -> Int {
        var idx = start
        while idx < limit, chars[idx] == target {
            idx += 1
        }
        return idx - start
    }

    private static func findExactRun(
        of target: Character,
        length: Int,
        in chars: [Character],
        from start: Int,
        limit: Int
    ) -> Int? {
        var idx = start
        while idx < limit {
            if chars[idx] == target {
                let len = runLength(of: target, in: chars, from: idx, limit: limit)
                if len == length {
                    return idx
                }
                idx += len
            } else {
                idx += 1
            }
        }
        return nil
    }

    private static func matchInlineMathSpan(in chars: [Character], at start: Int, limit: Int) -> Int? {
        // `$$...$$`
        if start + 1 < limit, chars[start + 1] == "$" {
            let contentStart = start + 2
            guard contentStart < limit, chars[contentStart] != "$" else { return nil }
            var idx = contentStart
            while idx + 1 < limit {
                if chars[idx] == "$", chars[idx + 1] == "$" {
                    if idx > contentStart {
                        return idx + 2
                    }
                    return nil
                }
                idx += 1
            }
            return nil
        }

        // `$...$` (opening `$` not followed by space/digit-space ambiguity; closing `$` not preceded by space)
        let contentStart = start + 1
        guard contentStart < limit,
              !chars[contentStart].isWhitespace,
              chars[contentStart] != "$" else {
            return nil
        }
        var idx = contentStart + 1
        while idx < limit {
            if chars[idx] == "$" {
                if !chars[idx - 1].isWhitespace {
                    return idx + 1
                }
                return nil
            }
            idx += 1
        }
        return nil
    }

    private static func matchBracketParenLink(
        in chars: [Character],
        at start: Int,
        limit: Int
    ) -> (labelRange: Range<Int>, url: String, nextIndex: Int)? {
        guard start < limit, chars[start] == "[" else { return nil }

        // Find matching `]` (ignoring brackets inside inline backticks)
        var bracketDepth = 0
        var idx = start
        var closeBracket: Int?

        while idx < limit {
            let c = chars[idx]
            if c == "`" {
                let tickLen = runLength(of: "`", in: chars, from: idx, limit: limit)
                if let endTick = findExactRun(of: "`", length: tickLen, in: chars, from: idx + tickLen, limit: limit) {
                    idx = endTick + tickLen
                    continue
                }
            }
            if c == "[" {
                bracketDepth += 1
            } else if c == "]" {
                bracketDepth -= 1
                if bracketDepth == 0 {
                    closeBracket = idx
                    break
                }
            }
            idx += 1
        }

        guard let bracketEnd = closeBracket,
              bracketEnd > start + 1,
              bracketEnd + 1 < limit,
              chars[bracketEnd + 1] == "(" else {
            return nil
        }

        // Parse `(url)` supporting balanced parentheses inside URLs (e.g., Wikipedia links)
        let urlStart = bracketEnd + 2
        var parenDepth = 1
        var pIdx = urlStart
        var closeParen: Int?

        while pIdx < limit {
            let c = chars[pIdx]
            if c.isWhitespace {
                return nil
            }
            if c == "(" {
                parenDepth += 1
            } else if c == ")" {
                parenDepth -= 1
                if parenDepth == 0 {
                    closeParen = pIdx
                    break
                }
            }
            pIdx += 1
        }

        guard let parenEnd = closeParen, parenEnd > urlStart else {
            return nil
        }

        let urlString = String(chars[urlStart..<parenEnd])
        return ((start + 1)..<bracketEnd, urlString, parenEnd + 1)
    }

    private static func findClosingDoublePlus(in chars: [Character], from start: Int, limit: Int) -> Int? {
        var idx = start
        while idx + 1 < limit {
            if let skipped = skipProtectedSpan(in: chars, at: idx, limit: limit) {
                idx = skipped
                continue
            }
            if chars[idx] == "+" {
                let len = runLength(of: "+", in: chars, from: idx, limit: limit)
                if len == 2, idx > start, !chars[idx - 1].isWhitespace {
                    return idx
                }
                idx += len
                continue
            }
            idx += 1
        }
        return nil
    }

    private static func matchesTag(_ tag: String, in chars: [Character], at start: Int, limit: Int) -> Bool {
        let tagChars = Array(tag)
        guard start + tagChars.count <= limit else { return false }
        for offset in 0..<tagChars.count {
            if chars[start + offset].lowercased() != tagChars[offset].lowercased() {
                return false
            }
        }
        return true
    }

    private static func findClosingUTag(in chars: [Character], from start: Int, limit: Int) -> Int? {
        var depth = 1
        var idx = start
        while idx < limit {
            if let skipped = skipProtectedSpan(in: chars, at: idx, limit: limit) {
                idx = skipped
                continue
            }
            if chars[idx] == "<" {
                if matchesTag("<u>", in: chars, at: idx, limit: limit) {
                    depth += 1
                    idx += 3
                    continue
                }
                if matchesTag("</u>", in: chars, at: idx, limit: limit) {
                    depth -= 1
                    if depth == 0 {
                        return idx
                    }
                    idx += 4
                    continue
                }
            }
            idx += 1
        }
        return nil
    }

    private static func skipProtectedSpan(in chars: [Character], at idx: Int, limit: Int) -> Int? {
        let c = chars[idx]
        if c == "`" {
            let tickLen = runLength(of: "`", in: chars, from: idx, limit: limit)
            if let closeTick = findExactRun(of: "`", length: tickLen, in: chars, from: idx + tickLen, limit: limit) {
                return closeTick + tickLen
            }
            return idx + tickLen
        }
        if c == "!", idx + 1 < limit, chars[idx + 1] == "[" {
            if let (_, _, afterImg) = matchBracketParenLink(in: chars, at: idx + 1, limit: limit) {
                return afterImg
            }
        }
        if c == "[" {
            if let (_, _, afterLink) = matchBracketParenLink(in: chars, at: idx, limit: limit) {
                return afterLink
            }
        }
        return nil
    }

    private static func isWordChar(_ ch: Character) -> Bool {
        ch.isLetter || ch.isNumber
    }

    private static func matchEmphasis(
        delimiter: Character,
        in chars: [Character],
        at start: Int,
        limit: Int
    ) -> (MarkdownInline, Int)? {
        let openRun = runLength(of: delimiter, in: chars, from: start, limit: limit)

        // Intraword underscore check (`foo_bar_baz` must remain literal)
        if delimiter == "_", start > 0, isWordChar(chars[start - 1]) {
            return nil
        }

        // Case 1: 3+ delimiters (e.g. `***bold italic***`) -> peel outer single italic around inner bold
        if openRun >= 3 {
            let innerStart = start + 1
            guard innerStart < limit, !chars[innerStart].isWhitespace else { return nil }
            if let closeIdx = findClosingSingleEmphasis(delimiter: delimiter, in: chars, from: innerStart, limit: limit) {
                let inner = mergeAdjacentText(parseInlineSlice(chars, range: innerStart..<closeIdx))
                return (.italic(inner), closeIdx + 1)
            }
        }

        // Case 2: Double delimiter (`**bold**` or `__bold__`)
        if openRun == 2 {
            let innerStart = start + 2
            guard innerStart < limit, !chars[innerStart].isWhitespace else { return nil }
            if let closeIdx = findClosingDoubleEmphasis(delimiter: delimiter, in: chars, from: innerStart, limit: limit) {
                let inner = mergeAdjacentText(parseInlineSlice(chars, range: innerStart..<closeIdx))
                return (.bold(inner), closeIdx + 2)
            }
        }

        // Case 3: Single delimiter (`*italic*` or `_italic_`)
        if openRun == 1 {
            let innerStart = start + 1
            guard innerStart < limit, !chars[innerStart].isWhitespace else { return nil }
            if let closeIdx = findClosingSingleEmphasis(delimiter: delimiter, in: chars, from: innerStart, limit: limit) {
                let inner = mergeAdjacentText(parseInlineSlice(chars, range: innerStart..<closeIdx))
                return (.italic(inner), closeIdx + 1)
            }
        }

        return nil
    }

    private static func canCloseEmphasis(
        delimiter: Character,
        in chars: [Character],
        runStart: Int,
        runEnd: Int,
        limit: Int
    ) -> Bool {
        guard runStart > 0, !chars[runStart - 1].isWhitespace else { return false }
        if delimiter == "_", runEnd < limit, isWordChar(chars[runEnd]) {
            return false
        }
        return true
    }

    private static func findClosingDoubleEmphasis(
        delimiter: Character,
        in chars: [Character],
        from start: Int,
        limit: Int
    ) -> Int? {
        var idx = start
        var hasOpenSingle = false

        while idx < limit {
            if let skipped = skipProtectedSpan(in: chars, at: idx, limit: limit) {
                idx = skipped
                continue
            }
            if chars[idx] == delimiter {
                let len = runLength(of: delimiter, in: chars, from: idx, limit: limit)
                let runEnd = idx + len

                if len == 1 {
                    if !hasOpenSingle {
                        if runEnd < limit, !chars[runEnd].isWhitespace {
                            hasOpenSingle = true
                        }
                    } else if canCloseEmphasis(delimiter: delimiter, in: chars, runStart: idx, runEnd: runEnd, limit: limit) {
                        hasOpenSingle = false
                    }
                    idx = runEnd
                    continue
                }

                if len == 2, idx > start,
                   canCloseEmphasis(delimiter: delimiter, in: chars, runStart: idx, runEnd: runEnd, limit: limit) {
                    return idx
                }

                if len >= 3, idx > start,
                   canCloseEmphasis(delimiter: delimiter, in: chars, runStart: idx, runEnd: runEnd, limit: limit) {
                    // If an inner single `*` is still open (e.g., `**bold *and italic***`),
                    // leave the first `*` to close the inner italic and consume the next two `**`.
                    return hasOpenSingle ? (idx + 1) : idx
                }

                idx = runEnd
                continue
            }
            idx += 1
        }
        return nil
    }

    private static func findClosingSingleEmphasis(
        delimiter: Character,
        in chars: [Character],
        from start: Int,
        limit: Int
    ) -> Int? {
        var idx = start
        var inDouble = false

        while idx < limit {
            if let skipped = skipProtectedSpan(in: chars, at: idx, limit: limit) {
                idx = skipped
                continue
            }
            if chars[idx] == delimiter {
                let len = runLength(of: delimiter, in: chars, from: idx, limit: limit)
                let runEnd = idx + len

                if len == 2 {
                    if !inDouble {
                        if runEnd < limit, !chars[runEnd].isWhitespace {
                            inDouble = true
                        }
                    } else if canCloseEmphasis(delimiter: delimiter, in: chars, runStart: idx, runEnd: runEnd, limit: limit) {
                        inDouble = false
                    }
                    idx = runEnd
                    continue
                }

                if len == 1, !inDouble, idx > start,
                   canCloseEmphasis(delimiter: delimiter, in: chars, runStart: idx, runEnd: runEnd, limit: limit) {
                    return idx
                }

                if len >= 3, idx > start,
                   canCloseEmphasis(delimiter: delimiter, in: chars, runStart: idx, runEnd: runEnd, limit: limit) {
                    if inDouble {
                        // First two delimiters close inner `**`, third delimiter closes outer `*`
                        return idx + 2
                    } else {
                        return idx
                    }
                }

                idx = runEnd
                continue
            }
            idx += 1
        }
        return nil
    }

    // MARK: - AST Cleanup

    private static func mergeAdjacentText(_ nodes: [MarkdownInline]) -> [MarkdownInline] {
        var merged: [MarkdownInline] = []
        merged.reserveCapacity(nodes.count)

        for node in nodes {
            if case .text(let nextStr) = node {
                if nextStr.isEmpty { continue }
                if case .text(let prevStr) = merged.last {
                    merged[merged.count - 1] = .text(prevStr + nextStr)
                } else {
                    merged.append(.text(nextStr))
                }
            } else {
                merged.append(node)
            }
        }
        return merged
    }
}
