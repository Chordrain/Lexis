import AppKit
import Observation
import SwiftData
import SwiftUI

/// Bridges menu bar keyboard commands (`⌘N`, `⌘E`, `⌘F`, `⌘+`, `⌘-`, `⌘[`, `⌘]`) to the active split view.
@MainActor
@Observable
final class AppCommandController {
    var openAddWordPopup: (() -> Void)?
    var toggleEditing: (() -> Void)?
    var focusSearch: (() -> Void)?
    var increaseFontSize: (() -> Void)?
    var decreaseFontSize: (() -> Void)?
    var navigateBack: (() -> Void)?
    var navigateForward: (() -> Void)?
    var selectPreviousWord: (() -> Void)?
    var selectNextWord: (() -> Void)?
}

struct MainSplitView: View {
    static let searchFieldIdentifier = NSUserInterfaceItemIdentifier("LexisSearchField")

    @Environment(\.modelContext) private var modelContext
    @Environment(AppCommandController.self) private var commandController

    @Query(sort: \WordEntry.normalizedTerm, order: .forward)
    private var allEntries: [WordEntry]

    @AppStorage("baseFontSize") private var baseFontSize: Double = MonochromeTheme.defaultFontSize
    @AppStorage("isTranslucent") private var isTranslucent: Bool = true

    @State private var history = NavigationHistory()
    @State private var selectedWordID: UUID?
    @State private var isEditing = false
    @State private var isWindowFullScreen = false

    // Top-bar morphing add-word capsule state
    @State private var isAddingWord = false
    @State private var newWordDraft = ""
    @State private var addInputFocusID = 0

    // Search state
    @State private var searchQuery = ""
    @State private var searchFocusID = 0

    // Editor focus triggers
    @State private var editorTitleFocusID = 0
    @State private var editorBodyFocusID = 0

    private var displayedEntries: [WordEntry] {
        WordSearchRanker.filterAndRank(allEntries, query: searchQuery)
    }

    private var selectedEntry: WordEntry? {
        guard let selectedWordID else { return nil }
        return allEntries.first(where: { $0.id == selectedWordID })
    }

