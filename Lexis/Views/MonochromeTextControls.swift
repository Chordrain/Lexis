import AppKit
import SwiftUI

// MARK: - Single-Line Monochrome Text Field (Zero Focus Ring, Monochrome Cursor & Highlight)

struct MonochromeSingleLineField: NSViewRepresentable {
    @Binding var text: String
    var font: NSFont
    var textColor: NSColor = MonochromeTheme.nsPrimaryText
    var placeholder: String = ""
    var placeholderColor: NSColor = NSColor(white: 0.53, alpha: 1.0)
    var focusRequestID: Int = 0
    var usesArrowCursor: Bool = false
    var fieldIdentifier: NSUserInterfaceItemIdentifier? = nil
    var onSubmit: (() -> Void)? = nil
    var onEscape: (() -> Void)? = nil
    var onTab: (() -> Void)? = nil
    var onMoveUp: (() -> Void)? = nil
    var onMoveDown: (() -> Void)? = nil

    static func lineHeight(for font: NSFont) -> CGFloat {
        ceil(font.ascender - font.descender + max(0, font.leading))
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> SingleLineContainerView {
        let container = SingleLineContainerView(font: font)
        context.coordinator.containerView = container
        container.textView.delegate = context.coordinator
        bindCallbacks(to: container, coordinator: context.coordinator)

        context.coordinator.isUpdatingProgrammatically = true
        container.usesArrowCursor = usesArrowCursor
        container.textView.identifier = fieldIdentifier
        container.updateConfiguration(
            text: text,
            font: font,
            textColor: textColor,
            placeholder: placeholder,
            placeholderColor: placeholderColor
        )
        context.coordinator.isUpdatingProgrammatically = false

        if focusRequestID > 0 {
            context.coordinator.lastFocusRequestID = focusRequestID
            container.requestFocus()
        }
        return container
    }

    func updateNSView(_ nsView: SingleLineContainerView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.containerView = nsView
        bindCallbacks(to: nsView, coordinator: context.coordinator)

        context.coordinator.isUpdatingProgrammatically = true
        nsView.usesArrowCursor = usesArrowCursor
        nsView.textView.identifier = fieldIdentifier
        nsView.updateConfiguration(
            text: text,
            font: font,
            textColor: textColor,
            placeholder: placeholder,
            placeholderColor: placeholderColor
        )
        context.coordinator.isUpdatingProgrammatically = false

        if focusRequestID != context.coordinator.lastFocusRequestID {
            context.coordinator.lastFocusRequestID = focusRequestID
            if focusRequestID > 0 {
                nsView.requestFocus()
            }
        }
    }

    private func bindCallbacks(to container: SingleLineContainerView, coordinator: Coordinator) {
        container.onSubmit = { coordinator.parent.onSubmit?() }
        container.onEscape = { coordinator.parent.onEscape?() }
        container.onTab = { coordinator.parent.onTab?() }
        container.onMoveUp = { coordinator.parent.onMoveUp?() }
        container.onMoveDown = { coordinator.parent.onMoveDown?() }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MonochromeSingleLineField
        weak var containerView: SingleLineContainerView?
        var lastFocusRequestID: Int = 0
        var isUpdatingProgrammatically = false

        init(parent: MonochromeSingleLineField) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isUpdatingProgrammatically,
                  let textView = notification.object as? NSTextView else {
                return
            }
            let raw = textView.string
            let sanitized = raw
                .replacingOccurrences(of: "\r\n", with: " ")
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "\r", with: " ")

            if sanitized != raw, !textView.hasMarkedText() {
                let previousSelection = textView.selectedRange()
                isUpdatingProgrammatically = true
                textView.string = sanitized
                let clampedLocation = min(previousSelection.location, (sanitized as NSString).length)
                textView.setSelectedRange(NSRange(location: clampedLocation, length: 0))
                isUpdatingProgrammatically = false
            }

            containerView?.syncTextLayout()
            containerView?.refreshPlaceholderVisibility()

            if parent.text != sanitized {
                parent.text = sanitized
            }
        }
    }
}

private final class SingleLineClipView: NSClipView {
    override var mouseDownCanMoveWindow: Bool { false }

    override func resetCursorRects() {
        if let documentCursor {
            addCursorRect(bounds, cursor: documentCursor)
        } else {
            super.resetCursorRects()
        }
    }

    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var constrained = super.constrainBoundsRect(proposedBounds)
        constrained.origin.y = 0
        return constrained
    }
}

