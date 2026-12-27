import AppKit
import SwiftUI

/// Strictly monochrome Settings window (`Lexis -> Settings…`, `⌘,`) for choosing between A1 (default) and A2.
struct LexisSettingsView: View {
    @AppStorage(AppIconManager.storageKey) private var selectedIconRawValue: String = LexisAppIcon.defaultIcon.rawValue

    private var selectedIcon: LexisAppIcon {
        LexisAppIcon.resolve(selectedIconRawValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("App Icon")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MonochromeTheme.primaryText)

            HStack(spacing: 18) {
                ForEach(LexisAppIcon.allCases) { icon in
                    IconOptionCard(
                        icon: icon,
                        isSelected: selectedIcon == icon,
                        onSelect: {
                            selectedIconRawValue = icon.rawValue
                            AppIconManager.select(icon)
                        }
                    )
                }
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 24)
        .frame(width: 332)
        .background(MonochromeTheme.contentBackground)
        .background(SettingsWindowAquaConfigurator())
        .preferredColorScheme(.light)
        .tint(MonochromeTheme.primaryText)
    }
}

private struct IconOptionCard: View {
    let icon: LexisAppIcon
    let isSelected: Bool
    let onSelect: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 10) {
                Image(icon.assetName)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 84, height: 84)

                Text(icon.displayName)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? MonochromeTheme.primaryText : MonochromeTheme.secondaryText)
            }
            .frame(width: 128, height: 134)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(cardBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(borderColor, lineWidth: isSelected ? 1.5 : 1.0)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hovering in
            isHovered = hovering
        }
    }

    private var cardBackground: Color {
        if isSelected {
            return Color(white: 0.93)
        }
        if isHovered {
            return Color(white: 0.965)
        }
        return Color(white: 0.985)
    }

    private var borderColor: Color {
        if isSelected {
            return Color(white: 0.16)
        }
        if isHovered {
            return Color(white: 0.76)
        }
        return Color(white: 0.88)
    }
}

private struct SettingsWindowAquaConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = ObserverView()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ObserverView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.appearance = NSAppearance(named: .aqua)
            window?.backgroundColor = NSColor(white: 1.0, alpha: 1.0)
        }
    }
}
