import AppKit
import Foundation
import SwiftUI

/// Applies live, strictly monochrome Markdown rendering directly onto an `NSTextStorage`
/// while preserving every Markdown syntax marker (`# `, `## `, `**`, `*`, `++`, `<u>`, `- `, `1. `, `[label](url)`)
/// in place and matching `RestrictedMarkdownView` (Reading Mode) line heights, line spacing,
/// inter-block spacing, baselines, and list indentation pixel-for-pixel.
enum LiveMarkdownStyler {

    enum SyntaxRole: String {
        case content
        case marker
        case linkURL
    }

    static let syntaxRoleKey = NSAttributedString.Key("com.chordrain.Lexis.syntaxRole")
    static let lineHeightKey = NSAttributedString.Key("com.chordrain.Lexis.exactLineHeight")
    static let wrappedLineSpacingKey = NSAttributedString.Key("com.chordrain.Lexis.wrappedLineSpacing")
    static let afterHardLineSpacingKey = NSAttributedString.Key("com.chordrain.Lexis.afterHardLineSpacing")
    static let baselineOffsetKey = NSAttributedString.Key("com.chordrain.Lexis.baselineOffset")
    static let italicLineHeightKey = NSAttributedString.Key("com.chordrain.Lexis.italicLineHeight")
    static let italicBaselineOffsetKey = NSAttributedString.Key("com.chordrain.Lexis.italicBaselineOffset")

    // MARK: - Cached Reading-Mode Font Line Metrics

    struct ReadingFontMetrics: Sendable {
        let lineHeight: CGFloat
        let baselineOffset: CGFloat
    }

    private struct FontMetricCacheKey: Hashable {
        let tenthPointSize: Int
        let weightBucket: Int
        let isItalic: Bool
    }

    nonisolated(unsafe) private static var metricsCache: [FontMetricCacheKey: ReadingFontMetrics] = [:]
    private static let cacheLock = NSLock()

    static func readingFontMetrics(
        size: CGFloat,
        weight: NSFont.Weight,
        isItalic: Bool = false
    ) -> ReadingFontMetrics {
        let weightBucket: Int = {
            if weight == .bold { return 3 }
            if weight == .semibold { return 2 }
            if weight == .medium { return 1 }
            return 0
        }()
        let key = FontMetricCacheKey(
            tenthPointSize: Int(round(size * 10)),
            weightBucket: weightBucket,
            isItalic: isItalic
        )

        cacheLock.lock()
        if let cached = metricsCache[key] {
            cacheLock.unlock()
            return cached
        }
        cacheLock.unlock()

        let nsFont = MonochromeTheme.markdownNSFont(size: size, weight: weight, isItalic: isItalic)
        let layoutManager = NSLayoutManager()
        let baseline = layoutManager.defaultBaselineOffset(for: nsFont)

        let measuredHeight: CGFloat
        if Thread.isMainThread {
            let swWeight: Font.Weight = {
                switch weightBucket {
                case 3: return .bold
                case 2: return .semibold
                case 1: return .medium
                default: return .regular
                }
            }()
            measuredHeight = MainActor.assumeIsolated {
                var attr = AttributedString("Ag")
                var swFont = Font.system(
                    size: size,
                    weight: swWeight,
                    design: isItalic ? .serif : .default
                )
                if isItalic {
                    swFont = swFont.italic()
                }
                attr.font = swFont
                return NSHostingView(rootView: Text(attr)).fittingSize.height
            }
        } else {
            measuredHeight = ceil(nsFont.ascender - nsFont.descender + max(0, nsFont.leading))
        }

        let metrics = ReadingFontMetrics(lineHeight: measuredHeight, baselineOffset: baseline)
        cacheLock.lock()
        metricsCache[key] = metrics
        cacheLock.unlock()
        return metrics
    }

    // MARK: - Block & Inline Style Models

    private struct LineSlice {
        /// Character indices of the line excluding any trailing line-break character.
        let contentRange: Range<Int>
        /// Character indices of the line including its trailing line-break character (if present).
        let fullRange: Range<Int>
    }

    private enum LineKind: Equatable {
        case blank
        case fencedCode(groupID: Int)
        case heading1(markerRange: Range<Int>, contentRange: Range<Int>)
        case heading2(markerRange: Range<Int>, contentRange: Range<Int>)
        case unorderedListItem(markerRange: Range<Int>, contentRange: Range<Int>)
        case orderedListItem(markerRange: Range<Int>, contentRange: Range<Int>)
        case paragraph

        var isBlank: Bool {
            if case .blank = self { return true }
            return false
        }
    }

    private struct LineVerticalMetrics {
        let lineHeight: CGFloat
        let baselineOffset: CGFloat
        let wrappedLineSpacing: CGFloat
        let afterHardLineSpacing: CGFloat
        let pureItalicLineHeight: CGFloat?
        let pureItalicBaselineOffset: CGFloat?
    }

    private struct BlockBaseStyle {
        let fontSize: CGFloat
        let baseWeight: NSFont.Weight
        let baseColor: NSColor
        let paragraphStyle: NSParagraphStyle
        let verticalMetrics: LineVerticalMetrics
    }

    private struct InlineStyleState {
        var fontSize: CGFloat
        var baseWeight: NSFont.Weight
        var isBold: Bool
        var isItalic: Bool
        var isUnderlined: Bool
        var isLink: Bool
        var textColor: NSColor
        var paragraphStyle: NSParagraphStyle
        var verticalMetrics: LineVerticalMetrics
    }

    // MARK: - Public Styling Entry Point

