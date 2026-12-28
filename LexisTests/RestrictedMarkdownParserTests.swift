import AppKit
import SwiftUI
import XCTest

final class RestrictedMarkdownParserTests: XCTestCase {

    // MARK: - 1. Whitelisted Block Syntax (H1, H2, Unordered & Ordered Lists)

    func testHeading1AndHeading2AreParsed() {
        let md = """
        # Core Meaning
        ## Etymology & Nuance
        """
        let doc = RestrictedMarkdownParser.parse(md)
        XCTAssertEqual(
            doc.blocks,
            [
                .heading1([.text("Core Meaning")]),
                .heading2([.text("Etymology & Nuance")])
            ]
        )
    }

    func testHeading3AndDeeperArePreservedLiterally() {
        let md = """
        ### Tertiary Heading
        #### Quaternary Heading
        ###### Level Six
        #NoSpaceHashtag
        """
        let doc = RestrictedMarkdownParser.parse(md)
        XCTAssertEqual(
            doc.blocks,
            [
                .paragraph([
                    .text("### Tertiary Heading\n#### Quaternary Heading\n###### Level Six\n#NoSpaceHashtag")
                ])
            ]
        )
    }

    func testUnorderedAndOrderedLists() {
        let md = """
        - Dash bullet one
        * Star bullet two

        1. First example
        2. Second example
        10. Tenth example
        """
        let doc = RestrictedMarkdownParser.parse(md)
        XCTAssertEqual(
            doc.blocks,
            [
                .unorderedList([
                    [.text("Dash bullet one")],
                    [.text("Star bullet two")]
                ]),
                .orderedList([
                    OrderedListItem(number: 1, inlines: [.text("First example")]),
                    OrderedListItem(number: 2, inlines: [.text("Second example")]),
                    OrderedListItem(number: 10, inlines: [.text("Tenth example")])
                ])
            ]
        )
    }

    // MARK: - 2. Whitelisted Inline Syntax (Bold, Italic, Underline, Links)

    func testBoldAndItalicVariantsAndIntrawordUnderscoreProtection() {
        let inlines = RestrictedMarkdownParser.parseInlines(
            "**bold1** and __bold2__, *italic1* and _italic2_, plus snake_case_var"
        )
        XCTAssertEqual(
            inlines,
            [
                .bold([.text("bold1")]),
                .text(" and "),
                .bold([.text("bold2")]),
                .text(", "),
                .italic([.text("italic1")]),
                .text(" and "),
                .italic([.text("italic2")]),
                .text(", plus snake_case_var")
            ]
        )
    }

    func testUnderlineSupportsBothDoublePlusAndUTagWhileIgnoringOtherHTMLAndCPlusPlus() {
        let inlines = RestrictedMarkdownParser.parseInlines(
            "Compare ++shockingly++ with <u>flagrantly</u> in C++ and C++20, not <b>bold</b>."
        )
        XCTAssertEqual(
            inlines,
            [
                .text("Compare "),
                .underline([.text("shockingly")]),
                .text(" with "),
                .underline([.text("flagrantly")]),
                .text(" in C++ and C++20, not <b>bold</b>.")
            ]
        )
    }

    func testLinksWithPlainNestedAndParenthesizedURLs() {
        let inlines = RestrictedMarkdownParser.parseInlines(
            "Reference: [Online Etymology Dictionary](https://etymonline.com) and [**Word**](https://en.wikipedia.org/wiki/Word_(linguistics))"
        )
        XCTAssertEqual(
            inlines,
            [
                .text("Reference: "),
                .link(label: [.text("Online Etymology Dictionary")], url: "https://etymonline.com"),
                .text(" and "),
                .link(label: [.bold([.text("Word")])], url: "https://en.wikipedia.org/wiki/Word_(linguistics)")
            ]
        )
    }

    // MARK: - 3. Nested Combinations & Complete Mockup Document

