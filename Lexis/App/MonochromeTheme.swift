import AppKit
import SwiftUI

/// Strictly monochrome palette (R = G = B across every color) and shared typography/button styles.
enum MonochromeTheme {
    // MARK: - Backgrounds & Borders (Strictly R = G = B)
    static let contentBackground = Color(white: 1.0)
    static let toolbarBackground = Color(white: 0.985)
    static let sidebarBackground = Color(white: 0.91)
    static let sidebarSelectedRow = Color(white: 0.784)   // #C8C8C8 - sole persistent selection fill
    static let sidebarHoverRow = Color(white: 0.865)
    static let splitDivider = Color(white: 0.83)
    static let toolbarDivider = Color(white: 0.88)

    static let popoverBackground = Color(white: 0.855)    // #DADADA - legacy popup token
    static let popoverBorder = Color(white: 0.75)
    static let searchBackground = Color(white: 0.918)     // #EAEAEA - invariant on focus/input
    static let sidebarCapsuleBackground = Color(white: 0.843) // #D7D7D7 - matches search delta on 0.91 sidebar
    static let translucentSidebarCapsuleBackground = Color(white: 0.0, opacity: 0.075)
    static let translucentWindowInnerRim = Color(white: 1.0, opacity: 0.45)
    static let windowCornerRadius: CGFloat = 12.0

    // MARK: - Typography Colors (Strictly R = G = B)
    static let primaryText = Color(white: 0.08)
    static let bodyText = Color(white: 0.12)
    static let secondaryText = Color(white: 0.45)
    static let placeholderText = Color(white: 0.53)
    static let disabledText = Color(white: 0.70)
    static let linkUnderline = Color(white: 0.25)

    // MARK: - Transient Interaction Feedback
    static let buttonHoverBackground = Color(white: 0.0, opacity: 0.055)
    static let buttonPressedBackground = Color(white: 0.0, opacity: 0.11)

    // MARK: - AppKit Counterparts for Text Views (Cursor, Highlight & Live Markdown)
    static let nsPrimaryText = NSColor(white: 0.08, alpha: 1.0)
    static let nsBodyText = NSColor(white: 0.12, alpha: 1.0)
    static let nsItalicText = NSColor(white: 0.18, alpha: 1.0)
    static let nsHeading2Text = NSColor(white: 0.502, alpha: 1.0)
    static let nsListMarker = NSColor(white: 0.36, alpha: 1.0)
    static let nsLinkUnderline = NSColor(white: 0.25, alpha: 1.0)
    static let nsLinkURL = NSColor(white: 0.46, alpha: 1.0)
    static let nsSyntaxMarker = NSColor(white: 0.55, alpha: 1.0)
    static let nsInsertionPoint = NSColor(white: 0.10, alpha: 1.0)
    static let nsSelectedTextBackground = NSColor(white: 0.82, alpha: 1.0)

    // MARK: - Font Scaling Constants
    static let defaultFontSize: Double = 15.0
    static let minFontSize: Double = 12.0
    static let maxFontSize: Double = 24.0
    static let fontSizeStep: Double = 1.0

    // MARK: - Shared Layout Metrics (Zero-Jump Reading <-> Editing)
    static let sidebarWidth: CGFloat = 232
    static let topBarHeight: CGFloat = 52
    static let detailHorizontalPadding: CGFloat = 48
    static let detailTopPadding: CGFloat = 36
    static let detailBottomPadding: CGFloat = 48
    static let titleToBodySpacing: CGFloat = 22

    static func titleFontSize(for baseSize: CGFloat) -> CGFloat {
        round(baseSize * 2.25)
    }

    static func bodyLineSpacing(for baseSize: CGFloat) -> CGFloat {
        round(baseSize * 0.40)
    }

    static func titleNSFont(for baseSize: CGFloat) -> NSFont {
        let size = titleFontSize(for: baseSize)
        let baseDescriptor = NSFont.systemFont(ofSize: size, weight: .bold).fontDescriptor
        if let serifDescriptor = baseDescriptor.withDesign(.serif),
           let font = NSFont(descriptor: serifDescriptor, size: size) {
            return font
        }
        return NSFont.systemFont(ofSize: size, weight: .bold)
    }

    static func bodyNSFont(for baseSize: CGFloat) -> NSFont {
        NSFont.systemFont(ofSize: baseSize, weight: .regular)
    }

