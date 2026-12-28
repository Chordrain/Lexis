import AppKit
import SwiftUI

/// Right-hand detail container that switches cleanly between Reading Mode and Editing Mode with zero layout jump.
struct WordDetailView: View {
    let entry: WordEntry?
    let isEditing: Bool
    let isTranslucent: Bool
    let baseFontSize: CGFloat
    let titleFocusRequestID: Int
    let bodyFocusRequestID: Int
    let onCommitChanges: () -> Void

    private var paneBackground: Color {
        isTranslucent ? .clear : MonochromeTheme.contentBackground
    }

    var body: some View {
        Group {
            if let entry {
                if isEditing {
                    WordEditorView(
                        entry: entry,
                        isTranslucent: isTranslucent,
                        baseFontSize: baseFontSize,
                        titleFocusRequestID: titleFocusRequestID,
                        bodyFocusRequestID: bodyFocusRequestID,
                        onCommitChanges: onCommitChanges
                    )
                } else {
                    readingView(for: entry)
                }
            } else {
                // Zero instructional copy in empty state
                paneBackground
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(paneBackground)
    }

    private func readingView(for entry: WordEntry) -> some View {
        let titleFont = MonochromeTheme.titleNSFont(for: baseFontSize)
        let titleHeight = MonochromeSingleLineField.lineHeight(for: titleFont)

        return ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: MonochromeTheme.titleToBodySpacing) {
                Text(entry.term)
                    .font(Font(titleFont))
                    .foregroundStyle(MonochromeTheme.primaryText)
                    .frame(maxWidth: .infinity, minHeight: titleHeight, maxHeight: titleHeight, alignment: .topLeading)

                if !entry.noteMarkdown.isEmpty {
                    RestrictedMarkdownView(
                        markdown: entry.noteMarkdown,
                        baseFontSize: baseFontSize
                    )
                }
            }
            .padding(.horizontal, MonochromeTheme.detailHorizontalPadding)
            .padding(.top, MonochromeTheme.detailTopPadding)
            .padding(.bottom, MonochromeTheme.detailBottomPadding)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(paneBackground)
    }
}
