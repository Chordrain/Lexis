import AppKit
import Foundation

enum LexisAppIcon: String, CaseIterable, Identifiable, Sendable {
    case a1 = "a1"
    case a2 = "a2"

    static let defaultIcon: LexisAppIcon = .a1

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .a1: return "Graphite"
        case .a2: return "Porcelain"
        }
    }

    var assetName: String {
        switch self {
        case .a1: return "IconA1"
        case .a2: return "IconA2"
        }
    }

    static func resolve(_ rawValue: String?) -> LexisAppIcon {
        guard let rawValue, let icon = LexisAppIcon(rawValue: rawValue) else {
            return .defaultIcon
        }
        return icon
    }
}

@MainActor
enum AppIconManager {
    static let storageKey = "selectedAppIcon"

    static func currentChoice(defaults: UserDefaults = .standard) -> LexisAppIcon {
        LexisAppIcon.resolve(defaults.string(forKey: storageKey))
    }

    static func applyStoredIconOnLaunch() {
        let choice = currentChoice()
        applyLiveDockIcon(for: choice)
    }

    static func select(_ choice: LexisAppIcon, defaults: UserDefaults = .standard) {
        defaults.set(choice.rawValue, forKey: storageKey)
        applyLiveDockIcon(for: choice)
        persistBundleFinderIcon(for: choice)
    }

    private static func applyLiveDockIcon(for choice: LexisAppIcon) {
        guard let app = NSApp else { return }
        switch choice {
        case .a1:
            app.applicationIconImage = nil
        case .a2:
            if let image = iconImage(for: .a2) {
                app.applicationIconImage = image
            }
        }
    }

    private static func persistBundleFinderIcon(for choice: LexisAppIcon) {
        let bundlePath = Bundle.main.bundlePath
        guard bundlePath.hasSuffix(".app") else { return }

        switch choice {
        case .a1:
            NSWorkspace.shared.setIcon(nil, forFile: bundlePath, options: [])
        case .a2:
            if let image = iconImage(for: .a2) {
                NSWorkspace.shared.setIcon(image, forFile: bundlePath, options: [])
            }
        }
        NSWorkspace.shared.noteFileSystemChanged(bundlePath)
    }

    private static func iconImage(for choice: LexisAppIcon) -> NSImage? {
        guard let original = NSImage(named: choice.assetName),
              let copy = original.copy() as? NSImage else {
            return nil
        }
        copy.size = NSSize(width: 512, height: 512)
        return copy
    }
}