    static func heading1FontSize(for baseSize: CGFloat) -> CGFloat {
        round(baseSize * 1.45)
    }

    static func heading2FontSize(for baseSize: CGFloat) -> CGFloat {
        round(baseSize * 1.05)
    }

    static func headingLineSpacing(for baseSize: CGFloat) -> CGFloat {
        round(baseSize * 0.25)
    }

    static func markdownNSFont(
        size: CGFloat,
        weight: NSFont.Weight,
        isItalic: Bool
    ) -> NSFont {
        let baseFont = NSFont.systemFont(ofSize: size, weight: weight)
        guard isItalic else { return baseFont }
        let baseDesc = baseFont.fontDescriptor
        let serifFont: NSFont
        if let serifDesc = baseDesc.withDesign(.serif),
           let candidate = NSFont(descriptor: serifDesc, size: size) {
            serifFont = candidate
        } else {
            serifFont = baseFont
        }
        return NSFontManager.shared.convert(serifFont, toHaveTrait: .italicFontMask)
    }
}

/// Crescent shape representing only the `0.5pt` upward-facing bottom outer lip below a rounded rectangle,
/// avoiding any white bleed behind translucent dark capsule fills.
private struct BottomOuterLipShape: Shape {
    let cornerRadius: CGFloat
    var offsetY: CGFloat = 0.5

    func path(in rect: CGRect) -> Path {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let base = shape.path(in: rect).cgPath
        let shifted = shape.path(in: rect.offsetBy(dx: 0, dy: offsetY)).cgPath
        return Path(shifted.subtracting(base))
    }
}

/// Shared recessed groove background for top-bar input capsules (Add-Word capsule & Search box),
/// combining a `0.5pt` top inner shade with a `0.5pt` bottom outer specular lip for subtle physical depth.
struct RecessedInputCapsuleBackground: View {
    var cornerRadius: CGFloat = 7
    var fillColor: Color
    var isTranslucent: Bool

    var body: some View {
        ZStack {
            BottomOuterLipShape(cornerRadius: cornerRadius, offsetY: 0.5)
                .fill(Color(white: 1.0, opacity: isTranslucent ? 0.32 : 0.65))

            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    fillColor.shadow(
                        .inner(
                            color: Color(white: 0.0, opacity: isTranslucent ? 0.065 : 0.05),
                            radius: 0.75,
                            x: 0,
                            y: 0.5
                        )
                    )
                )
        }
        .allowsHitTesting(false)
    }
}

/// Borderless embedded text/symbol button style with zero persistent background or shadow.
/// Only shows a lightweight transient gray wash while hovered or actively pressed.
struct EmbeddedTextButtonStyle: ButtonStyle {
    var horizontalPadding: CGFloat = 6
    var verticalPadding: CGFloat = 4
    var cornerRadius: CGFloat = 5

    func makeBody(configuration: Configuration) -> some View {
        EmbeddedButtonBody(
            configuration: configuration,
            horizontalPadding: horizontalPadding,
            verticalPadding: verticalPadding,
            cornerRadius: cornerRadius
        )
    }

    private struct EmbeddedButtonBody: View {
        let configuration: Configuration
        let horizontalPadding: CGFloat
        let verticalPadding: CGFloat
        let cornerRadius: CGFloat

        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .foregroundStyle(isEnabled ? MonochromeTheme.primaryText : MonochromeTheme.disabledText)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(backgroundColor)
                )
                .contentShape(Rectangle())
                .onHover { hovering in
                    isHovered = hovering
                }
        }

        private var backgroundColor: Color {
            guard isEnabled else { return .clear }
            if configuration.isPressed {
                return MonochromeTheme.buttonPressedBackground
            }
            if isHovered {
                return MonochromeTheme.buttonHoverBackground
            }
            return .clear
        }
    }
}

/// AppKit-backed behind-window frosted glass view (`NSVisualEffectView`) for translucent mode.
struct FrostedGlassView: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.appearance = NSAppearance(named: .aqua)
        view.material = material
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.appearance = NSAppearance(named: .aqua)
        nsView.material = material
        nsView.blendingMode = .behindWindow
        nsView.state = .active
    }
}