    static func apply(to textStorage: NSTextStorage, baseFontSize: CGFloat) {
        let source = textStorage.string
        guard !source.isEmpty else { return }

        let chars = Array(source)
        let utf16Offsets = buildUTF16OffsetTable(for: chars)
        let lines = splitLines(in: chars)
        let kinds = classifyLines(chars: chars, lines: lines)
        let verticalMetricsList = computeVerticalMetrics(lines: lines, kinds: kinds, baseFontSize: baseFontSize)

        let h1FontSize = MonochromeTheme.heading1FontSize(for: baseFontSize)
        let h2FontSize = MonochromeTheme.heading2FontSize(for: baseFontSize)

        func nsRange(_ charRange: Range<Int>) -> NSRange {
            let start = utf16Offsets[charRange.lowerBound]
            let end = utf16Offsets[charRange.upperBound]
            return NSRange(location: start, length: end - start)
        }

        textStorage.beginEditing()
        defer { textStorage.endEditing() }

        for index in 0..<lines.count {
            let line = lines[index]
            let kind = kinds[index]
            let vMetrics = verticalMetricsList[index]

            switch kind {
            case .blank, .fencedCode:
                let paraStyle = makeParagraphStyle(vMetrics: vMetrics)
                let blockStyle = BlockBaseStyle(
                    fontSize: baseFontSize,
                    baseWeight: .regular,
                    baseColor: MonochromeTheme.nsBodyText,
                    paragraphStyle: paraStyle,
                    verticalMetrics: vMetrics
                )
                let range = nsRange(line.fullRange)
                if range.length > 0 {
                    textStorage.setAttributes(makeBlockBaseAttributes(for: blockStyle), range: range)
                }

            case .heading1(let markerRange, let headingContentRange):
                let paraStyle = makeParagraphStyle(vMetrics: vMetrics)
                let h1BlockStyle = BlockBaseStyle(
                    fontSize: h1FontSize,
                    baseWeight: .semibold,
                    baseColor: MonochromeTheme.nsPrimaryText,
                    paragraphStyle: paraStyle,
                    verticalMetrics: vMetrics
                )
                let h1MarkerAttrs = makeMarkerAttributes(for: h1BlockStyle, weight: .semibold)
                applyBlockAndInlines(
                    to: textStorage,
                    chars: chars,
                    line: line,
                    prefixMarkerRange: markerRange,
                    prefixMarkerAttributes: h1MarkerAttrs,
                    inlineContentRange: headingContentRange,
                    blockStyle: h1BlockStyle,
                    nsRange: nsRange
                )

            case .heading2(let markerRange, let headingContentRange):
                let paraStyle = makeParagraphStyle(vMetrics: vMetrics)
                let h2BlockStyle = BlockBaseStyle(
                    fontSize: h2FontSize,
                    baseWeight: .medium,
                    baseColor: MonochromeTheme.nsHeading2Text,
                    paragraphStyle: paraStyle,
                    verticalMetrics: vMetrics
                )
                let h2MarkerAttrs = makeMarkerAttributes(for: h2BlockStyle, weight: .medium)
                applyBlockAndInlines(
                    to: textStorage,
                    chars: chars,
                    line: line,
                    prefixMarkerRange: markerRange,
                    prefixMarkerAttributes: h2MarkerAttrs,
                    inlineContentRange: headingContentRange,
                    blockStyle: h2BlockStyle,
                    nsRange: nsRange
                )

            case .unorderedListItem(let markerRange, let itemContentRange):
                // Reading Mode unordered list geometry:
                // `.padding(.leading, 4)` + `12pt` centered bullet (`center = 10pt`) + `10pt` gap -> text starts & wraps at `x = 26pt`.
                let bulletChar = String(chars[markerRange.lowerBound])
                let markerFont = NSFont.systemFont(ofSize: baseFontSize, weight: .semibold)
                let glyphW = (bulletChar as NSString).size(withAttributes: [.font: markerFont]).width
                let spaceW = (" " as NSString).size(withAttributes: [.font: markerFont]).width
                let firstLineIndent = max(0, round((20.0 - glyphW) * 2.0) / 2.0)
                let targetTextX: CGFloat = 26.0
                let spaceKern = max(0, targetTextX - (firstLineIndent + glyphW + spaceW))

                let listParaStyle = makeParagraphStyle(
                    vMetrics: vMetrics,
                    firstLineHeadIndent: firstLineIndent,
                    headIndent: targetTextX
                )
                let listBlockStyle = BlockBaseStyle(
                    fontSize: baseFontSize,
                    baseWeight: .regular,
                    baseColor: MonochromeTheme.nsBodyText,
                    paragraphStyle: listParaStyle,
                    verticalMetrics: vMetrics
                )
                var listMarkerAttrs = makeMarkerAttributes(for: listBlockStyle, weight: .semibold)
                listMarkerAttrs[.foregroundColor] = MonochromeTheme.nsListMarker

                applyBlockAndInlines(
                    to: textStorage,
                    chars: chars,
                    line: line,
                    prefixMarkerRange: markerRange,
                    prefixMarkerAttributes: listMarkerAttrs,
                    inlineContentRange: itemContentRange,
                    blockStyle: listBlockStyle,
                    nsRange: nsRange
                )
                let spaceCharIdx = markerRange.lowerBound + 1
                let spaceNSRange = nsRange(spaceCharIdx..<(spaceCharIdx + 1))
                if spaceNSRange.length > 0 && spaceKern > 0 {
                    textStorage.addAttribute(.kern, value: spaceKern, range: spaceNSRange)
                }

            case .orderedListItem(let markerRange, let itemContentRange):
                // Reading Mode ordered list geometry:
                // `.padding(.leading, 2)` + `minWidth: 18` trailing-aligned `"1."` (`right = 20pt`) + `8pt` gap -> text starts & wraps at `x = 28pt`.
                let numDotChars = markerRange.lowerBound..<(markerRange.upperBound - 1)
                let numDotString = String(chars[numDotChars])
                let markerFont = NSFont.systemFont(ofSize: baseFontSize, weight: .regular)
                let numDotW = (numDotString as NSString).size(withAttributes: [.font: markerFont]).width
                let spaceW = (" " as NSString).size(withAttributes: [.font: markerFont]).width
                let numberColumnWidth = max(18.0, ceil(numDotW))
                let firstLineIndent = 2.0 + max(0, numberColumnWidth - numDotW)
                let targetTextX = 2.0 + numberColumnWidth + 8.0
                let spaceKern = max(0, targetTextX - (firstLineIndent + numDotW + spaceW))

                let listParaStyle = makeParagraphStyle(
                    vMetrics: vMetrics,
                    firstLineHeadIndent: firstLineIndent,
                    headIndent: targetTextX
                )
                let listBlockStyle = BlockBaseStyle(
                    fontSize: baseFontSize,
                    baseWeight: .regular,
                    baseColor: MonochromeTheme.nsBodyText,
                    paragraphStyle: listParaStyle,
                    verticalMetrics: vMetrics
                )
                var listMarkerAttrs = makeMarkerAttributes(for: listBlockStyle, weight: .regular)
                // Reading Mode renders `"1."` in `MonochromeTheme.primaryText`
                listMarkerAttrs[.foregroundColor] = MonochromeTheme.nsPrimaryText

                applyBlockAndInlines(
                    to: textStorage,
                    chars: chars,
                    line: line,
                    prefixMarkerRange: markerRange,
                    prefixMarkerAttributes: listMarkerAttrs,
                    inlineContentRange: itemContentRange,
                    blockStyle: listBlockStyle,
                    nsRange: nsRange
                )
                let spaceCharIdx = markerRange.upperBound - 1
                let spaceNSRange = nsRange(spaceCharIdx..<(spaceCharIdx + 1))
                if spaceNSRange.length > 0 && spaceKern > 0 {
                    textStorage.addAttribute(.kern, value: spaceKern, range: spaceNSRange)
                }

            case .paragraph:
                let paraStyle = makeParagraphStyle(vMetrics: vMetrics)
                let bodyBlockStyle = BlockBaseStyle(
                    fontSize: baseFontSize,
                    baseWeight: .regular,
                    baseColor: MonochromeTheme.nsBodyText,
                    paragraphStyle: paraStyle,
                    verticalMetrics: vMetrics
                )
                if isThematicBreakLine(chars, range: line.contentRange) {
                    let range = nsRange(line.fullRange)
                    if range.length > 0 {
                        textStorage.setAttributes(makeBlockBaseAttributes(for: bodyBlockStyle), range: range)
                    }
                } else {
                    applyBlockAndInlines(
                        to: textStorage,
                        chars: chars,
                        line: line,
                        prefixMarkerRange: nil,
                        prefixMarkerAttributes: nil,
                        inlineContentRange: line.contentRange,
                        blockStyle: bodyBlockStyle,
                        nsRange: nsRange
                    )
                }
            }
        }
    }