    func testNestedBoldItalicUnderlineCombinations() {
        let doc = RestrictedMarkdownParser.parse("""
        1. *"We've been misleading you most **egregiously**."*
        2. *Outer italic with **trailing bold***
        3. **Outer bold with *trailing italic***
        4. ***Triple emphasis*** and ++**bold underlined**++
        """)

        XCTAssertEqual(
            doc.blocks,
            [
                .orderedList([
                    OrderedListItem(
                        number: 1,
                        inlines: [
                            .italic([
                                .text("\"We've been misleading you most "),
                                .bold([.text("egregiously")]),
                                .text(".\"")
                            ])
                        ]
                    ),
                    OrderedListItem(
                        number: 2,
                        inlines: [
                            .italic([
                                .text("Outer italic with "),
                                .bold([.text("trailing bold")])
                            ])
                        ]
                    ),
                    OrderedListItem(
                        number: 3,
                        inlines: [
                            .bold([
                                .text("Outer bold with "),
                                .italic([.text("trailing italic")])
                            ])
                        ]
                    ),
                    OrderedListItem(
                        number: 4,
                        inlines: [
                            .italic([.bold([.text("Triple emphasis")])]),
                            .text(" and "),
                            .underline([.bold([.text("bold underlined")])])
                        ]
                    )
                ])
            ]
        )
    }

    // MARK: - 4. Non-Whitelisted Syntax Must Remain Verbatim Plain Text

    func testImageIsNeverMisparsedAsLinkEvenAlongsideRealLinks() {
        let inlines = RestrictedMarkdownParser.parseInlines(
            "Diagram ![alt *star*](https://example.com/a_b.png) vs [Real Link](https://example.com)"
        )
        XCTAssertEqual(
            inlines,
            [
                .text("Diagram ![alt *star*](https://example.com/a_b.png) vs "),
                .link(label: [.text("Real Link")], url: "https://example.com")
            ]
        )
    }

    func testInlineCodeAndFencedCodeBlocksRemainLiteralPlainText() {
        let md = """
        Inline `let x = a * b + **notBold**` code.

        ```swift
        # Not a heading
        - Not a list
        let link = "[no](https://example.com)"
        ```
        """
        let doc = RestrictedMarkdownParser.parse(md)
        XCTAssertEqual(
            doc.blocks,
            [
                .paragraph([
                    .text("Inline `let x = a * b + **notBold**` code.")
                ]),
                .paragraph([
                    .text("```swift\n# Not a heading\n- Not a list\nlet link = \"[no](https://example.com)\"\n```")
                ])
            ]
        )
    }

    func testFormulasBlockquotesStrikethroughTablesAndHorizontalRulesRemainLiteral() {
        let md = """
        Formula $E = m * c^2$ and $$x_1 * y_1$$ stay literal.

        > Quoted line is not a blockquote node

        ~~strikethrough~~

        ---

        | Term | Meaning |
        | ---- | ------- |
        | egress | exit |
        """
        let doc = RestrictedMarkdownParser.parse(md)
        XCTAssertEqual(
            doc.blocks,
            [
                .paragraph([
                    .text("Formula $E = m * c^2$ and $$x_1 * y_1$$ stay literal.")
                ]),
                .paragraph([
                    .text("> Quoted line is not a blockquote node")
                ]),
                .paragraph([
                    .text("~~strikethrough~~")
                ]),
                .paragraph([
                    .text("---")
                ]),
                .paragraph([
                    .text("| Term | Meaning |\n| ---- | ------- |\n| egress | exit |")
                ])
            ]
        )
    }

    // MARK: - 5. Live Markdown Editor Rendering (Visible Markers + Real-Time Re-Rendering)

