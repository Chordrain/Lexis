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
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(
                    isTranslucent
                        ? MonochromeTheme.translucentSidebarCapsuleBackground
                        : MonochromeTheme.sidebarCapsuleBackground
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                    isTranslucent ? Color.white.opacity(0.22) : Color.black.opacity(0.04),
                    lineWidth: 0.5
                )
        )
        .background(
            OutsideClickDismissMonitor(onOutsideClick: onCancel)
        )
        .focusEffectDisabled()
    }
}

/// Non-consuming window-scoped click monitor that dismisses the top-bar add capsule
/// whenever the user clicks outside its bounds in the same window (preserving app-switch focus & single-click actions).
private struct OutsideClickDismissMonitor: NSViewRepresentable {
    var onOutsideClick: () -> Void

    func makeNSView(context: Context) -> MonitorNSView {
        let view = MonitorNSView()
        view.onOutsideClick = onOutsideClick
        return view
    }

    func updateNSView(_ nsView: MonitorNSView, context: Context) {
        nsView.onOutsideClick = onOutsideClick
    }

    final class MonitorNSView: NSView {
        var onOutsideClick: (() -> Void)?
        private var eventMonitor: Any?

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
            DispatchQueue.main.async { [weak self] in
                self?.installMonitorIfNeeded()
            }
        }

        private func installMonitorIfNeeded() {
            guard eventMonitor == nil, window != nil else { return }
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
                guard let self,
                      let hostWindow = self.window,
                      event.window === hostWindow else {
                    return event
                }
                let localPoint = self.convert(event.locationInWindow, from: nil)
                if !self.bounds.insetBy(dx: -2, dy: -2).contains(localPoint) {
                    self.onOutsideClick?()
                }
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