    // MARK: - Block Classification & Vertical Spacing Calculation

    private static func classifyLines(chars: [Character], lines: [LineSlice]) -> [LineKind] {
        var kinds = Array(repeating: LineKind.paragraph, count: lines.count)
        var fenceGroupID = 0
        var index = 0

        while index < lines.count {
            let contentRange = lines[index].contentRange

            if isWhitespaceOnly(chars, range: contentRange) {
                kinds[index] = .blank
                index += 1
                continue
            }

            if let fenceTicks = leadingBacktickFenceCount(in: chars, range: contentRange),
               let closingIndex = findClosingFence(in: chars, lines: lines, from: index + 1, minTicks: fenceTicks) {
                fenceGroupID += 1
                for fIdx in index...closingIndex {
                    kinds[fIdx] = .fencedCode(groupID: fenceGroupID)
                }
                index = closingIndex + 1
                continue
            }

            if isThematicBreakLine(chars, range: contentRange) {
                kinds[index] = .paragraph
                index += 1
                continue
            }

            if let (markerRange, headingContent) = matchHeading(chars, range: contentRange, level: 1) {
                kinds[index] = .heading1(markerRange: markerRange, contentRange: headingContent)
                index += 1
                continue
            }

            if let (markerRange, headingContent) = matchHeading(chars, range: contentRange, level: 2) {
                kinds[index] = .heading2(markerRange: markerRange, contentRange: headingContent)
                index += 1
                continue
            }

            if let (markerRange, itemContent) = matchUnorderedListItem(chars, range: contentRange) {
                kinds[index] = .unorderedListItem(markerRange: markerRange, contentRange: itemContent)
                index += 1
                continue
            }

            if let (markerRange, itemContent) = matchOrderedListItem(chars, range: contentRange) {
                kinds[index] = .orderedListItem(markerRange: markerRange, contentRange: itemContent)
                index += 1
                continue
            }

            kinds[index] = .paragraph
            index += 1
        }

        return kinds
    }

