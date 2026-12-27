import SwiftUI

/// Left monochrome word list with the top-right `+` button (which morphs in place into a top-bar capsule)
/// and single-layer gray selection row.
struct WordSidebarView: View {
    let entries: [WordEntry]
    let selectedWordID: UUID?
    let isTranslucent: Bool
    let isAddingWord: Bool
    @Binding var newWordDraft: String
    let addWordFocusID: Int
    let onSelectWord: (WordEntry) -> Void
    let onTapAddButton: () -> Void
    let onFocusAddInput: () -> Void
    let onCommitNewWord: () -> Void
    let onCancelAddWord: () -> Void
    let onRenameWord: (WordEntry) -> Void
    let onDeleteWord: (WordEntry) -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Top header aligned with macOS window traffic lights on the left and `+` / morphing capsule on the right
            HStack(spacing: 0) {
                Spacer(minLength: 78)

                ZStack(alignment: .trailing) {
                    if isAddingWord {
                        AddWordTopBarCapsule(
                            draftTerm: $newWordDraft,
                            isTranslucent: isTranslucent,
                            focusRequestID: addWordFocusID,
                            onRequestFocus: onFocusAddInput,
                            onCommit: onCommitNewWord,
                            onCancel: onCancelAddWord
                        )
                        .transition(
                            .asymmetric(
                                insertion: .scale(scale: 0.82, anchor: .trailing).combined(with: .opacity),
                                removal: .scale(scale: 0.86, anchor: .trailing).combined(with: .opacity)
                            )
                        )
                    } else {
                        Button(action: onTapAddButton) {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .regular))
                        }
                        .buttonStyle(EmbeddedTextButtonStyle(horizontalPadding: 7, verticalPadding: 5))
                        .focusEffectDisabled()
                        .padding(.trailing, 2)
                        .transition(.opacity)
                    }
                }
                .animation(.spring(response: 0.22, dampingFraction: 0.88), value: isAddingWord)
                .padding(.trailing, 10)
            }
            .frame(height: MonochromeTheme.topBarHeight)

            // Word list
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(entries, id: \.id) { entry in
                            SidebarWordRow(
                                term: entry.term,
                                isSelected: entry.id == selectedWordID,
                                isTranslucent: isTranslucent,
                                onSelect: { onSelectWord(entry) },
                                onRename: { onRenameWord(entry) },
                                onDelete: { onDeleteWord(entry) }
                            )
                            .id(entry.id)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                }
                .onChange(of: selectedWordID) { _, newID in
                    guard let newID else { return }
                    withAnimation(.easeInOut(duration: 0.14)) {
                        proxy.scrollTo(newID, anchor: nil)
                    }
                }
            }
        }
        .frame(width: MonochromeTheme.sidebarWidth)
        .background(
            (isTranslucent ? Color(white: 0.76, opacity: 0.18) : MonochromeTheme.sidebarBackground)
                .ignoresSafeArea()
        )
    }
}

private struct SidebarWordRow: View {
    let term: String
    let isSelected: Bool
    let isTranslucent: Bool
    let onSelect: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 0) {
                Text(term)
                    .font(.system(size: 13.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(MonochromeTheme.primaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(rowBackground)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hovering in
            isHovered = hovering
        }
        .contextMenu {
            Button("Rename", action: onRename)
            Button("Delete", action: onDelete)
        }
    }

    private var rowBackground: Color {
        if isSelected {
            return isTranslucent ? Color(white: 0.0, opacity: 0.13) : MonochromeTheme.sidebarSelectedRow
        }
        if isHovered {
            return isTranslucent ? Color(white: 0.0, opacity: 0.055) : MonochromeTheme.sidebarHoverRow
        }
        return .clear
    }
}
