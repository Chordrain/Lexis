import AppKit
import SwiftUI

/// Top-bar morphing capsule input that expands leftward in place from the sidebar's `+` button,
/// visually mirroring the right toolbar's `Search` capsule in height, corner radius, and translucent tint.
struct AddWordTopBarCapsule: View {
    @Binding var draftTerm: String
    var isTranslucent: Bool
    var focusRequestID: Int
    var onRequestFocus: () -> Void
    var onCommit: () -> Void
    var onCancel: () -> Void

    static let capsuleWidth: CGFloat = 142
    static let capsuleHeight: CGFloat = 28

    @State private var isCloseHovered = false

    var body: some View {
        HStack(spacing: 5) {
            Button(action: onRequestFocus) {
                Image(systemName: "plus")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(MonochromeTheme.secondaryText)
                    .padding(.leading, 9)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .accessibilityHidden(true)

            MonochromeSingleLineField(
                text: $draftTerm,
                font: NSFont.systemFont(ofSize: 13, weight: .regular),
                textColor: MonochromeTheme.nsPrimaryText,
                placeholder: "",
                focusRequestID: focusRequestID,
                onSubmit: onCommit,
                onEscape: onCancel
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button(action: onCancel) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(
                        isCloseHovered
                            ? MonochromeTheme.primaryText.opacity(0.68)
                            : MonochromeTheme.secondaryText.opacity(0.82)
                    )
                    .padding(.trailing, 8)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .onHover { hovering in
                isCloseHovered = hovering
            }
            .accessibilityLabel("Cancel")
        }
        .frame(width: Self.capsuleWidth, height: Self.capsuleHeight)
        .background(
            RecessedInputCapsuleBackground(
                cornerRadius: 7,
                fillColor: isTranslucent
                    ? MonochromeTheme.translucentSidebarCapsuleBackground
                    : MonochromeTheme.sidebarCapsuleBackground,
                isTranslucent: isTranslucent
            )
        )
        .background(
            OutsideClickDismissMonitor(onOutsideClick: onCancel)
        )
        .focusEffectDisabled()
    }
}

/// Non-consuming window-scoped click monitor that notifies whenever the user clicks outside
/// the view's bounds in the same window (preserving app-switch focus & single-click actions).
struct OutsideClickDismissMonitor: NSViewRepresentable {
    var hitSlop: CGFloat = 2
    var onOutsideClickInWindow: (NSWindow) -> Void

    init(hitSlop: CGFloat = 2, onOutsideClick: @escaping () -> Void) {
        self.hitSlop = hitSlop
        self.onOutsideClickInWindow = { _ in onOutsideClick() }
    }

    init(hitSlop: CGFloat = 2, onOutsideClickInWindow: @escaping (NSWindow) -> Void) {
        self.hitSlop = hitSlop
        self.onOutsideClickInWindow = onOutsideClickInWindow
    }

    func makeNSView(context: Context) -> MonitorNSView {
        let view = MonitorNSView()
        view.hitSlop = hitSlop
        view.onOutsideClickInWindow = onOutsideClickInWindow
        return view
    }

    func updateNSView(_ nsView: MonitorNSView, context: Context) {
        nsView.hitSlop = hitSlop
        nsView.onOutsideClickInWindow = onOutsideClickInWindow
    }

    final class MonitorNSView: NSView {
        var hitSlop: CGFloat = 2
        var onOutsideClickInWindow: ((NSWindow) -> Void)?
        nonisolated(unsafe) private var eventMonitor: Any?

        deinit {
            if let eventMonitor {
                NSEvent.removeMonitor(eventMonitor)
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            nil
        }

        override func viewWillMove(toWindow newWindow: NSWindow?) {
            if newWindow == nil {
                teardownMonitor()
            }
            super.viewWillMove(toWindow: newWindow)
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window == nil {
                teardownMonitor()
                return
            }
            installMonitorIfNeeded()
        }

        @discardableResult
        func handleWindowMouseDown(locationInWindow: NSPoint, in eventWindow: NSWindow?) -> Bool {
            guard let hostWindow = window,
                  eventWindow === hostWindow else {
                return false
            }
            let localPoint = convert(locationInWindow, from: nil)
            let activeBounds = hitSlop == 0 ? bounds : bounds.insetBy(dx: -hitSlop, dy: -hitSlop)
            if !activeBounds.contains(localPoint) {
                onOutsideClickInWindow?(hostWindow)
                return true
            }
            return false
        }

        private func installMonitorIfNeeded() {
            guard eventMonitor == nil, window != nil else { return }
            eventMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
            ) { [weak self] event in
                self?.handleWindowMouseDown(locationInWindow: event.locationInWindow, in: event.window)
                return event
            }
        }

        private func teardownMonitor() {
            if let eventMonitor {
                NSEvent.removeMonitor(eventMonitor)
                self.eventMonitor = nil
            }
        }
    }
}