    private static func computeVerticalMetrics(
        lines: [LineSlice],
        kinds: [LineKind],
        baseFontSize: CGFloat
    ) -> [LineVerticalMetrics] {
        let bodyFontMetrics = readingFontMetrics(size: baseFontSize, weight: .regular)
        let bodyItalicFontMetrics = readingFontMetrics(size: baseFontSize, weight: .regular, isItalic: true)
        let h1FontMetrics = readingFontMetrics(
            size: MonochromeTheme.heading1FontSize(for: baseFontSize),
            weight: .semibold
        )
        let h2FontMetrics = readingFontMetrics(
            size: MonochromeTheme.heading2FontSize(for: baseFontSize),
            weight: .medium
        )

        let bodyLineSpacing = MonochromeTheme.bodyLineSpacing(for: baseFontSize)
        let headingLineSpacing = MonochromeTheme.headingLineSpacing(for: baseFontSize)
        let listItemSpacing = round(baseFontSize * 0.55)
        let blockVStackSpacing = round(baseFontSize * 0.95)
        let h1ExtraTopPadding = round(baseFontSize * 0.45)
        let h2ExtraTopPadding = round(baseFontSize * 0.30)

        func interBlockGap(before nextKind: LineKind) -> CGFloat {
            switch nextKind {
            case .heading1:
                return blockVStackSpacing + h1ExtraTopPadding
            case .heading2:
                return blockVStackSpacing + h2ExtraTopPadding
            default:
                return blockVStackSpacing
            }
        }

        func nextNonBlankKind(after idx: Int) -> LineKind? {
            guard idx + 1 < kinds.count else { return nil }
            for probe in (idx + 1)..<kinds.count {
                if !kinds[probe].isBlank {
                    return kinds[probe]
                }
            }
            return nil
        }

        func hasPrevNonBlank(before idx: Int) -> Bool {
            guard idx > 0 else { return false }
            for probe in stride(from: idx - 1, through: 0, by: -1) {
                if !kinds[probe].isBlank {
                    return true
                }
            }
            return false
        }

        var results: [LineVerticalMetrics] = []
        results.reserveCapacity(lines.count)

        for idx in 0..<lines.count {
            let kind = kinds[idx]

            if kind.isBlank {
                if hasPrevNonBlank(before: idx),
                   let upcomingKind = nextNonBlankKind(after: idx),
                   !kinds[idx - 1].isBlank {
                    // First blank separator line between two blocks takes the exact Reading Mode inter-block gap
                    results.append(
                        LineVerticalMetrics(
                            lineHeight: interBlockGap(before: upcomingKind),
                            baselineOffset: bodyFontMetrics.baselineOffset,
                            wrappedLineSpacing: 0,
                            afterHardLineSpacing: 0,
                            pureItalicLineHeight: nil,
                            pureItalicBaselineOffset: nil
                        )
                    )
                } else {
                    results.append(
                        LineVerticalMetrics(
                            lineHeight: bodyFontMetrics.lineHeight,
                            baselineOffset: bodyFontMetrics.baselineOffset,
                            wrappedLineSpacing: 0,
                            afterHardLineSpacing: 0,
                            pureItalicLineHeight: nil,
                            pureItalicBaselineOffset: nil
                        )
                    )
                }
                continue
            }

            let baseLineHeight: CGFloat
            let baseBaseline: CGFloat
            let wrappedSpacing: CGFloat

            switch kind {
            case .heading1:
                baseLineHeight = h1FontMetrics.lineHeight
                baseBaseline = h1FontMetrics.baselineOffset
                wrappedSpacing = headingLineSpacing
            case .heading2:
                baseLineHeight = h2FontMetrics.lineHeight
                baseBaseline = h2FontMetrics.baselineOffset
                wrappedSpacing = headingLineSpacing
            default:
                baseLineHeight = bodyFontMetrics.lineHeight
                baseBaseline = bodyFontMetrics.baselineOffset
                wrappedSpacing = bodyLineSpacing
            }

            let afterSpacing: CGFloat
            if idx == lines.count - 1 {
                afterSpacing = 0
            } else {
                let immediateNext = kinds[idx + 1]
                if immediateNext.isBlank {
                    if nextNonBlankKind(after: idx) != nil {
                        // The blank separator line immediately below carries the exact inter-block gap
                        afterSpacing = 0
                    } else if idx + 1 == lines.count - 1 && lines[idx + 1].fullRange.isEmpty {
                        // Single trailing newline at EOF (`...\n`): position cursor where the next line naturally sits
                        switch kind {
                        case .heading1, .heading2:
                            afterSpacing = blockVStackSpacing
                        case .unorderedListItem, .orderedListItem:
                            afterSpacing = listItemSpacing
                        default:
                            afterSpacing = bodyLineSpacing
                        }
                    } else {
                        afterSpacing = 0
                    }
                } else {
                    // 0 blank lines between `idx` and `idx + 1`
                    switch (kind, immediateNext) {
                    case (.paragraph, .paragraph):
                        afterSpacing = bodyLineSpacing
                    case (.fencedCode(let g1), .fencedCode(let g2)) where g1 == g2:
                        afterSpacing = bodyLineSpacing
                    case (.unorderedListItem, .unorderedListItem),
                         (.orderedListItem, .orderedListItem):
                        afterSpacing = listItemSpacing
                    default:
                        afterSpacing = interBlockGap(before: immediateNext)
                    }
                }
            }

            let allowPureItalicMetrics: Bool = {
                if case .paragraph = kind { return true }
                return false
            }()

            results.append(
                LineVerticalMetrics(
                    lineHeight: baseLineHeight,
                    baselineOffset: baseBaseline,
                    wrappedLineSpacing: wrappedSpacing,
                    afterHardLineSpacing: afterSpacing,
                    pureItalicLineHeight: allowPureItalicMetrics ? bodyItalicFontMetrics.lineHeight : nil,
                    pureItalicBaselineOffset: allowPureItalicMetrics ? bodyItalicFontMetrics.baselineOffset : nil
                )
            )
        }

        return results
    }

    // MARK: - Caret Typing Attributes & Cursor Height

    private static func naturalCursorHeight(for font: NSFont) -> CGFloat {
        ceil(font.ascender - font.descender + max(0, font.leading))
    }

    static func defaultTypingAttributes(baseFontSize: CGFloat) -> [NSAttributedString.Key: Any] {
        let font = MonochromeTheme.bodyNSFont(for: baseFontSize)
        let bodyMetrics = readingFontMetrics(size: baseFontSize, weight: .regular)
        let vMetrics = LineVerticalMetrics(
            lineHeight: bodyMetrics.lineHeight,
            baselineOffset: bodyMetrics.baselineOffset,
            wrappedLineSpacing: MonochromeTheme.bodyLineSpacing(for: baseFontSize),
            afterHardLineSpacing: 0,
            pureItalicLineHeight: nil,
            pureItalicBaselineOffset: nil
        )
        let paragraphStyle = makeParagraphStyle(vMetrics: vMetrics)
        return [
            .font: font,
            .foregroundColor: MonochromeTheme.nsBodyText,
            .paragraphStyle: paragraphStyle,
            lineHeightKey: vMetrics.lineHeight,
            wrappedLineSpacingKey: vMetrics.wrappedLineSpacing,
            afterHardLineSpacingKey: vMetrics.afterHardLineSpacing,
            baselineOffsetKey: vMetrics.baselineOffset
        ]
    }