    func testLiveStylerKeepsAllMarkersVisibleWhileRenderingAllSevenCategories() {
        let raw = """
        # Core Meaning
        ## Etymology & Nuance
        Adverb with **bold**, *italic*, ++underlined++, and <u>htmlUnder</u>.
        - Bullet item
        1. [Etymonline](https://etymonline.com)
        """
        let storage = NSTextStorage(string: raw)
        let baseSize: CGFloat = 15
        LiveMarkdownStyler.apply(to: storage, baseFontSize: baseSize)

        // All raw Markdown markers remain intact in the underlying string
        XCTAssertEqual(storage.string, raw)

        let ns = storage.string as NSString

        // 1. H1: `# ` marker & `Core Meaning` share 1.45x size, content is semibold primary, marker is muted
        let h1MarkerRange = ns.range(of: "# ")
        let h1TextRange = ns.range(of: "Core Meaning")
        let h1MarkerFont = storage.attribute(.font, at: h1MarkerRange.location, effectiveRange: nil) as? NSFont
        let h1TextFont = storage.attribute(.font, at: h1TextRange.location, effectiveRange: nil) as? NSFont
        XCTAssertEqual(h1MarkerFont?.pointSize, MonochromeTheme.heading1FontSize(for: baseSize))
        XCTAssertEqual(h1TextFont?.pointSize, MonochromeTheme.heading1FontSize(for: baseSize))
        XCTAssertEqual(
            storage.attribute(.foregroundColor, at: h1MarkerRange.location, effectiveRange: nil) as? NSColor,
            MonochromeTheme.nsSyntaxMarker
        )
        XCTAssertEqual(
            storage.attribute(.foregroundColor, at: h1TextRange.location, effectiveRange: nil) as? NSColor,
            MonochromeTheme.nsPrimaryText
        )

        // 2. H2: `## ` marker & `Etymology & Nuance` share 1.05x size
        let h2TextRange = ns.range(of: "Etymology & Nuance")
        let h2TextFont = storage.attribute(.font, at: h2TextRange.location, effectiveRange: nil) as? NSFont
        XCTAssertEqual(h2TextFont?.pointSize, MonochromeTheme.heading2FontSize(for: baseSize))
        XCTAssertEqual(
            storage.attribute(.foregroundColor, at: h2TextRange.location, effectiveRange: nil) as? NSColor,
            MonochromeTheme.nsHeading2Text
        )

        // 3. Bold: `**` markers muted regular, `bold` bold weight
        let boldMarkerLoc = ns.range(of: "**bold**").location
        let boldContentLoc = ns.range(of: "bold").location
        let boldFont = storage.attribute(.font, at: boldContentLoc, effectiveRange: nil) as? NSFont
        XCTAssertTrue(boldFont?.fontDescriptor.symbolicTraits.contains(.bold) == true)
        XCTAssertEqual(
            storage.attribute(.foregroundColor, at: boldMarkerLoc, effectiveRange: nil) as? NSColor,
            MonochromeTheme.nsSyntaxMarker
        )

        // 4. Italic: `*` markers muted, `italic` serif italic
        let italicContentLoc = ns.range(of: "italic").location
        let italicFont = storage.attribute(.font, at: italicContentLoc, effectiveRange: nil) as? NSFont
        XCTAssertTrue(italicFont?.fontDescriptor.symbolicTraits.contains(.italic) == true)

        // 5. Underline (`++...++` & `<u>...</u>`): content underlined, delimiters NOT underlined
        let plusRange = ns.range(of: "++underlined++")
        let underlinedLoc = ns.range(of: "underlined").location
        XCTAssertNil(storage.attribute(.underlineStyle, at: plusRange.location, effectiveRange: nil))
        XCTAssertEqual(
            storage.attribute(.underlineStyle, at: underlinedLoc, effectiveRange: nil) as? Int,
            NSUnderlineStyle.single.rawValue
        )
        let uTagRange = ns.range(of: "<u>htmlUnder</u>")
        let htmlUnderLoc = ns.range(of: "htmlUnder").location
        XCTAssertNil(storage.attribute(.underlineStyle, at: uTagRange.location, effectiveRange: nil))
        XCTAssertEqual(
            storage.attribute(.underlineStyle, at: htmlUnderLoc, effectiveRange: nil) as? Int,
            NSUnderlineStyle.single.rawValue
        )

        // 6. Lists: hanging headIndent > 0 on list lines
        let bulletLoc = ns.range(of: "- Bullet item").location
        let bulletPara = storage.attribute(.paragraphStyle, at: bulletLoc, effectiveRange: nil) as? NSParagraphStyle
        XCTAssertGreaterThan(bulletPara?.headIndent ?? 0, 0)

        // 7. Link: `[` and `](...)` not underlined, label underlined in monochrome without NSAttributedString.Key.link
        let linkLabelLoc = ns.range(of: "Etymonline").location
        let linkURLLoc = ns.range(of: "https://etymonline.com").location
        XCTAssertEqual(
            storage.attribute(.underlineStyle, at: linkLabelLoc, effectiveRange: nil) as? Int,
            NSUnderlineStyle.single.rawValue
        )
        XCTAssertNil(storage.attribute(.underlineStyle, at: linkURLLoc, effectiveRange: nil))
        XCTAssertNil(storage.attribute(.link, at: linkLabelLoc, effectiveRange: nil))
    }