private final class SingleLineScrollView: NSScrollView {
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        if let documentCursor {
            addCursorRect(bounds, cursor: documentCursor)
        } else {
            super.resetCursorRects()
        }
    }

    override func scrollWheel(with event: NSEvent) {
        if abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY), abs(event.scrollingDeltaX) > 0 {
            super.scrollWheel(with: event)
        } else {
            nextResponder?.scrollWheel(with: event)
        }
    }
}

final class SingleLineContainerView: NSView {
    static let horizontalCursorBleed: CGFloat = 2.0

    let textView: SingleLineNSTextView
    private let scrollView = SingleLineScrollView()
    private let placeholderLabel = NSTextField(labelWithString: "")
    private var currentFont: NSFont
    private var lastAppliedFont: NSFont?
    private var lastAppliedTextColor: NSColor?

    var usesArrowCursor: Bool = false {
        didSet {
            let cursor: NSCursor? = usesArrowCursor ? .arrow : nil
            scrollView.documentCursor = cursor
            scrollView.contentView.documentCursor = cursor
            textView.usesArrowCursor = usesArrowCursor
            if oldValue != usesArrowCursor {
                window?.invalidateCursorRects(for: self)
                window?.invalidateCursorRects(for: scrollView)
                window?.invalidateCursorRects(for: scrollView.contentView)
                window?.invalidateCursorRects(for: textView)
            }
        }
    }

    var onSubmit: (() -> Void)? {
        didSet { textView.onSubmit = onSubmit }
    }
    var onEscape: (() -> Void)? {
        didSet { textView.onEscape = onEscape }
    }
    var onTab: (() -> Void)? {
        didSet { textView.onTab = onTab }
    }
    var onMoveUp: (() -> Void)? {
        didSet { textView.onMoveUp = onMoveUp }
    }
    var onMoveDown: (() -> Void)? {
        didSet { textView.onMoveDown = onMoveDown }
    }

    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init(font: NSFont) {
        self.currentFont = font
        let initialLineHeight = MonochromeSingleLineField.lineHeight(for: font)
        self.textView = SingleLineNSTextView(
            frame: NSRect(x: 0, y: 0, width: 120, height: initialLineHeight)
        )
        super.init(frame: .zero)
        clipsToBounds = false
        focusRingType = .none

        placeholderLabel.drawsBackground = false
        placeholderLabel.isBordered = false
        placeholderLabel.isEditable = false
        placeholderLabel.isSelectable = false
        placeholderLabel.lineBreakMode = .byTruncatingTail
        placeholderLabel.focusRingType = .none

        let clipView = SingleLineClipView()
        clipView.drawsBackground = false
        scrollView.contentView = clipView
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.hasHorizontalScroller = false
        scrollView.hasVerticalScroller = false
        scrollView.focusRingType = .none
        scrollView.documentView = textView

        addSubview(placeholderLabel)
        addSubview(scrollView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var intrinsicContentSize: NSSize {
        NSSize(
            width: NSView.noIntrinsicMetric,
            height: MonochromeSingleLineField.lineHeight(for: currentFont)
        )
    }

    override func layout() {
        super.layout()
        let bleed = Self.horizontalCursorBleed
        let lineH = MonochromeSingleLineField.lineHeight(for: currentFont)
        let yOffset = max(0, floor((bounds.height - lineH) / 2.0))
        let width = max(2, bounds.width)
        // Offset by `-bleed` while `lineFragmentPadding == bleed` so glyphs & placeholder still align at `x = 0`,
        // while the 2pt rounded cursor pill at column 0 (`x - 1 .. x + 1`) sits wholly inside `clipView.bounds`.
        let targetFrame = NSRect(x: -bleed, y: yOffset, width: width + bleed, height: lineH)

        scrollView.frame = targetFrame
        placeholderLabel.frame = targetFrame
        syncTextLayout()
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: usesArrowCursor ? .arrow : .iBeam)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, alphaValue > 0.01 else { return nil }
        let localPoint = superview != nil ? convert(point, from: superview) : point
        guard bounds.insetBy(dx: -Self.horizontalCursorBleed, dy: 0).contains(localPoint) else {
            return nil
        }
        if let hit = super.hitTest(point),
           hit === textView || hit.isDescendant(of: textView) {
            return hit
        }
        return textView
    }

    func syncTextLayout() {
        let lineH = MonochromeSingleLineField.lineHeight(for: currentFont)
        let minWidth = max(
            2 + Self.horizontalCursorBleed,
            scrollView.bounds.width > 0 ? scrollView.bounds.width : (bounds.width + Self.horizontalCursorBleed)
        )
        textView.targetCursorHeight = lineH
        textView.minSize = NSSize(width: minWidth, height: lineH)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: lineH)
        if textView.textContainer?.containerSize != NSSize(width: CGFloat.greatestFiniteMagnitude, height: lineH) {
            textView.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: lineH)
        }
        textView.sizeToFit()
        if textView.frame.width < minWidth || abs(textView.frame.height - lineH) > 0.5 {
            textView.setFrameSize(NSSize(width: max(minWidth, textView.frame.width), height: lineH))
        }
        if textView.string.isEmpty, scrollView.contentView.bounds.origin != .zero {
            scrollView.contentView.scroll(to: .zero)
            scrollView.reflectScrolledClipView(scrollView.contentView)
        }
        textView.normalizeInsertionIndicator()
    }

    func updateConfiguration(
        text: String,
        font: NSFont,
        textColor: NSColor,
        placeholder: String,
        placeholderColor: NSColor
    ) {
        let fontChanged = currentFont != font
        currentFont = font

        if lastAppliedFont != font || lastAppliedTextColor != textColor {
            lastAppliedFont = font
            lastAppliedTextColor = textColor
            textView.targetCursorHeight = MonochromeSingleLineField.lineHeight(for: font)
            textView.applyMonochromeStyle(font: font, textColor: textColor)
        }

        if !textView.hasMarkedText(), textView.string != text {
            textView.string = text
            syncTextLayout()
        }

        if placeholderLabel.stringValue != placeholder {
            placeholderLabel.stringValue = placeholder
        }
        if placeholderLabel.font != font {
            placeholderLabel.font = font
        }
        if placeholderLabel.textColor != placeholderColor {
            placeholderLabel.textColor = placeholderColor
        }
        refreshPlaceholderVisibility()

        if fontChanged {
            invalidateIntrinsicContentSize()
            needsLayout = true
            syncTextLayout()
        }
    }

    func refreshPlaceholderVisibility() {
        placeholderLabel.isHidden = !textView.string.isEmpty || placeholderLabel.stringValue.isEmpty
    }

    func requestFocus() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let window = self.window else { return }
            self.syncTextLayout()
            window.makeFirstResponder(self.textView)
            let length = (self.textView.string as NSString).length
            self.textView.setSelectedRange(NSRange(location: length, length: 0))
            self.textView.normalizeInsertionIndicator()
        }
    }
}

