import AppKit
import SwiftData
import SwiftUI

/// Pure SF Pro zero-chrome Markdown editor sharing exact coordinates, font, and line height with Reading Mode.
struct WordEditorView: View {
    @Bindable var entry: WordEntry
    let isTranslucent: Bool
    let baseFontSize: CGFloat
    let titleFocusRequestID: Int
    let bodyFocusRequestID: Int
    let onCommitChanges: () -> Void

    @State private var draftTerm: String
    @State private var draftMarkdown: String
    @State private var lastValidTerm: String

    init(
        entry: WordEntry,
        isTranslucent: Bool,
        baseFontSize: CGFloat,
        titleFocusRequestID: Int,
        bodyFocusRequestID: Int,
        onCommitChanges: @escaping () -> Void
    ) {
        self.entry = entry
        self.isTranslucent = isTranslucent
        self.baseFontSize = baseFontSize
        self.titleFocusRequestID = titleFocusRequestID
        self.bodyFocusRequestID = bodyFocusRequestID
        self.onCommitChanges = onCommitChanges

        let trimmed = entry.term.trimmingCharacters(in: .whitespacesAndNewlines)
        self._draftTerm = State(initialValue: entry.term)
        self._draftMarkdown = State(initialValue: entry.noteMarkdown)
        self._lastValidTerm = State(initialValue: trimmed.isEmpty ? entry.term : trimmed)
    }

    private var titleNSFont: NSFont {
        MonochromeTheme.titleNSFont(for: baseFontSize)
    }

    private var titleHeight: CGFloat {
        MonochromeSingleLineField.lineHeight(for: titleNSFont)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MonochromeTheme.titleToBodySpacing) {
            MonochromeSingleLineField(
                text: $draftTerm,
                font: titleNSFont,
                textColor: MonochromeTheme.nsPrimaryText,
                placeholder: "",
                focusRequestID: titleFocusRequestID,
                onSubmit: {
                    commitTermIfValid()
                }
            )
            .frame(maxWidth: .infinity, minHeight: titleHeight, maxHeight: titleHeight, alignment: .leading)

            MonochromeMarkdownEditor(
                text: $draftMarkdown,
                baseFontSize: baseFontSize,
                focusRequestID: bodyFocusRequestID
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .padding(.horizontal, MonochromeTheme.detailHorizontalPadding)
        .padding(.top, MonochromeTheme.detailTopPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(isTranslucent ? Color.clear : MonochromeTheme.contentBackground)
        .onAppear {
            syncFromEntry()
        }
        .onChange(of: entry.id) { _, _ in
            syncFromEntry()
        }
        .onChange(of: draftTerm) { _, newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                lastValidTerm = trimmed
                entry.updateTerm(newValue)
                onCommitChanges()
            }
        }
        .onChange(of: draftMarkdown) { _, newValue in
            entry.updateNote(newValue)
            onCommitChanges()
        }
        .onDisappear {
            commitTermIfValid()
        }
    }

    private func syncFromEntry() {
        draftTerm = entry.term
        draftMarkdown = entry.noteMarkdown
        let trimmed = entry.term.trimmingCharacters(in: .whitespacesAndNewlines)
        lastValidTerm = trimmed.isEmpty ? entry.term : trimmed
    }

    private func commitTermIfValid() {
        let trimmed = draftTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            if !lastValidTerm.isEmpty {
                draftTerm = lastValidTerm
                entry.updateTerm(lastValidTerm)
            }
        } else {
            entry.updateTerm(trimmed)
        }
        onCommitChanges()
    }
}
