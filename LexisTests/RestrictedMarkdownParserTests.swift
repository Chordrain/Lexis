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
}