final class SingleLineNSTextView: NSTextView {
    var onSubmit: (() -> Void)?
    var onEscape: (() -> Void)?
    var onTab: (() -> Void)?
    var onMoveUp: (() -> Void)?
    var onMoveDown: (() -> Void)?

    var targetCursorHeight: CGFloat = 0
    var usesArrowCursor: Bool = false {
        didSet {
            if oldValue != usesArrowCursor {
                updateTrackingAreas()
                window?.invalidateCursorRects(for: self)
            }
        }
    }
    private var isNormalizingIndicator = false
    private var arrowCursorTrackingArea: NSTrackingArea?

    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override init(frame frameRect: NSRect) {
        let initialHeight = max(16, frameRect.height)
        let initialWidth = max(4, frameRect.width)
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(
            containerSize: NSSize(width: CGFloat.greatestFiniteMagnitude, height: initialHeight)
        )
        textContainer.widthTracksTextView = false
        textContainer.heightTracksTextView = false
        textContainer.lineFragmentPadding = SingleLineContainerView.horizontalCursorBleed
        textContainer.maximumNumberOfLines = 1
        layoutManager.addTextContainer(textContainer)

        super.init(
            frame: NSRect(x: frameRect.origin.x, y: frameRect.origin.y, width: initialWidth, height: initialHeight),
            textContainer: textContainer
        )
        targetCursorHeight = initialHeight
        minSize = NSSize(width: initialWidth, height: initialHeight)
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: initialHeight)
        configureDefaults()
    }

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        configureDefaults()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configureDefaults() {
        drawsBackground = false
        backgroundColor = .clear
        focusRingType = .none
        isEditable = true
        isSelectable = true
        isRichText = false
        importsGraphics = false
        allowsUndo = true
        isHorizontallyResizable = true
        isVerticallyResizable = false
        textContainerInset = .zero
        textContainer?.lineFragmentPadding = SingleLineContainerView.horizontalCursorBleed

        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticTextReplacementEnabled = false

        insertionPointColor = MonochromeTheme.nsInsertionPoint
        selectedTextAttributes = [
            .backgroundColor: MonochromeTheme.nsSelectedTextBackground,
            .foregroundColor: MonochromeTheme.nsPrimaryText
        ]
    }

    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        if subview is NSTextInsertionIndicator {
            subview.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleIndicatorFrameChanged(_:)),
                name: NSView.frameDidChangeNotification,
                object: subview
            )
            normalizeInsertionIndicator()
        }
    }

    @objc private func handleIndicatorFrameChanged(_ notification: Notification) {
        normalizeInsertionIndicator()
    }

    override func layout() {
        super.layout()
        normalizeInsertionIndicator()
    }

    override func updateInsertionPointStateAndRestartTimer(_ restartFlag: Bool) {
        super.updateInsertionPointStateAndRestartTimer(restartFlag)
        normalizeInsertionIndicator()
    }

    override func setSelectedRanges(
        _ ranges: [NSValue],
        affinity: NSSelectionAffinity,
        stillSelecting stillSelectingFlag: Bool
    ) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        normalizeInsertionIndicator()
    }

    func normalizeInsertionIndicator() {
        guard !isNormalizingIndicator, targetCursorHeight > 0 else { return }
        isNormalizingIndicator = true
        defer { isNormalizingIndicator = false }

        for sub in subviews {
            if let indicator = sub as? NSTextInsertionIndicator,
               indicator.frame.height > targetCursorHeight + 0.5 {
                var adjusted = indicator.frame
                adjusted.size.height = targetCursorHeight
                indicator.frame = adjusted
                indicator.layoutSubtreeIfNeeded()
            }
        }
    }

    func applyMonochromeStyle(font: NSFont, textColor: NSColor) {
        self.font = font
        self.textColor = textColor
        self.insertionPointColor = MonochromeTheme.nsInsertionPoint
        self.selectedTextAttributes = [
            .backgroundColor: MonochromeTheme.nsSelectedTextBackground,
            .foregroundColor: MonochromeTheme.nsPrimaryText
        ]
        self.typingAttributes = [
            .font: font,
            .foregroundColor: textColor
        ]
        normalizeInsertionIndicator()
    }

    override func resignFirstResponder() -> Bool {
        let shouldResign = super.resignFirstResponder()
        if shouldResign {
            let current = selectedRange()
            if current.length > 0 {
                let end = current.upperBound
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.window?.firstResponder !== self else { return }
                    self.setSelectedRange(NSRange(location: end, length: 0))
                }
            }
        }
        return shouldResign
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let arrowCursorTrackingArea {
            removeTrackingArea(arrowCursorTrackingArea)
            self.arrowCursorTrackingArea = nil
        }
        guard usesArrowCursor else { return }
        for area in trackingAreas where area.options.contains(.cursorUpdate) {
            removeTrackingArea(area)
        }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.inVisibleRect, .activeAlways, .cursorUpdate, .mouseEnteredAndExited, .mouseMoved],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        arrowCursorTrackingArea = area
    }

    override func resetCursorRects() {
        if usesArrowCursor {
            addCursorRect(visibleRect, cursor: .arrow)
        } else {
            super.resetCursorRects()
        }
    }

    override func cursorUpdate(with event: NSEvent) {
        if usesArrowCursor {
            NSCursor.arrow.set()
        } else {
            super.cursorUpdate(with: event)
        }
    }

    override func mouseEntered(with event: NSEvent) {
        if usesArrowCursor {
            NSCursor.arrow.set()
        } else {
            super.mouseEntered(with: event)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        if usesArrowCursor {
            NSCursor.arrow.set()
        } else {
            super.mouseMoved(with: event)
        }
    }

    override func mouseDown(with event: NSEvent) {
        if usesArrowCursor {
            NSCursor.arrow.set()
        }
        super.mouseDown(with: event)
        if usesArrowCursor {
            NSCursor.arrow.set()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        if usesArrowCursor {
            NSCursor.arrow.set()
        }
        super.rightMouseDown(with: event)
        if usesArrowCursor {
            NSCursor.arrow.set()
        }
    }

    override func doCommand(by selector: Selector) {
        if selector == #selector(NSResponder.insertNewline(_:)) ||
            selector == #selector(NSResponder.insertLineBreak(_:)) {
            onSubmit?()
            return
        }
        if selector == #selector(NSResponder.cancelOperation(_:)) {
            if let onEscape {
                onEscape()
            } else {
                window?.makeFirstResponder(nil)
            }
            return
        }
        if selector == #selector(NSResponder.insertTab(_:)) {
            if let onTab {
                onTab()
                return
            }
        }
        if selector == #selector(NSResponder.moveUp(_:)) {
            if let onMoveUp {
                onMoveUp()
                return
            }
        }
        if selector == #selector(NSResponder.moveDown(_:)) {
            if let onMoveDown {
                onMoveDown()
                return
            }
        }
        super.doCommand(by: selector)
    }
}