    static func caretMetrics(
        in textStorage: NSTextStorage,
        selectedRange: NSRange,
        baseFontSize: CGFloat
    ) -> (typingAttributes: [NSAttributedString.Key: Any], cursorHeight: CGFloat) {
        let bodyFont = MonochromeTheme.bodyNSFont(for: baseFontSize)
        let bodyHeight = naturalCursorHeight(for: bodyFont)
        let defaults = defaultTypingAttributes(baseFontSize: baseFontSize)

        let totalLength = textStorage.length
        guard totalLength > 0 else {
            return (defaults, bodyHeight)
        }

        let nsString = textStorage.string as NSString
        let clampedLoc = min(max(0, selectedRange.location), totalLength)

        // If the caret sits on a brand-new trailing empty line after `\n` / `\r`, use clean body metrics.
        if clampedLoc == totalLength, clampedLoc > 0 {
            let prevUnit = nsString.character(at: clampedLoc - 1)
            if prevUnit == 0x0A || prevUnit == 0x0D {
                return (defaults, bodyHeight)
            }
        }

        let lineProbeLoc = min(clampedLoc, totalLength - 1)
        let lineRange = nsString.lineRange(for: NSRange(location: lineProbeLoc, length: 0))

        let sampleIndex: Int
        if clampedLoc > lineRange.location && clampedLoc <= NSMaxRange(lineRange) {
            let prevIdx = clampedLoc - 1
            let prevChar = nsString.character(at: prevIdx)
            if prevChar == 0x0A || prevChar == 0x0D {
                sampleIndex = min(clampedLoc, totalLength - 1)
            } else {
                sampleIndex = prevIdx
            }
        } else {
            sampleIndex = min(lineRange.location, totalLength - 1)
        }

        let sampledAttrs = textStorage.attributes(at: sampleIndex, effectiveRange: nil)
        let sampledFont = (sampledAttrs[.font] as? NSFont) ?? bodyFont
        let linePointSize = sampledFont.pointSize
        let referenceFont = NSFont.systemFont(ofSize: linePointSize, weight: .regular)
        let cursorHeight = naturalCursorHeight(for: referenceFont)

        var typing = defaults
        if let paragraphStyle = sampledAttrs[.paragraphStyle] as? NSParagraphStyle {
            typing[.paragraphStyle] = paragraphStyle
        }
        for key in [lineHeightKey, wrappedLineSpacingKey, afterHardLineSpacingKey, baselineOffsetKey] {
            if let val = sampledAttrs[key] {
                typing[key] = val
            }
        }

        let role = sampledAttrs[syntaxRoleKey] as? String
        if role == SyntaxRole.marker.rawValue || role == SyntaxRole.linkURL.rawValue {
            let h1Size = MonochromeTheme.heading1FontSize(for: baseFontSize)
            let h2Size = MonochromeTheme.heading2FontSize(for: baseFontSize)
            if abs(linePointSize - h1Size) < 0.1 {
                typing[.font] = NSFont.systemFont(ofSize: h1Size, weight: .semibold)
                typing[.foregroundColor] = MonochromeTheme.nsPrimaryText
            } else if abs(linePointSize - h2Size) < 0.1 {
                typing[.font] = NSFont.systemFont(ofSize: h2Size, weight: .medium)
                typing[.foregroundColor] = MonochromeTheme.nsHeading2Text
            } else {
                typing[.font] = bodyFont
                typing[.foregroundColor] = MonochromeTheme.nsBodyText
            }
        } else {
            typing[.font] = sampledFont
            typing[.foregroundColor] = (sampledAttrs[.foregroundColor] as? NSColor) ?? MonochromeTheme.nsBodyText
            if let underline = sampledAttrs[.underlineStyle] {
                typing[.underlineStyle] = underline
            }
            if let underlineColor = sampledAttrs[.underlineColor] {
                typing[.underlineColor] = underlineColor
            }
        }

        return (typing, cursorHeight)
    }

    // MARK: - Block & Inline Application Helpers

    private static func applyBlockAndInlines(
        to textStorage: NSTextStorage,
        chars: [Character],
        line: LineSlice,
        prefixMarkerRange: Range<Int>?,
        prefixMarkerAttributes: [NSAttributedString.Key: Any]?,
        inlineContentRange: Range<Int>,
        blockStyle: BlockBaseStyle,
        nsRange: (Range<Int>) -> NSRange
    ) {
        let fullNSRange = nsRange(line.fullRange)
        if fullNSRange.length > 0 {
            textStorage.setAttributes(makeBlockBaseAttributes(for: blockStyle), range: fullNSRange)
        }

        if let prefixMarkerRange,
           let prefixMarkerAttributes {
            let prefixNSRange = nsRange(prefixMarkerRange)
            if prefixNSRange.length > 0 {
                textStorage.setAttributes(prefixMarkerAttributes, range: prefixNSRange)
            }
        }

        guard !inlineContentRange.isEmpty else { return }

        let initialInlineState = InlineStyleState(
            fontSize: blockStyle.fontSize,
            baseWeight: blockStyle.baseWeight,
            isBold: false,
            isItalic: false,
            isUnderlined: false,
            isLink: false,
            textColor: blockStyle.baseColor,
            paragraphStyle: blockStyle.paragraphStyle,
            verticalMetrics: blockStyle.verticalMetrics
        )

        applyInlineStyles(
            to: textStorage,
            chars: chars,
            range: inlineContentRange,
            lineContentStart: inlineContentRange.lowerBound,
            blockStyle: blockStyle,
            state: initialInlineState,
            nsRange: nsRange
        )
    }