    func testLiveStylerPreservesUTF16AlignmentWithEmojiCJKAndProtectedConstructs() {
        let raw = "😀 中文 `code *notItalic*` ![alt *img*](https://a.com) **真粗体** snake_case_var"
        let storage = NSTextStorage(string: raw)
        LiveMarkdownStyler.apply(to: storage, baseFontSize: 15)

        let ns = storage.string as NSString
        let boldLoc = ns.range(of: "真粗体").location
        let boldFont = storage.attribute(.font, at: boldLoc, effectiveRange: nil) as? NSFont
        XCTAssertTrue(boldFont?.fontDescriptor.symbolicTraits.contains(.bold) == true)

        for literal in ["notItalic", "img", "case"] {
            let loc = ns.range(of: literal).location
            let font = storage.attribute(.font, at: loc, effectiveRange: nil) as? NSFont
            XCTAssertFalse(font?.fontDescriptor.symbolicTraits.contains(.italic) == true)
            XCTAssertFalse(font?.fontDescriptor.symbolicTraits.contains(.bold) == true)
        }
    }

    @MainActor
    func testMarkdownEditorRendersOnSwitchAndReRendersLiveAsMarkersAreEdited() {
        var markdown = "# Title\n**bold** and ++line++"
        let baseSize: CGFloat = 15

        let editor = MonochromeMarkdownEditor(
            text: Binding(get: { markdown }, set: { markdown = $0 }),
            baseFontSize: baseSize
        )
        .frame(width: 360, height: 220)

        let hosting = NSHostingView(rootView: editor)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: 240),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()

        func findEditorContainer(in view: NSView) -> MarkdownEditorContainerView? {
            if let matched = view as? MarkdownEditorContainerView { return matched }
            for sub in view.subviews {
                if let found = findEditorContainer(in: sub) { return found }
            }
            return nil
        }

        guard let container = findEditorContainer(in: hosting) else {
            XCTFail("Expected MarkdownEditorContainerView")
            return
        }
        let textView = container.textView
        guard let storage = textView.textStorage else {
            XCTFail("Expected NSTextStorage")
            return
        }
        XCTAssertTrue(window.makeFirstResponder(textView))

        // 1. Immediately upon entering edit view: markers remain visible AND text is rendered
        XCTAssertEqual(textView.string, "# Title\n**bold** and ++line++")
        let initialTitleFont = storage.attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        XCTAssertEqual(initialTitleFont?.pointSize, MonochromeTheme.heading1FontSize(for: baseSize))