// MARK: - Multi-Line Monochrome Markdown Editor (Matches Reading Typography & Coordinates)

struct MonochromeMarkdownEditor: NSViewRepresentable {
    @Binding var text: String
    var baseFontSize: CGFloat
    var focusRequestID: Int = 0

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> MarkdownEditorContainerView {
        let container = MarkdownEditorContainerView()
        let textView = container.textView
        textView.delegate = context.coordinator

        context.coordinator.applyTypography(to: textView, text: text, baseFontSize: baseFontSize, updateString: true)

        if focusRequestID > 0 {
            context.coordinator.lastFocusRequestID = focusRequestID
            context.coordinator.focusEditor(textView)
        }

        return container
    }

    func updateNSView(_ container: MarkdownEditorContainerView, context: Context) {
        context.coordinator.parent = self
        let textView = container.textView

        let stringNeedsSync = !textView.hasMarkedText() && textView.string != text
        let sizeChanged = context.coordinator.lastFontSize != baseFontSize
        if stringNeedsSync || sizeChanged {
            context.coordinator.applyTypography(
                to: textView,
                text: text,
                baseFontSize: baseFontSize,
                updateString: stringNeedsSync
            )
        }

        if focusRequestID != context.coordinator.lastFocusRequestID {
            context.coordinator.lastFocusRequestID = focusRequestID
            if focusRequestID > 0 {
                context.coordinator.focusEditor(textView)
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MonochromeMarkdownEditor
        var lastFocusRequestID: Int = 0
        var lastFontSize: CGFloat = 0
        var isApplyingProgrammatically = false

        init(parent: MonochromeMarkdownEditor) {
            self.parent = parent
        }

        func applyTypography(
            to textView: MonochromeBodyNSTextView,
            text: String,
            baseFontSize: CGFloat,
            updateString: Bool
        ) {
            isApplyingProgrammatically = true
            defer { isApplyingProgrammatically = false }

            lastFontSize = baseFontSize
            let font = MonochromeTheme.bodyNSFont(for: baseFontSize)
            let lineSpacing = MonochromeTheme.bodyLineSpacing(for: baseFontSize)
            textView.targetCursorHeight = MonochromeSingleLineField.lineHeight(for: font)

            let paragraphStyle = NSMutableParagraphStyle()
            paragraphStyle.lineSpacing = lineSpacing

            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: MonochromeTheme.nsBodyText,
                .paragraphStyle: paragraphStyle
            ]

            let selectedRanges = textView.selectedRanges
            if updateString {
                textView.string = text
            }

            let fullRange = NSRange(location: 0, length: (textView.string as NSString).length)
            if fullRange.length > 0 {
                textView.textStorage?.setAttributes(attributes, range: fullRange)
            }
            textView.font = font
            textView.textColor = MonochromeTheme.nsBodyText
            textView.defaultParagraphStyle = paragraphStyle
            textView.typingAttributes = attributes
            textView.insertionPointColor = MonochromeTheme.nsInsertionPoint
            textView.selectedTextAttributes = [
                .backgroundColor: MonochromeTheme.nsSelectedTextBackground,
                .foregroundColor: MonochromeTheme.nsPrimaryText
            ]

            if !updateString {
                textView.selectedRanges = selectedRanges
            }
            textView.normalizeInsertionIndicator()
        }

        func focusEditor(_ textView: MonochromeBodyNSTextView) {
            DispatchQueue.main.async {
                guard let window = textView.window else { return }
                window.makeFirstResponder(textView)
                let end = (textView.string as NSString).length
                textView.setSelectedRange(NSRange(location: end, length: 0))
                textView.normalizeInsertionIndicator()
            }
        }

        func textDidChange(_ notification: Notification) {
            guard !isApplyingProgrammatically,
                  let textView = notification.object as? MonochromeBodyNSTextView else {
                return
            }
            textView.normalizeInsertionIndicator()
            if parent.text != textView.string {
                parent.text = textView.string
            }
        }
    }
}

final class MarkdownEditorContainerView: NSView {
    static let horizontalCursorBleed: CGFloat = 2.0