    private var subtitleText: String {
        WordSearchRanker.subtitleText(
            totalCount: allEntries.count,
            filteredCount: displayedEntries.count,
            query: searchQuery
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                WordSidebarView(
                    entries: displayedEntries,
                    selectedWordID: selectedWordID,
                    isTranslucent: isTranslucent,
                    isAddingWord: isAddingWord,
                    newWordDraft: $newWordDraft,
                    addWordFocusID: addInputFocusID,
                    onSelectWord: { entry in
                        dismissAddWordInput()
                        selectWord(entry.id, recordInHistory: true, exitEditing: true)
                    },
                    onTapAddButton: {
                        openAddWordInput()
                    },
                    onFocusAddInput: {
                        addInputFocusID += 1
                    },
                    onCommitNewWord: {
                        commitNewWord()
                    },
                    onCancelAddWord: {
                        dismissAddWordInput()
                    },
                    onRenameWord: { entry in
                        dismissAddWordInput()
                        selectWord(entry.id, recordInHistory: true, exitEditing: false)
                        isEditing = true
                        editorTitleFocusID += 1
                    },
                    onDeleteWord: { entry in
                        deleteWord(entry)
                    }
                )

                Rectangle()
                    .fill(isTranslucent ? Color(white: 0.0, opacity: 0.10) : MonochromeTheme.splitDivider)
                    .frame(width: 1)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    rightToolbar
                    Rectangle()
                        .fill(isTranslucent ? Color(white: 0.0, opacity: 0.08) : MonochromeTheme.toolbarDivider)
                        .frame(height: 1)

                    WordDetailView(
                        entry: selectedEntry,
                        isEditing: isEditing,
                        isTranslucent: isTranslucent,
                        baseFontSize: CGFloat(baseFontSize),
                        titleFocusRequestID: editorTitleFocusID,
                        bodyFocusRequestID: editorBodyFocusID,
                        onCommitChanges: {
                            try? modelContext.save()
                        }
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    (isTranslucent ? Color(white: 1.0, opacity: 0.32) : MonochromeTheme.contentBackground)
                        .ignoresSafeArea()
                )
            }
            .background {
                if isTranslucent {
                    FrostedGlassView(material: .hudWindow)
                        .ignoresSafeArea()
                }
            }
        }
        .ignoresSafeArea(.container, edges: .top)
        .overlay {
            if isTranslucent && !isWindowFullScreen {
                RoundedRectangle(cornerRadius: MonochromeTheme.windowCornerRadius, style: .circular)
                    .strokeBorder(MonochromeTheme.translucentWindowInnerRim, lineWidth: 1.0)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
        .background(
            MonochromeWindowConfigurator(
                isTranslucent: isTranslucent,
                onFullScreenChange: { fullScreen in
                    isWindowFullScreen = fullScreen
                }
            )
        )
        .background(
            Button("") {
                increaseFontSize()
            }
            .keyboardShortcut("=", modifiers: .command)
            .opacity(0)
            .allowsHitTesting(false)
        )
        .preferredColorScheme(.light)
        .tint(MonochromeTheme.primaryText)
        .onAppear {
            bindCommands()
            ensureInitialSelection()
        }
        .onChange(of: allEntries.count) { _, _ in
            ensureInitialSelection()
        }
        .onChange(of: searchQuery) { _, newQuery in
            let trimmed = newQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            let matches = displayedEntries
            if let firstMatch = matches.first,
               !matches.contains(where: { $0.id == selectedWordID }) {
                selectWord(firstMatch.id, recordInHistory: false, exitEditing: true)
            }
        }
        .onKeyPress(.upArrow) {
            guard !isEditing, !isAddingWord, !isTextInputFirstResponder() else {
                return .ignored
            }
            moveSelection(delta: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            guard !isEditing, !isAddingWord, !isTextInputFirstResponder() else {
                return .ignored
            }
            moveSelection(delta: 1)
            return .handled
        }
    }

    // MARK: - Top Right Unified Toolbar

    private var rightToolbar: some View {
        HStack(spacing: 0) {
            // `<` `>` History navigation
            HStack(spacing: 2) {
                Button(action: navigateBack) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(EmbeddedTextButtonStyle(horizontalPadding: 7, verticalPadding: 5))
                .disabled(!history.canGoBack)
                .focusEffectDisabled()

                Button(action: navigateForward) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .medium))
                }
                .buttonStyle(EmbeddedTextButtonStyle(horizontalPadding: 7, verticalPadding: 5))
                .disabled(!history.canGoForward)
                .focusEffectDisabled()
            }
            .fixedSize()
            .padding(.leading, 12)

            // Title & Word/Match Count
            VStack(alignment: .leading, spacing: 1) {
                Text("Lexis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MonochromeTheme.primaryText)
                    .lineLimit(1)
                Text(subtitleText)
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(MonochromeTheme.secondaryText)
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.leading, 12)

            Spacer(minLength: 12)

            // Action Controls (`Edit` vs `Delete` + `Done`), `A` `A`, and `Search`
            HStack(spacing: 10) {
                if let current = selectedEntry {
                    HStack(spacing: 4) {
                        if isEditing {
                            Button {
                                deleteWord(current)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 14, weight: .regular))
                                    .frame(width: 16, height: 16)
                            }
                            .buttonStyle(EmbeddedTextButtonStyle(horizontalPadding: 7, verticalPadding: 5))
                            .focusEffectDisabled()
                            .accessibilityLabel("Delete")
                        } else {
                            Color.clear
                                .frame(width: 30, height: 26)
                                .allowsHitTesting(false)
                        }

                        Button {
                            if isEditing {
                                finishEditing()
                            } else {
                                startEditing(focusBody: true)
                            }
                        } label: {
                            Image(systemName: isEditing ? "checkmark" : "pencil")
                                .font(.system(size: 14.5, weight: .regular))
                                .frame(width: 16, height: 16)
                        }
                        .buttonStyle(EmbeddedTextButtonStyle(horizontalPadding: 7, verticalPadding: 5))
                        .focusEffectDisabled()
                        .accessibilityLabel(isEditing ? "Done" : "Edit")
                    }
                    .fixedSize()
                }

                // `A` `A` Font Scaling
                HStack(spacing: 2) {
                    Button(action: decreaseFontSize) {
                        Text("A")
                            .font(.system(size: 12.5, weight: .regular))
                            .fixedSize()
                    }
                    .buttonStyle(EmbeddedTextButtonStyle(horizontalPadding: 6, verticalPadding: 4))
                    .disabled(baseFontSize <= MonochromeTheme.minFontSize)
                    .focusEffectDisabled()

                    Button(action: increaseFontSize) {
                        Text("A")
                            .font(.system(size: 17, weight: .regular))
                            .fixedSize()
                    }
                    .buttonStyle(EmbeddedTextButtonStyle(horizontalPadding: 6, verticalPadding: 3))
                    .disabled(baseFontSize >= MonochromeTheme.maxFontSize)
                    .focusEffectDisabled()
                }
                .fixedSize()

                searchBox
                    .padding(.leading, 4)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.trailing, 16)
        }
        .frame(height: MonochromeTheme.topBarHeight)
        .background(isTranslucent ? Color(white: 1.0, opacity: 0.14) : MonochromeTheme.toolbarBackground)
    }

    // MARK: - Zero-Focus-Shift Search Box

    private var searchBox: some View {
        HStack(spacing: 6) {
            Button {
                dismissAddWordInput()
                searchFocusID += 1
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MonochromeTheme.secondaryText)
                    .padding(.leading, 9)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            MonochromeSingleLineField(
                text: $searchQuery,
                font: NSFont.systemFont(ofSize: 13, weight: .regular),
                textColor: MonochromeTheme.nsPrimaryText,
                placeholder: "Search",
                focusRequestID: searchFocusID,
                usesArrowCursor: true,
                fieldIdentifier: Self.searchFieldIdentifier,
                onSubmit: {
                    if let currentID = selectedWordID,
                       displayedEntries.contains(where: { $0.id == currentID }) {
                        selectWord(currentID, recordInHistory: true, exitEditing: true)
                    } else if let first = displayedEntries.first {
                        selectWord(first.id, recordInHistory: true, exitEditing: true)
                    }
                },
                onEscape: {
                    if !searchQuery.isEmpty {
                        searchQuery = ""
                    } else {
                        NSApp.keyWindow?.makeFirstResponder(nil)
                    }
                },
                onMoveUp: {
                    moveSelection(delta: -1)
                },
                onMoveDown: {
                    moveSelection(delta: 1)
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                    searchFocusID += 1
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(MonochromeTheme.secondaryText)
                        .frame(maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(.trailing, 9)
        .frame(width: 196, height: 28)
        .background(
            RecessedInputCapsuleBackground(
                cornerRadius: 7,
                fillColor: isTranslucent ? Color(white: 0.0, opacity: 0.065) : MonochromeTheme.searchBackground,
                isTranslucent: isTranslucent
            )
        )
        .background(
            OutsideClickDismissMonitor(hitSlop: 0) { window in
                defocusSearchIfNeeded(in: window)
            }
        )
        .focusEffectDisabled()
    }

    // MARK: - Actions

    private func bindCommands() {
        commandController.openAddWordPopup = {
            openAddWordInput()
        }
        commandController.toggleEditing = {
            guard selectedEntry != nil else { return }
            dismissAddWordInput()
            if isEditing {
                finishEditing()
            } else {
                startEditing(focusBody: true)
            }
        }
        commandController.focusSearch = {
            dismissAddWordInput()
            searchFocusID += 1
        }
        commandController.increaseFontSize = {
            increaseFontSize()
        }
        commandController.decreaseFontSize = {
            decreaseFontSize()
        }
        commandController.navigateBack = {
            navigateBack()
        }
        commandController.navigateForward = {
            navigateForward()
        }
        commandController.selectPreviousWord = {
            moveSelection(delta: -1)
        }
        commandController.selectNextWord = {
            moveSelection(delta: 1)
        }
    }

    private func ensureInitialSelection() {
        if let selectedWordID, allEntries.contains(where: { $0.id == selectedWordID }) {
            return
        }
        if let first = displayedEntries.first ?? allEntries.first {
            selectWord(first.id, recordInHistory: true, exitEditing: false)
        } else {
            selectedWordID = nil
            isEditing = false
        }
    }

    private func selectWord(_ id: UUID, recordInHistory: Bool, exitEditing: Bool) {
        if exitEditing && selectedWordID != id {
            isEditing = false
        }
        selectedWordID = id
        if recordInHistory {
            history.record(id)
        }
    }

    private func moveSelection(delta: Int) {
        let list = displayedEntries
        guard !list.isEmpty else { return }
        if let currentID = selectedWordID,
           let currentIdx = list.firstIndex(where: { $0.id == currentID }) {
            let nextIdx = max(0, min(list.count - 1, currentIdx + delta))
            if nextIdx != currentIdx {
                selectWord(list[nextIdx].id, recordInHistory: true, exitEditing: true)
            }
        } else if let first = list.first {
            selectWord(first.id, recordInHistory: true, exitEditing: true)
        }
    }

    private func openAddWordInput() {
        if !isAddingWord {
            newWordDraft = ""
            isAddingWord = true
        }
        addInputFocusID += 1
    }

    private func dismissAddWordInput() {
        guard isAddingWord || !newWordDraft.isEmpty else { return }
        isAddingWord = false
        newWordDraft = ""
    }

    private func commitNewWord() {
        let trimmed = newWordDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            dismissAddWordInput()
            return
        }

        // Clear active search filter if it would hide the newly added word
        if !searchQuery.isEmpty,
           WordSearchRanker.tier(
               for: WordEntry.normalize(trimmed),
               normalizedQuery: WordEntry.normalize(searchQuery)
           ) == nil {
            searchQuery = ""
        }

        dismissAddWordInput()

        let normalized = WordEntry.normalize(trimmed)
        let targetEntry: WordEntry
        if let existing = allEntries.first(where: { $0.normalizedTerm == normalized }) {
            targetEntry = existing
        } else {
            let created = WordEntry(term: trimmed, noteMarkdown: "")
            modelContext.insert(created)
            try? modelContext.save()
            targetEntry = created
        }

        selectedWordID = targetEntry.id
        history.record(targetEntry.id)
        isEditing = true
        editorBodyFocusID += 1
    }

    private func startEditing(focusBody: Bool) {
        guard selectedEntry != nil else { return }
        isEditing = true
        if focusBody {
            editorBodyFocusID += 1
        }
    }

    private func finishEditing() {
        try? modelContext.save()
        isEditing = false
        NSApp.keyWindow?.makeFirstResponder(nil)
    }

    private func deleteWord(_ entry: WordEntry) {
        let visible = displayedEntries
        var fallbackID: UUID?
        if entry.id == selectedWordID,
           let idx = visible.firstIndex(where: { $0.id == entry.id }) {
            if idx + 1 < visible.count {
                fallbackID = visible[idx + 1].id
            } else if idx > 0 {
                fallbackID = visible[idx - 1].id
            }
        }

        let deletedID = entry.id
        history.remove(deletedID)
        modelContext.delete(entry)
        try? modelContext.save()

        if selectedWordID == deletedID {
            isEditing = false
            if let fallbackID {
                selectedWordID = fallbackID
                history.record(fallbackID)
            } else if let remaining = allEntries.first(where: { $0.id != deletedID }) {
                selectedWordID = remaining.id
                history.record(remaining.id)
            } else {
                selectedWordID = nil
            }
        }
    }

    private func navigateBack() {
        guard let prevID = history.goBack() else { return }
        if allEntries.contains(where: { $0.id == prevID }) {
            isEditing = false
            selectedWordID = prevID
        }
    }

    private func navigateForward() {
        guard let nextID = history.goForward() else { return }
        if allEntries.contains(where: { $0.id == nextID }) {
            isEditing = false
            selectedWordID = nextID
        }
    }

    private func increaseFontSize() {
        baseFontSize = min(MonochromeTheme.maxFontSize, baseFontSize + MonochromeTheme.fontSizeStep)
    }

    private func decreaseFontSize() {
        baseFontSize = max(MonochromeTheme.minFontSize, baseFontSize - MonochromeTheme.fontSizeStep)
    }

    private func isTextInputFirstResponder() -> Bool {
        guard let responder = NSApp.keyWindow?.firstResponder else { return false }
        return responder is NSTextView || responder is NSTextField
    }

    private func defocusSearchIfNeeded(in window: NSWindow) {
        guard let textView = window.firstResponder as? NSTextView,
              textView.identifier == Self.searchFieldIdentifier else {
            return
        }
        window.makeFirstResponder(nil)
        if textView.selectedRange().length > 0 {
            let end = textView.selectedRange().upperBound
            textView.setSelectedRange(NSRange(location: end, length: 0))
        }
    }
}