        let initialBoldLoc = (textView.string as NSString).range(of: "bold").location
        let initialBoldFont = storage.attribute(.font, at: initialBoldLoc, effectiveRange: nil) as? NSFont
        XCTAssertTrue(initialBoldFont?.fontDescriptor.symbolicTraits.contains(.bold) == true)

        // 2. Delete one trailing `*` from `**bold**` -> `**bold*`: live re-renders `bold` as italic!
        let lastStarInBold = (textView.string as NSString).range(of: "**bold**").location + 7
        textView.insertText("", replacementRange: NSRange(location: lastStarInBold, length: 1))
        XCTAssertEqual(markdown, "# Title\n**bold* and ++line++")

        let nowItalicLoc = (textView.string as NSString).range(of: "bold").location
        let nowItalicFont = storage.attribute(.font, at: nowItalicLoc, effectiveRange: nil) as? NSFont
        XCTAssertTrue(nowItalicFont?.fontDescriptor.symbolicTraits.contains(.italic) == true)
        XCTAssertFalse(nowItalicFont?.fontDescriptor.symbolicTraits.contains(.bold) == true)

        // 3. Delete remaining trailing `*` -> `**bold`: live reverts `bold` to plain upright body text!
        let remainingCloseStar = (textView.string as NSString).range(of: "**bold*").location + 6
        textView.insertText("", replacementRange: NSRange(location: remainingCloseStar, length: 1))
        let plainLoc = (textView.string as NSString).range(of: "bold").location
        let plainFont = storage.attribute(.font, at: plainLoc, effectiveRange: nil) as? NSFont
        XCTAssertFalse(plainFont?.fontDescriptor.symbolicTraits.contains(.italic) == true)
        XCTAssertFalse(plainFont?.fontDescriptor.symbolicTraits.contains(.bold) == true)

        // 4. Type `**` back -> `**bold**`: live re-renders `bold` as bold immediately!
        textView.insertText("**", replacementRange: NSRange(location: plainLoc + 4, length: 0))
        let restoredBoldFont = storage.attribute(.font, at: plainLoc, effectiveRange: nil) as? NSFont
        XCTAssertTrue(restoredBoldFont?.fontDescriptor.symbolicTraits.contains(.bold) == true)

        // 5. Modify `# Title` -> `### Title` (H3 is not whitelisted): live reverts heading size to body size
        textView.insertText("##", replacementRange: NSRange(location: 0, length: 0))
        let h3Font = storage.attribute(.font, at: 4, effectiveRange: nil) as? NSFont
        XCTAssertEqual(h3Font?.pointSize, baseSize)

        // 6. Delete one `#` -> `## Title`: live renders as H2 (`1.05x`), and cursor height adapts to line
        textView.insertText("", replacementRange: NSRange(location: 0, length: 1))
        let h2Font = storage.attribute(.font, at: 3, effectiveRange: nil) as? NSFont
        XCTAssertEqual(h2Font?.pointSize, MonochromeTheme.heading2FontSize(for: baseSize))

        // Delete another `#` -> `# Title`: cursor on H1 line uses H1 height, cursor on body line uses body height
        textView.insertText("", replacementRange: NSRange(location: 0, length: 1))
        let expectedH1Cursor = MonochromeSingleLineField.lineHeight(
            for: NSFont.systemFont(ofSize: MonochromeTheme.heading1FontSize(for: baseSize), weight: .regular)
        )
        let expectedBodyCursor = MonochromeSingleLineField.lineHeight(
            for: MonochromeTheme.bodyNSFont(for: baseSize)
        )
        textView.setSelectedRange(NSRange(location: 3, length: 0))
        XCTAssertEqual(textView.targetCursorHeight, expectedH1Cursor, accuracy: 0.01)