    let scrollView = NSScrollView()
    let textView: MonochromeBodyNSTextView

    override init(frame frameRect: NSRect) {
        self.textView = MonochromeBodyNSTextView(
            frame: NSRect(x: 0, y: 0, width: 320, height: 240)
        )
        super.init(frame: frameRect)
        clipsToBounds = false
        focusRingType = .none

        scrollView.borderType = .noBorder
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.focusRingType = .none

        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.lineFragmentPadding = Self.horizontalCursorBleed
        textView.textContainerInset = .zero

        scrollView.documentView = textView
        addSubview(scrollView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let bleed = Self.horizontalCursorBleed
        // Bleed `-bleed` on left and `+bleed` on right so `lineFragmentPadding == bleed` places glyphs at exact `0 .. bounds.width`
        // while keeping the full 2pt rounded cursor pill inside `scrollView.contentView.bounds` at column 0.
        let targetFrame = NSRect(
            x: -bleed,
            y: 0,
            width: max(4, bounds.width + bleed * 2),
            height: max(1, bounds.height)
        )
        if scrollView.frame != targetFrame {
            scrollView.frame = targetFrame
        }
        let contentWidth = scrollView.contentSize.width
        if abs(textView.frame.width - contentWidth) > 0.5 {
            textView.setFrameSize(NSSize(width: contentWidth, height: max(textView.frame.height, scrollView.contentSize.height)))
        }
        textView.normalizeInsertionIndicator()
    }
}

final class MonochromeBodyNSTextView: NSTextView {
    var targetCursorHeight: CGFloat = 0
    private var isNormalizingIndicator = false