/// Configures the hosting NSWindow to remain strictly Aqua (light monochrome) with a unified hidden titlebar.
struct MonochromeWindowConfigurator: NSViewRepresentable {
    var isTranslucent: Bool = true
    var onFullScreenChange: ((Bool) -> Void)? = nil

    func makeNSView(context: Context) -> NSView {
        let view = WindowObserverView()
        view.isTranslucent = isTranslucent
        view.onFullScreenChange = onFullScreenChange
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let observerView = nsView as? WindowObserverView else { return }
        observerView.onFullScreenChange = onFullScreenChange
        if observerView.isTranslucent != isTranslucent {
            observerView.isTranslucent = isTranslucent
            observerView.applyTranslucency()
        }
    }

    private final class WindowObserverView: NSView {
        var isTranslucent: Bool = true
        var onFullScreenChange: ((Bool) -> Void)?
        private var lastReportedFullScreen: Bool?

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if let oldWindow = window {
                NotificationCenter.default.removeObserver(self, name: nil, object: oldWindow)
            }
            super.viewWillMove(toWindow: newWindow)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            configureWindow(window)

            let notifications: [Notification.Name] = [
                NSWindow.didResizeNotification,
                NSWindow.didEndLiveResizeNotification,
                NSWindow.didBecomeKeyNotification,
                NSWindow.didEnterFullScreenNotification,
                NSWindow.didExitFullScreenNotification
            ]
            for name in notifications {
                NotificationCenter.default.addObserver(
                    self,
                    selector: #selector(handleWindowChange(_:)),
                    name: name,
                    object: window
                )
            }

            DispatchQueue.main.async { [weak self, weak window] in
                guard let self, let window else { return }
                self.layoutTrafficLights(in: window)
            }
        }

        @objc private func handleWindowChange(_ notification: Notification) {
            if let window {
                reportFullScreenIfNeeded(for: window)
                layoutTrafficLights(in: window)
            }
        }

        override func layout() {
            super.layout()
            if let window {
                layoutTrafficLights(in: window)
            }
        }

        func applyTranslucency() {
            guard let window else { return }
            window.isOpaque = !isTranslucent
            window.backgroundColor = isTranslucent ? .clear : NSColor(white: 1.0, alpha: 1.0)
            window.invalidateShadow()
        }

        private func configureWindow(_ window: NSWindow) {
            window.appearance = NSAppearance(named: .aqua)
            window.isOpaque = !isTranslucent
            window.backgroundColor = isTranslucent ? .clear : NSColor(white: 1.0, alpha: 1.0)
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask.insert(.fullSizeContentView)
            window.isMovableByWindowBackground = false
            reportFullScreenIfNeeded(for: window)
            layoutTrafficLights(in: window)
        }

        private func reportFullScreenIfNeeded(for window: NSWindow) {
            let fullScreen = window.styleMask.contains(.fullScreen)
            guard lastReportedFullScreen != fullScreen else { return }
            lastReportedFullScreen = fullScreen
            DispatchQueue.main.async { [weak self] in
                self?.onFullScreenChange?(fullScreen)
            }
        }

        private func layoutTrafficLights(in window: NSWindow) {
            guard !window.styleMask.contains(.fullScreen),
                  let closeButton = window.standardWindowButton(.closeButton),
                  let miniButton = window.standardWindowButton(.miniaturizeButton),
                  let zoomButton = window.standardWindowButton(.zoomButton),
                  let titlebarView = closeButton.superview,
                  let containerView = titlebarView.superview,
                  let themeFrame = containerView.superview else {
                return
            }

            let barHeight = MonochromeTheme.topBarHeight
            let targetContainerFrame = NSRect(
                x: 0,
                y: themeFrame.bounds.height - barHeight,
                width: themeFrame.bounds.width,
                height: barHeight
            )
            if containerView.frame != targetContainerFrame {
                containerView.frame = targetContainerFrame
            }
            if titlebarView.frame != containerView.bounds {
                titlebarView.frame = containerView.bounds
            }

            let buttonY = floor((barHeight - closeButton.frame.height) / 2.0)
            closeButton.setFrameOrigin(NSPoint(x: 18, y: buttonY))
            miniButton.setFrameOrigin(NSPoint(x: 38, y: buttonY))
            zoomButton.setFrameOrigin(NSPoint(x: 58, y: buttonY))
        }
    }
}