        textView.setSelectedRange(NSRange(location: (textView.string as NSString).length, length: 0))
        XCTAssertEqual(textView.targetCursorHeight, expectedBodyCursor, accuracy: 0.01)
    }

    @MainActor
    func testEditingModeMatchesReadingModeTotalHeightLineSpacingAndListIndents() {
        let width: CGFloat = 420
        let baseSize: CGFloat = 15

        // Test both with blank separator lines (`\n\n`) and without blank separator lines (`\n`)
        let markdownWithBlankLines = """
        # Core Meaning
        Plain text paragraph that wraps cleanly across two lines inside a four hundred twenty point column.

        ## Etymology & Nuance
        - First bullet item that also wraps onto a second continuation line cleanly
        - Second bullet item

        ## Examples
        1. First numbered example line
        2. Second numbered example line
        """

        let markdownWithoutBlankLines = """
        # Core Meaning
        Plain text paragraph that wraps cleanly across two lines inside a four hundred twenty point column.
        ## Etymology & Nuance
        - First bullet item that also wraps onto a second continuation line cleanly
        - Second bullet item
        ## Examples
        1. First numbered example line
        2. Second numbered example line
        """

        func findEditorContainer(in view: NSView) -> MarkdownEditorContainerView? {
            if let matched = view as? MarkdownEditorContainerView { return matched }
            for sub in view.subviews {
                if let found = findEditorContainer(in: sub) { return found }
            }
            return nil
        }

        for sample in [markdownWithBlankLines, markdownWithoutBlankLines] {
            // 1. Measure Reading Mode (`RestrictedMarkdownView`) exact rendered height
            let readingHost = NSHostingView(
                rootView: RestrictedMarkdownView(markdown: sample, baseFontSize: baseSize)
                    .frame(width: width, alignment: .topLeading)
            )
            readingHost.frame = NSRect(x: 0, y: 0, width: width, height: 1200)
            readingHost.layoutSubtreeIfNeeded()
            let readingHeight = readingHost.fittingSize.height

            // 2. Measure Editing Mode (`MonochromeMarkdownEditor`) exact laid-out text height at the same width
            var draft = sample
            let editorHost = NSHostingView(
                rootView: MonochromeMarkdownEditor(
                    text: Binding(get: { draft }, set: { draft = $0 }),
                    baseFontSize: baseSize
                )
                .frame(width: width, height: 800)
            )
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: width + 40, height: 900),
                styleMask: [.titled],
                backing: .buffered,
                defer: false
            )
            window.contentView = editorHost
            editorHost.layoutSubtreeIfNeeded()

            guard let container = findEditorContainer(in: editorHost),
                  let layoutManager = container.textView.layoutManager,
                  let textContainer = container.textView.textContainer else {
                XCTFail("Expected editor layout components")
                return
            }
            container.layoutSubtreeIfNeeded()
            layoutManager.ensureLayout(for: textContainer)
            let editingHeight = layoutManager.usedRect(for: textContainer).height

            XCTAssertEqual(
                editingHeight,
                readingHeight,
                accuracy: 0.5,
                "Editing mode vertical rhythm must match Reading mode pixel-for-pixel"
            )

            // Verify unordered (`x == 26`) and ordered (`x == 28`) list item text start columns in container coordinates match Reading Mode
            let bleedOffset = container.scrollView.frame.minX
            let ns = container.textView.string as NSString
            let bulletContentLoc = ns.range(of: "First bullet").location
            let bulletGlyph = layoutManager.glyphIndexForCharacter(at: bulletContentLoc)
            XCTAssertEqual(bleedOffset + layoutManager.location(forGlyphAt: bulletGlyph).x, 26.0, accuracy: 0.5)

            let orderedContentLoc = ns.range(of: "First numbered").location
            let orderedGlyph = layoutManager.glyphIndexForCharacter(at: orderedContentLoc)
            XCTAssertEqual(bleedOffset + layoutManager.location(forGlyphAt: orderedGlyph).x, 28.0, accuracy: 0.5)
        }

        // Pixel-band comparison on full Chinese + English + Italic + Title pane!
        let mixedNote = """
        # 核心释义 Core
        副词。极其恶劣地 **Shockingly** bad and ++negative++.

        ## 词源与用法 Etymology
        - 来自拉丁语 *ex-* (out of) + *grex*
        - *Pure italic bullet item*

        *Pure italic paragraph line*

        Trailing paragraph after italic block
        """
        let paneSize = NSSize(width: 680, height: 560)
        let titleFont = MonochromeTheme.titleNSFont(for: baseSize)
        let titleHeight = MonochromeSingleLineField.lineHeight(for: titleFont)

        func bands(for view: NSView) -> [(Double, Double)] {
            view.frame = NSRect(origin: .zero, size: paneSize)
            view.layoutSubtreeIfNeeded()
            let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
            view.cacheDisplay(in: view.bounds, to: rep)
            let scale = Double(rep.pixelsHigh) / Double(paneSize.height)
            var out: [(Double, Double)] = []
            var inB = false
            var s = 0
            for y in 0..<rep.pixelsHigh {
                var ink = false
                for x in 0..<rep.pixelsWide {
                    if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB) {
                        let lum = (c.redComponent + c.greenComponent + c.blueComponent) / 3.0
                        if c.alphaComponent > 0.1 && lum < 0.80 { ink = true; break }
                    }
                }
                if ink && !inB { inB = true; s = y }
                else if !ink && inB { out.append((Double(s)/scale, Double(y - 1)/scale)); inB = false }
            }
            if inB { out.append((Double(s)/scale, Double(rep.pixelsHigh - 1)/scale)) }
            return out
        }

        let readPane = ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: MonochromeTheme.titleToBodySpacing) {
                Text("egregiously")
                    .font(Font(titleFont))
                    .foregroundStyle(MonochromeTheme.primaryText)
                    .frame(maxWidth: .infinity, minHeight: titleHeight, maxHeight: titleHeight, alignment: .topLeading)
                RestrictedMarkdownView(markdown: mixedNote, baseFontSize: baseSize)
            }
            .padding(.horizontal, MonochromeTheme.detailHorizontalPadding)
            .padding(.top, MonochromeTheme.detailTopPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(width: paneSize.width, height: paneSize.height)
        .background(Color.white)

        var dTerm = "egregiously"
        var dNote = mixedNote
        let editPane = VStack(alignment: .leading, spacing: MonochromeTheme.titleToBodySpacing) {
            MonochromeSingleLineField(
                text: Binding(get: { dTerm }, set: { dTerm = $0 }),
                font: titleFont,
                textColor: MonochromeTheme.nsPrimaryText,
                placeholder: ""
            )
            .frame(maxWidth: .infinity, minHeight: titleHeight, maxHeight: titleHeight, alignment: .leading)
            MonochromeMarkdownEditor(
                text: Binding(get: { dNote }, set: { dNote = $0 }),
                baseFontSize: baseSize
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, MonochromeTheme.detailHorizontalPadding)
        .padding(.top, MonochromeTheme.detailTopPadding)
        .frame(width: paneSize.width, height: paneSize.height, alignment: .topLeading)
        .background(Color.white)

        let win = NSWindow(contentRect: NSRect(origin: .zero, size: paneSize), styleMask: [.borderless], backing: .buffered, defer: false)
        let hr = NSHostingView(rootView: readPane)
        win.contentView = hr
        let rBands = bands(for: hr)

        let he = NSHostingView(rootView: editPane)
        win.contentView = he
        let eBands = bands(for: he)

        XCTAssertEqual(rBands.count, eBands.count)
        for idx in 0..<min(rBands.count, eBands.count) {
            XCTAssertEqual(
                eBands[idx].0,
                rBands[idx].0,
                accuracy: 0.01,
                "Line band \(idx) top y must match Reading Mode to 0.0pt"
            )
        }
    }
}