    override init(frame frameRect: NSRect) {
        let textStorage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        textStorage.addLayoutManager(layoutManager)
        let textContainer = NSTextContainer(
            containerSize: NSSize(width: max(4, frameRect.width), height: CGFloat.greatestFiniteMagnitude)
        )
        textContainer.widthTracksTextView = true
        textContainer.lineFragmentPadding = MarkdownEditorContainerView.horizontalCursorBleed
        layoutManager.addTextContainer(textContainer)

        super.init(frame: frameRect, textContainer: textContainer)
        configureEditor()
    }

    override init(frame frameRect: NSRect, textContainer container: NSTextContainer?) {
        super.init(frame: frameRect, textContainer: container)
        configureEditor()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configureEditor() {
        drawsBackground = false
        backgroundColor = .clear
        focusRingType = .none
        isRichText = false
        importsGraphics = false
        allowsUndo = true
        usesFontPanel = false
        usesRuler = false

        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticTextReplacementEnabled = false

        insertionPointColor = MonochromeTheme.nsInsertionPoint
        selectedTextAttributes = [
            .backgroundColor: MonochromeTheme.nsSelectedTextBackground,
            .foregroundColor: MonochromeTheme.nsPrimaryText
        ]
    }

    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        if subview is NSTextInsertionIndicator {
            subview.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleIndicatorFrameChanged(_:)),
                name: NSView.frameDidChangeNotification,
                object: subview
            )
            normalizeInsertionIndicator()
        }
    }

    @objc private func handleIndicatorFrameChanged(_ notification: Notification) {
        normalizeInsertionIndicator()
    }

    override func layout() {
        super.layout()
        normalizeInsertionIndicator()
    }

    override func updateInsertionPointStateAndRestartTimer(_ restartFlag: Bool) {
        super.updateInsertionPointStateAndRestartTimer(restartFlag)
        normalizeInsertionIndicator()
    }

    override func setSelectedRanges(
        _ ranges: [NSValue],
        affinity: NSSelectionAffinity,
        stillSelecting stillSelectingFlag: Bool
    ) {
        super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelectingFlag)
        normalizeInsertionIndicator()
    }

    func normalizeInsertionIndicator() {
        guard !isNormalizingIndicator, targetCursorHeight > 0 else { return }
        isNormalizingIndicator = true
        defer { isNormalizingIndicator = false }

        for sub in subviews {
            if let indicator = sub as? NSTextInsertionIndicator,
               indicator.frame.height > targetCursorHeight + 0.5 {
                var adjusted = indicator.frame
                adjusted.size.height = targetCursorHeight
                indicator.frame = adjusted
                indicator.layoutSubtreeIfNeeded()
            }
        }
    }
}