    private static func applyInlineStyles(
        to textStorage: NSTextStorage,
        chars: [Character],
        range: Range<Int>,
        lineContentStart: Int,
        blockStyle: BlockBaseStyle,
        state: InlineStyleState,
        nsRange: (Range<Int>) -> NSRange
    ) {
        var i = range.lowerBound
        let end = range.upperBound
        let markerAttrs = makeMarkerAttributes(for: blockStyle, weight: blockStyle.baseWeight)

        while i < end {
            let ch = chars[i]

            // 1. Protect non-whitelisted inline code `` `...` `` verbatim
            if ch == "`" {
                let tickLen = runLength(of: "`", in: chars, from: i, limit: end)
                if let closeIdx = findExactRun(of: "`", length: tickLen, in: chars, from: i + tickLen, limit: end) {
                    i = closeIdx + tickLen
                } else {
                    i += tickLen
                }
                continue
            }

            // 2. Protect non-whitelisted inline formulas `$$...$$` and `$...$` verbatim
            if ch == "$" {
                if let mathEnd = matchInlineMathSpan(in: chars, at: i, limit: end) {
                    i = mathEnd
                    continue
                }
            }

            // 3. Protect non-whitelisted image syntax `![alt](url)` verbatim
            if ch == "!", i + 1 < end, chars[i + 1] == "[" {
                if let (_, _, afterImage) = matchBracketParenLink(in: chars, at: i + 1, limit: end) {
                    i = afterImage
                } else {
                    i += 2
                }
                continue
            }

            // 4. Whitelisted Link: `[label](url)`
            if ch == "[" {
                if let (labelRange, afterLink) = matchBracketParenLinkRanges(in: chars, at: i, limit: end) {
                    let openBracket = nsRange(i..<(i + 1))
                    if openBracket.length > 0 {
                        textStorage.setAttributes(markerAttrs, range: openBracket)
                    }

                    var linkState = state
                    linkState.isUnderlined = true
                    linkState.isLink = true
                    linkState.textColor = MonochromeTheme.nsPrimaryText

                    let labelNSRange = nsRange(labelRange)
                    if labelNSRange.length > 0 {
                        textStorage.setAttributes(makeInlineContentAttributes(for: linkState), range: labelNSRange)
                        applyInlineStyles(
                            to: textStorage,
                            chars: chars,
                            range: labelRange,
                            lineContentStart: lineContentStart,
                            blockStyle: blockStyle,
                            state: linkState,
                            nsRange: nsRange
                        )
                    }

                    let midMarkerRange = labelRange.upperBound..<(labelRange.upperBound + 2)
                    let midNSRange = nsRange(midMarkerRange)
                    if midNSRange.length > 0 {
                        textStorage.setAttributes(markerAttrs, range: midNSRange)
                    }

                    let urlCharRange = (labelRange.upperBound + 2)..<(afterLink - 1)
                    let urlNSRange = nsRange(urlCharRange)
                    if urlNSRange.length > 0 {
                        textStorage.setAttributes(makeLinkURLAttributes(for: blockStyle), range: urlNSRange)
                    }

                    let closeParen = nsRange((afterLink - 1)..<afterLink)
                    if closeParen.length > 0 {
                        textStorage.setAttributes(markerAttrs, range: closeParen)
                    }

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
                    let openMarker = nsRange(i..<(i + 2))
                    if openMarker.length > 0 {
                        textStorage.setAttributes(markerAttrs, range: openMarker)
                    }

                    var nextState = state
                    nextState.isUnderlined = true
                    let innerRange = (i + 2)..<closeIdx
                    let innerNSRange = nsRange(innerRange)
                    if innerNSRange.length > 0 {
                        textStorage.setAttributes(makeInlineContentAttributes(for: nextState), range: innerNSRange)
                        applyInlineStyles(
                            to: textStorage,
                            chars: chars,
                            range: innerRange,
                            lineContentStart: lineContentStart,
                            blockStyle: blockStyle,
                            state: nextState,
                            nsRange: nsRange
                        )
                    }

                    let closeMarker = nsRange(closeIdx..<(closeIdx + 2))
                    if closeMarker.length > 0 {
                        textStorage.setAttributes(markerAttrs, range: closeMarker)
                    }

                    i = closeIdx + 2
                    continue
                }
            }

            // 5b. Whitelisted HTML Underline: `<u>text</u>`
            if ch == "<", matchesTag("<u>", in: chars, at: i, limit: end) {
                if let closeIdx = findClosingUTag(in: chars, from: i + 3, limit: end), closeIdx > i + 3 {
                    let openMarker = nsRange(i..<(i + 3))
                    if openMarker.length > 0 {
                        textStorage.setAttributes(markerAttrs, range: openMarker)
                    }

                    var nextState = state
                    nextState.isUnderlined = true
                    let innerRange = (i + 3)..<closeIdx
                    let innerNSRange = nsRange(innerRange)
                    if innerNSRange.length > 0 {
                        textStorage.setAttributes(makeInlineContentAttributes(for: nextState), range: innerNSRange)
                        applyInlineStyles(
                            to: textStorage,
                            chars: chars,
                            range: innerRange,
                            lineContentStart: lineContentStart,
                            blockStyle: blockStyle,
                            state: nextState,
                            nsRange: nsRange
                        )
                    }

                    let closeMarker = nsRange(closeIdx..<(closeIdx + 4))
                    if closeMarker.length > 0 {
                        textStorage.setAttributes(markerAttrs, range: closeMarker)
                    }

                    i = closeIdx + 4
                    continue
                }
            }

            // 6. Whitelisted Bold & Italic: `**`, `*`, `__`, `_`
            if ch == "*" || ch == "_" {
                if let emphasisMatch = matchEmphasis(
                    delimiter: ch,
                    in: chars,
                    at: i,
                    limit: end,
                    lineContentStart: lineContentStart
                ) {
                    let openMarker = nsRange(i..<(i + emphasisMatch.delimiterCount))
                    if openMarker.length > 0 {
                        textStorage.setAttributes(markerAttrs, range: openMarker)
                    }

                    var nextState = state
                    if emphasisMatch.isBold {
                        nextState.isBold = true
                        nextState.textColor = MonochromeTheme.nsPrimaryText
                    } else {
                        nextState.isItalic = true
                        if !nextState.isBold && !nextState.isLink {
                            nextState.textColor = MonochromeTheme.nsItalicText
                        }
                    }

                    let innerRange = (i + emphasisMatch.delimiterCount)..<emphasisMatch.closeIndex
                    let innerNSRange = nsRange(innerRange)
                    if innerNSRange.length > 0 {
                        textStorage.setAttributes(makeInlineContentAttributes(for: nextState), range: innerNSRange)
                        applyInlineStyles(
                            to: textStorage,
                            chars: chars,
                            range: innerRange,
                            lineContentStart: lineContentStart,
                            blockStyle: blockStyle,
                            state: nextState,
                            nsRange: nsRange
                        )
                    }

                    let closeEnd = emphasisMatch.closeIndex + emphasisMatch.delimiterCount
                    let closeMarker = nsRange(emphasisMatch.closeIndex..<closeEnd)
                    if closeMarker.length > 0 {
                        textStorage.setAttributes(markerAttrs, range: closeMarker)
                    }

                    i = closeEnd
                    continue
                }
            }

            i += 1
        }
    }

    // MARK: - Attribute Builders

