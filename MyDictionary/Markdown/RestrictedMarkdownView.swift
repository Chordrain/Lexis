import AppKit
import SwiftUI

/// Pure monochrome renderer for `RestrictedMarkdownParser` AST.
/// Matches the exact SF Pro typography, font scale, and line spacing of the editor.
struct RestrictedMarkdownView: View {
    let markdown: String
    let baseFontSize: CGFloat

    private var document: MarkdownDocument {
        RestrictedMarkdownParser.parse(markdown)
    }

    private var lineSpacing: CGFloat {
        MonochromeTheme.bodyLineSpacing(for: baseFontSize)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: round(baseFontSize * 0.95)) {
            ForEach(Array(document.blocks.enumerated()), id: \.offset) { index, block in
                blockView(for: block, isFirst: index == 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tint(MonochromeTheme.primaryText)
        .environment(\.openURL, OpenURLAction { url in
            NSWorkspace.shared.open(url)
            return .handled
        })
    }

    @ViewBuilder
    private func blockView(for block: MarkdownBlock, isFirst: Bool) -> some View {
        switch block {
        case .heading1(let inlines):
            inlineText(
                inlines,
                fontSize: round(baseFontSize * 1.45),
                baseWeight: .semibold,
                baseColor: MonochromeTheme.primaryText
            )
            .lineSpacing(round(baseFontSize * 0.25))
            .padding(.top, isFirst ? 0 : round(baseFontSize * 0.45))

        case .heading2(let inlines):
            inlineText(
                inlines,
                fontSize: round(baseFontSize * 1.05),
                baseWeight: .medium,
                baseColor: Color(white: 0.502)
            )
            .lineSpacing(round(baseFontSize * 0.25))
            .padding(.top, isFirst ? 0 : round(baseFontSize * 0.30))

        case .paragraph(let inlines):
            inlineText(
                inlines,
                fontSize: baseFontSize,
                baseWeight: .regular,
                baseColor: MonochromeTheme.bodyText
            )
            .lineSpacing(lineSpacing)

        case .unorderedList(let items):
            VStack(alignment: .leading, spacing: round(baseFontSize * 0.55)) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, itemInlines in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("•")
                            .font(.system(size: baseFontSize, weight: .semibold))
                            .foregroundStyle(MonochromeTheme.primaryText)
                            .frame(width: 12, alignment: .center)

                        inlineText(
                            itemInlines,
                            fontSize: baseFontSize,
                            baseWeight: .regular,
                            baseColor: MonochromeTheme.bodyText
                        )
                        .lineSpacing(lineSpacing)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.leading, 4)

        case .orderedList(let items):
            VStack(alignment: .leading, spacing: round(baseFontSize * 0.55)) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(item.number).")
                            .font(.system(size: baseFontSize, weight: .regular))
                            .foregroundStyle(MonochromeTheme.primaryText)
                            .frame(minWidth: 18, alignment: .trailing)

                        inlineText(
                            item.inlines,
                            fontSize: baseFontSize,
                            baseWeight: .regular,
                            baseColor: MonochromeTheme.bodyText
                        )
                        .lineSpacing(lineSpacing)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.leading, 2)
        }
    }

    private func inlineText(
        _ inlines: [MarkdownInline],
        fontSize: CGFloat,
        baseWeight: Font.Weight,
        baseColor: Color
    ) -> Text {
        let style = InlineStyleState(
            fontSize: fontSize,
            isBold: false,
            baseWeight: baseWeight,
            isItalic: false,
            isUnderlined: false,
            linkURL: nil,
            baseColor: baseColor
        )
        let attributed = buildAttributedString(from: inlines, style: style)
        return Text(attributed)
    }

    private struct InlineStyleState {
        var fontSize: CGFloat
        var isBold: Bool
        var baseWeight: Font.Weight
        var isItalic: Bool
        var isUnderlined: Bool
        var linkURL: URL?
        var baseColor: Color
    }

    private func buildAttributedString(
        from inlines: [MarkdownInline],
        style: InlineStyleState
    ) -> AttributedString {
        var result = AttributedString()

        for node in inlines {
            switch node {
            case .text(let string):
                result.append(makeStyledRun(string, style: style))

            case .bold(let children):
                var next = style
                next.isBold = true
                next.baseColor = MonochromeTheme.primaryText
                result.append(buildAttributedString(from: children, style: next))

            case .italic(let children):
                var next = style
                next.isItalic = true
                if !next.isBold {
                    next.baseColor = Color(white: 0.18)
                }
                result.append(buildAttributedString(from: children, style: next))

            case .underline(let children):
                var next = style
                next.isUnderlined = true
                result.append(buildAttributedString(from: children, style: next))

            case .link(let label, let rawURL):
                var next = style
                next.isUnderlined = true
                next.baseColor = MonochromeTheme.primaryText
                next.linkURL = resolvedURL(from: rawURL)
                result.append(buildAttributedString(from: label, style: next))
                result.append(makeStyledRun(" ↗", style: next))
            }
        }

        return result
    }

    private func makeStyledRun(_ string: String, style: InlineStyleState) -> AttributedString {
        var run = AttributedString(string)
        let weight: Font.Weight = style.isBold
            ? (style.baseWeight == .semibold ? .bold : .bold)
            : style.baseWeight

        let design: Font.Design = style.isItalic ? .serif : .default
        var font = Font.system(size: style.fontSize, weight: weight, design: design)
        if style.isItalic {
            font = font.italic()
        }

        run.font = font
        run.foregroundColor = style.baseColor

        if style.isUnderlined {
            run.underlineStyle = Text.LineStyle(
                pattern: .solid,
                color: style.linkURL != nil ? MonochromeTheme.linkUnderline : style.baseColor
            )
        }

        if let url = style.linkURL {
            run.link = url
        }

        return run
    }

    private func resolvedURL(from raw: String) -> URL? {
        if let direct = URL(string: raw), direct.scheme != nil {
            return direct
        }
        return URL(string: "https://" + raw)
    }
}
