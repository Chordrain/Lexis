import SwiftUI

/// Single-layer gray speech-bubble popup anchored directly under the sidebar's `+` button.
/// Zero inner input border, zero white background, zero placeholder text — only a blinking dark cursor.
struct AddWordPopoverView: View {
    @Binding var draftTerm: String
    var focusRequestID: Int
    var onCommit: () -> Void
    var onCancel: () -> Void

    static let popupWidth: CGFloat = 198
    static let arrowHeight: CGFloat = 8
    static let bodyHeight: CGFloat = 40

    var body: some View {
        ZStack(alignment: .top) {
            SingleLayerPopoverShape(
                cornerRadius: 10,
                arrowWidth: 14,
                arrowHeight: Self.arrowHeight,
                arrowCenterFromTrailing: 17
            )
            .fill(MonochromeTheme.popoverBackground)
            .overlay(
                SingleLayerPopoverShape(
                    cornerRadius: 10,
                    arrowWidth: 14,
                    arrowHeight: Self.arrowHeight,
                    arrowCenterFromTrailing: 17
                )
                .stroke(MonochromeTheme.popoverBorder, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 3)

            MonochromeSingleLineField(
                text: $draftTerm,
                font: NSFont.systemFont(ofSize: 15, weight: .regular),
                textColor: MonochromeTheme.nsPrimaryText,
                placeholder: "",
                focusRequestID: focusRequestID,
                onSubmit: onCommit,
                onEscape: onCancel
            )
            .padding(.horizontal, 13)
            .frame(width: Self.popupWidth, height: Self.bodyHeight)
            .padding(.top, Self.arrowHeight)
        }
        .frame(width: Self.popupWidth, height: Self.bodyHeight + Self.arrowHeight)
        .focusEffectDisabled()
    }
}

/// Speech-bubble shape with an upward pointer triangle on the top-trailing edge pointing to `+`.
private struct SingleLayerPopoverShape: Shape {
    let cornerRadius: CGFloat
    let arrowWidth: CGFloat
    let arrowHeight: CGFloat
    let arrowCenterFromTrailing: CGFloat

    func path(in rect: CGRect) -> Path {
        let bodyTop = rect.minY + arrowHeight
        let r = min(cornerRadius, (rect.height - arrowHeight) / 2)
        let arrowCenterX = max(
            rect.minX + r + arrowWidth / 2 + 2,
            min(rect.maxX - r - arrowWidth / 2 - 2, rect.maxX - arrowCenterFromTrailing)
        )
        let arrowLeftX = arrowCenterX - arrowWidth / 2
        let arrowRightX = arrowCenterX + arrowWidth / 2

        var path = Path()
        path.move(to: CGPoint(x: rect.minX + r, y: bodyTop))
        path.addLine(to: CGPoint(x: arrowLeftX, y: bodyTop))
        path.addLine(to: CGPoint(x: arrowCenterX, y: rect.minY))
        path.addLine(to: CGPoint(x: arrowRightX, y: bodyTop))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: bodyTop))

        path.addArc(
            center: CGPoint(x: rect.maxX - r, y: bodyTop + r),
            radius: r,
            startAngle: .degrees(-90),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        path.addArc(
            center: CGPoint(x: rect.maxX - r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(0),
            endAngle: .degrees(90),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addArc(
            center: CGPoint(x: rect.minX + r, y: rect.maxY - r),
            radius: r,
            startAngle: .degrees(90),
            endAngle: .degrees(180),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.minX, y: bodyTop + r))
        path.addArc(
            center: CGPoint(x: rect.minX + r, y: bodyTop + r),
            radius: r,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}