    private static func makeParagraphStyle(
        vMetrics: LineVerticalMetrics,
        firstLineHeadIndent: CGFloat = 0,
        headIndent: CGFloat = 0
    ) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        let minLH = vMetrics.pureItalicLineHeight.map { min(vMetrics.lineHeight, $0) } ?? vMetrics.lineHeight
        style.minimumLineHeight = minLH
        style.maximumLineHeight = vMetrics.lineHeight
        style.lineSpacing = vMetrics.wrappedLineSpacing
        style.firstLineHeadIndent = firstLineHeadIndent
        style.headIndent = headIndent
        return style
    }

    private static func attachVerticalMetricAttributes(
        _ vMetrics: LineVerticalMetrics,
        to attrs: inout [NSAttributedString.Key: Any]
    ) {
        attrs[lineHeightKey] = vMetrics.lineHeight
        attrs[wrappedLineSpacingKey] = vMetrics.wrappedLineSpacing
        attrs[afterHardLineSpacingKey] = vMetrics.afterHardLineSpacing
        attrs[baselineOffsetKey] = vMetrics.baselineOffset
        if let italicLH = vMetrics.pureItalicLineHeight,
           let italicBase = vMetrics.pureItalicBaselineOffset {
            attrs[italicLineHeightKey] = italicLH
            attrs[italicBaselineOffsetKey] = italicBase
        }
    }

    private static func makeBlockBaseAttributes(for block: BlockBaseStyle) -> [NSAttributedString.Key: Any] {
        let font = MonochromeTheme.markdownNSFont(
            size: block.fontSize,
            weight: block.baseWeight,
            isItalic: false
        )
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: block.baseColor,
            .paragraphStyle: block.paragraphStyle,
            syntaxRoleKey: SyntaxRole.content.rawValue
        ]
        attachVerticalMetricAttributes(block.verticalMetrics, to: &attrs)
        return attrs
    }

    private static func makeMarkerAttributes(
        for block: BlockBaseStyle,
        weight: NSFont.Weight
    ) -> [NSAttributedString.Key: Any] {
        let font = NSFont.systemFont(ofSize: block.fontSize, weight: weight)
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: MonochromeTheme.nsSyntaxMarker,
            .paragraphStyle: block.paragraphStyle,
            syntaxRoleKey: SyntaxRole.marker.rawValue
        ]
        attachVerticalMetricAttributes(block.verticalMetrics, to: &attrs)
        return attrs
    }

    private static func makeLinkURLAttributes(for block: BlockBaseStyle) -> [NSAttributedString.Key: Any] {
        let font = NSFont.systemFont(ofSize: block.fontSize, weight: .regular)
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: MonochromeTheme.nsLinkURL,
            .paragraphStyle: block.paragraphStyle,
            syntaxRoleKey: SyntaxRole.linkURL.rawValue
        ]
        attachVerticalMetricAttributes(block.verticalMetrics, to: &attrs)
        return attrs
    }

    private static func makeInlineContentAttributes(for state: InlineStyleState) -> [NSAttributedString.Key: Any] {
        let weight: NSFont.Weight = state.isBold ? .bold : state.baseWeight
        let font = MonochromeTheme.markdownNSFont(
            size: state.fontSize,
            weight: weight,
            isItalic: state.isItalic
        )

        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: state.textColor,
            .paragraphStyle: state.paragraphStyle,
            syntaxRoleKey: SyntaxRole.content.rawValue
        ]
        attachVerticalMetricAttributes(state.verticalMetrics, to: &attrs)

        if state.isUnderlined {
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
            attrs[.underlineColor] = state.isLink ? MonochromeTheme.nsLinkUnderline : state.textColor
        }

        return attrs
    }

    // MARK: - Line & Offset Table Helpers

    private static func buildUTF16OffsetTable(for chars: [Character]) -> [Int] {
        var offsets: [Int] = []
        offsets.reserveCapacity(chars.count + 1)
        var cursor = 0
        for ch in chars {
            offsets.append(cursor)
            cursor += ch.utf16.count
        }
        offsets.append(cursor)
        return offsets
    }

    private static func splitLines(in chars: [Character]) -> [LineSlice] {
        var lines: [LineSlice] = []
        var lineStart = 0
        var idx = 0
        while idx < chars.count {
            let ch = chars[idx]
            if ch == "\n" || ch == "\r" || ch == "\r\n" {
                lines.append(LineSlice(contentRange: lineStart..<idx, fullRange: lineStart..<(idx + 1)))
                idx += 1
                lineStart = idx
            } else {
                idx += 1
            }
        }
        if lineStart <= chars.count {
            lines.append(LineSlice(contentRange: lineStart..<chars.count, fullRange: lineStart..<chars.count))
        }
        return lines
    }

    private static func isWhitespaceOnly(_ chars: [Character], range: Range<Int>) -> Bool {
        for idx in range {
            if !chars[idx].isWhitespace {
                return false
            }
        }
        return true
    }

    // MARK: - Block Matchers (1-to-1 with RestrictedMarkdownParser)

    private static func leadingBacktickFenceCount(in chars: [Character], range: Range<Int>) -> Int? {
        guard range.count >= 3 else { return nil }
        var count = 0
        for idx in range {
            if chars[idx] == "`" {
                count += 1
            } else {
                break
            }
        }
        return count >= 3 ? count : nil
    }

    private static func findClosingFence(
        in chars: [Character],
        lines: [LineSlice],
        from startIndex: Int,
        minTicks: Int
    ) -> Int? {
        guard startIndex < lines.count else { return nil }
        for lineIdx in startIndex..<lines.count {
            let range = lines[lineIdx].contentRange
            var ticks = 0
            for idx in range {
                let ch = chars[idx]
                if ch == "`" {
                    ticks += 1
                } else if ch.isWhitespace {
                    break
                } else {
                    ticks = 0
                    break
                }
            }
            if ticks >= minTicks {
                let remainderStart = range.lowerBound + ticks
                var allWhitespace = true
                for rIdx in remainderStart..<range.upperBound {
                    if !chars[rIdx].isWhitespace {
                        allWhitespace = false
                        break
                    }
                }
                if allWhitespace {
                    return lineIdx
                }
            }
        }
        return nil
    }

    private static func isThematicBreakLine(_ chars: [Character], range: Range<Int>) -> Bool {
        var firstNonSpace: Character?
        var nonSpaceCount = 0
        for idx in range {
            let ch = chars[idx]
            if ch.isWhitespace { continue }
            if let first = firstNonSpace {
                if ch != first { return false }
            } else {
                guard ch == "-" || ch == "*" || ch == "_" else { return false }
                firstNonSpace = ch
            }
            nonSpaceCount += 1
        }
        return nonSpaceCount >= 3
    }

    private static func matchHeading(
        _ chars: [Character],
        range: Range<Int>,
        level: Int
    ) -> (markerRange: Range<Int>, contentRange: Range<Int>)? {
        guard range.count > level + 1 else { return nil }
        let start = range.lowerBound
        for offset in 0..<level {
            if chars[start + offset] != "#" {
                return nil
            }
        }
        guard chars[start + level] == " " else { return nil }

        var contentStart = start + level + 1
        while contentStart < range.upperBound, chars[contentStart] == " " {
            contentStart += 1
        }
        guard contentStart < range.upperBound else { return nil }
        return (start..<contentStart, contentStart..<range.upperBound)
    }

    private static func matchUnorderedListItem(
        _ chars: [Character],
        range: Range<Int>
    ) -> (markerRange: Range<Int>, contentRange: Range<Int>)? {
        guard range.count >= 2 else { return nil }
        let start = range.lowerBound
        let first = chars[start]
        guard (first == "-" || first == "*"), chars[start + 1] == " " else { return nil }
        return (start..<(start + 2), (start + 2)..<range.upperBound)
    }

    private static func matchOrderedListItem(
        _ chars: [Character],
        range: Range<Int>
    ) -> (markerRange: Range<Int>, contentRange: Range<Int>)? {
        let start = range.lowerBound
        let end = range.upperBound
        var idx = start
        while idx < end, chars[idx].isASCII, chars[idx].isNumber {
            idx += 1
        }
        guard idx > start,
              idx + 1 < end,
              chars[idx] == ".",
              chars[idx + 1] == " ",
              Int(String(chars[start..<idx])) != nil else {
            return nil
        }
        return (start..<(idx + 2), (idx + 2)..<end)
    }

    // MARK: - Inline Matchers (1-to-1 with RestrictedMarkdownParser)

    private struct EmphasisMatch {
        let isBold: Bool
        let delimiterCount: Int
        let closeIndex: Int
    }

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
        if start + 1 < limit, chars[start + 1] == "$" {
            let contentStart = start + 2
            guard contentStart < limit, chars[contentStart] != "$" else { return nil }
            var idx = contentStart
            while idx + 1 < limit {
                if chars[idx] == "$", chars[idx + 1] == "$" {
                    return idx > contentStart ? (idx + 2) : nil
                }
                idx += 1
            }
            return nil
        }

        let contentStart = start + 1
        guard contentStart < limit,
              !chars[contentStart].isWhitespace,
              chars[contentStart] != "$" else {
            return nil
        }
        var idx = contentStart + 1
        while idx < limit {
            if chars[idx] == "$" {
                return !chars[idx - 1].isWhitespace ? (idx + 1) : nil
            }
            idx += 1
        }
        return nil
    }

    private static func matchBracketParenLinkRanges(
        in chars: [Character],
        at start: Int,
        limit: Int
    ) -> (labelRange: Range<Int>, nextIndex: Int)? {
        guard let (labelRange, _, nextIndex) = matchBracketParenLink(in: chars, at: start, limit: limit) else {
            return nil
        }
        return (labelRange, nextIndex)
    }

    private static func matchBracketParenLink(
        in chars: [Character],
        at start: Int,
        limit: Int
    ) -> (labelRange: Range<Int>, url: String, nextIndex: Int)? {
        guard start < limit, chars[start] == "[" else { return nil }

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
        limit: Int,
        lineContentStart: Int
    ) -> EmphasisMatch? {
        let openRun = runLength(of: delimiter, in: chars, from: start, limit: limit)

        if delimiter == "_", start > lineContentStart, isWordChar(chars[start - 1]) {
            return nil
        }

        if openRun >= 3 {
            let innerStart = start + 1
            guard innerStart < limit, !chars[innerStart].isWhitespace else { return nil }
            if let closeIdx = findClosingSingleEmphasis(
                delimiter: delimiter,
                in: chars,
                from: innerStart,
                limit: limit,
                lineContentStart: lineContentStart
            ) {
                return EmphasisMatch(isBold: false, delimiterCount: 1, closeIndex: closeIdx)
            }
        }

        if openRun == 2 {
            let innerStart = start + 2
            guard innerStart < limit, !chars[innerStart].isWhitespace else { return nil }
            if let closeIdx = findClosingDoubleEmphasis(
                delimiter: delimiter,
                in: chars,
                from: innerStart,
                limit: limit,
                lineContentStart: lineContentStart
            ) {
                return EmphasisMatch(isBold: true, delimiterCount: 2, closeIndex: closeIdx)
            }
        }

        if openRun == 1 {
            let innerStart = start + 1
            guard innerStart < limit, !chars[innerStart].isWhitespace else { return nil }
            if let closeIdx = findClosingSingleEmphasis(
                delimiter: delimiter,
                in: chars,
                from: innerStart,
                limit: limit,
                lineContentStart: lineContentStart
            ) {
                return EmphasisMatch(isBold: false, delimiterCount: 1, closeIndex: closeIdx)
            }
        }

        return nil
    }

    private static func canCloseEmphasis(
        delimiter: Character,
        in chars: [Character],
        runStart: Int,
        runEnd: Int,
        limit: Int,
        lineContentStart: Int
    ) -> Bool {
        guard runStart > lineContentStart, !chars[runStart - 1].isWhitespace else { return false }
        if delimiter == "_", runEnd < limit, isWordChar(chars[runEnd]) {
            return false
        }
        return true
    }

    private static func findClosingDoubleEmphasis(
        delimiter: Character,
        in chars: [Character],
        from start: Int,
        limit: Int,
        lineContentStart: Int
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
                    } else if canCloseEmphasis(
                        delimiter: delimiter,
                        in: chars,
                        runStart: idx,
                        runEnd: runEnd,
                        limit: limit,
                        lineContentStart: lineContentStart
                    ) {
                        hasOpenSingle = false
                    }
                    idx = runEnd
                    continue
                }

                if len == 2, idx > start,
                   canCloseEmphasis(
                       delimiter: delimiter,
                       in: chars,
                       runStart: idx,
                       runEnd: runEnd,
                       limit: limit,
                       lineContentStart: lineContentStart
                   ) {
                    return idx
                }

                if len >= 3, idx > start,
                   canCloseEmphasis(
                       delimiter: delimiter,
                       in: chars,
                       runStart: idx,
                       runEnd: runEnd,
                       limit: limit,
                       lineContentStart: lineContentStart
                   ) {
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
        limit: Int,
        lineContentStart: Int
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
                    } else if canCloseEmphasis(
                        delimiter: delimiter,
                        in: chars,
                        runStart: idx,
                        runEnd: runEnd,
                        limit: limit,
                        lineContentStart: lineContentStart
                    ) {
                        inDouble = false
                    }
                    idx = runEnd
                    continue
                }

                if len == 1, !inDouble, idx > start,
                   canCloseEmphasis(
                       delimiter: delimiter,
                       in: chars,
                       runStart: idx,
                       runEnd: runEnd,
                       limit: limit,
                       lineContentStart: lineContentStart
                   ) {
                    return idx
                }

                if len >= 3, idx > start,
                   canCloseEmphasis(
                       delimiter: delimiter,
                       in: chars,
                       runStart: idx,
                       runEnd: runEnd,
                       limit: limit,
                       lineContentStart: lineContentStart
                   ) {
                    return inDouble ? (idx + 2) : idx
                }

                idx = runEnd
                continue
            }
            idx += 1
        }
        return nil
    }
}
