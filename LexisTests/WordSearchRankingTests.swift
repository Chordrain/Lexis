import AppKit
import SwiftData
import SwiftUI
import XCTest

final class WordSearchRankingTests: XCTestCase {

    func testEmptyQuerySortsAlphabeticallyAndFormatsWordCount() {
        let entries = [
            WordEntry(term: "ephemeral"),
            WordEntry(term: "ebullient"),
            WordEntry(term: "egress"),
            WordEntry(term: "eclectic")
        ]

        let ranked = WordSearchRanker.filterAndRank(entries, query: "   ")
        XCTAssertEqual(ranked.map(\.term), ["ebullient", "eclectic", "egress", "ephemeral"])

        XCTAssertEqual(WordSearchRanker.subtitleText(totalCount: 0, filteredCount: 0, query: ""), "0 words")
        XCTAssertEqual(WordSearchRanker.subtitleText(totalCount: 1, filteredCount: 1, query: ""), "1 word")
        XCTAssertEqual(WordSearchRanker.subtitleText(totalCount: 128, filteredCount: 128, query: ""), "128 words")
    }

    func testExactThenPrefixThenSubstringRankingPriority() {
        let entries = [
            WordEntry(term: "megreg"),          // Substring match (alphabetical 2nd)
            WordEntry(term: "egregiously"),     // Prefix match (alphabetical 2nd)
            WordEntry(term: "ephemeral"),       // Non-match
            WordEntry(term: "begreg"),          // Substring match (alphabetical 1st)
            WordEntry(term: "egreg"),           // Exact match
            WordEntry(term: "egregious")        // Prefix match (alphabetical 1st)
        ]

        let ranked = WordSearchRanker.filterAndRank(entries, query: "  EGREG ")
        XCTAssertEqual(
            ranked.map(\.term),
            [
                "egreg",        // 1. Exact
                "egregious",    // 2. Prefix (A-Z)
                "egregiously",  // 2. Prefix (A-Z)
                "begreg",       // 3. Substring (A-Z)
                "megreg"        // 3. Substring (A-Z)
            ]
        )
        XCTAssertEqual(
            WordSearchRanker.subtitleText(totalCount: entries.count, filteredCount: ranked.count, query: "egreg"),
            "5 found"
        )
    }

    func testNavigationHistoryBackForwardAndRemoval() {
        let history = NavigationHistory()
        let idA = UUID()
        let idB = UUID()
        let idC = UUID()
        let idD = UUID()

        XCTAssertFalse(history.canGoBack)
        XCTAssertFalse(history.canGoForward)

        history.record(idA)
        history.record(idA) // Consecutive duplicate ignored
        history.record(idB)
        history.record(idC)

        XCTAssertEqual(history.currentID, idC)
        XCTAssertTrue(history.canGoBack)
        XCTAssertFalse(history.canGoForward)

        XCTAssertEqual(history.goBack(), idB)
        XCTAssertTrue(history.canGoForward)

        // Recording a new destination truncates forward stack (`idC`)
        history.record(idD)
        XCTAssertFalse(history.canGoForward)
        XCTAssertEqual(history.goBack(), idB)
        XCTAssertEqual(history.goForward(), idD)

        // Removing `idB` cleans it out without invalidating `currentID`
        history.remove(idB)
        XCTAssertEqual(history.currentID, idD)
        XCTAssertEqual(history.goBack(), idA)
    }

    @MainActor
    func testSwiftDataInMemoryPersistenceRoundTrip() throws {
        let schema = Schema([WordEntry.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [config])
        let context = container.mainContext

        let entry = WordEntry(term: "  Egregiously ", noteMarkdown: "# Core Meaning\n++almost exclusively negative++")
        context.insert(entry)
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<WordEntry>())
        XCTAssertEqual(fetched.count, 1)
        XCTAssertEqual(fetched[0].term, "Egregiously")
        XCTAssertEqual(fetched[0].normalizedTerm, "egregiously")
        XCTAssertEqual(fetched[0].noteMarkdown, "# Core Meaning\n++almost exclusively negative++")
    }

    @MainActor
    func testSearchSingleLineFieldMaintainsClickableWidthAndUpdatesQuery() {
        let font = NSFont.systemFont(ofSize: 13, weight: .regular)
        var capturedQuery = ""
        var movedDownCount = 0
        var submittedCount = 0

        let binding = Binding<String>(
            get: { capturedQuery },
            set: { capturedQuery = $0 }
        )

        let field = MonochromeSingleLineField(
            text: binding,
            font: font,
            textColor: MonochromeTheme.nsPrimaryText,
            placeholder: "Search",
            onSubmit: { submittedCount += 1 },
            onMoveDown: { movedDownCount += 1 }
        )

        let hosting = NSHostingView(
            rootView: field.frame(width: 156, height: 28)
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 220, height: 60),
            styleMask: [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()

        func findContainer(in view: NSView) -> SingleLineContainerView? {
            if let container = view as? SingleLineContainerView {
                return container
            }
            for sub in view.subviews {
                if let found = findContainer(in: sub) {
                    return found
                }
            }
            return nil
        }

        guard let container = findContainer(in: hosting) else {
            XCTFail("Expected SingleLineContainerView inside hosting hierarchy")
            return
        }
        container.layoutSubtreeIfNeeded()

        // Regression check: empty search field must NOT collapse textView width to 0
        XCTAssertGreaterThanOrEqual(container.textView.frame.width, 150)
        XCTAssertFalse(container.mouseDownCanMoveWindow)
        XCTAssertFalse(container.textView.mouseDownCanMoveWindow)

        // Hit-testing anywhere inside the 28pt search capsule height (center, trailing, vertical margins) must return textView
        let superview = container.superview!
        for testPoint in [
            NSPoint(x: 8, y: 14),
            NSPoint(x: 140, y: 14),
            NSPoint(x: 80, y: 2),
            NSPoint(x: 80, y: 26)
        ] {
            let pointInSuper = container.convert(testPoint, to: superview)
            let hit = container.hitTest(pointInSuper)
            XCTAssertTrue(hit === container.textView, "Expected hitTest at \(testPoint) to resolve to textView")
        }

        // Focusing and typing updates the search query binding and hides placeholder
        XCTAssertTrue(window.makeFirstResponder(container.textView))
        container.textView.insertText("egre", replacementRange: container.textView.selectedRange())
        XCTAssertEqual(capturedQuery, "egre")

        // Arrow-down and Return inside search box dispatch navigation/submit callbacks
        container.textView.doCommand(by: #selector(NSResponder.moveDown(_:)))
        XCTAssertEqual(movedDownCount, 1)
        container.textView.doCommand(by: #selector(NSResponder.insertNewline(_:)))
        XCTAssertEqual(submittedCount, 1)
    }

    @MainActor
    func testAppIconDefaultsToA1AndPersistsSelection() {
        let suiteName = "com.local.Lexis.IconTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertEqual(AppIconManager.currentChoice(defaults: defaults), .a1)
        XCTAssertEqual(LexisAppIcon.resolve("invalid"), .a1)

        defaults.set(LexisAppIcon.a2.rawValue, forKey: AppIconManager.storageKey)
        XCTAssertEqual(AppIconManager.currentChoice(defaults: defaults), .a2)

        defaults.set(LexisAppIcon.a1.rawValue, forKey: AppIconManager.storageKey)
        XCTAssertEqual(AppIconManager.currentChoice(defaults: defaults), .a1)
    }

    @MainActor
    func testSingleLineAndMarkdownEditorMaintainUniformCursorGeometryOnEmptyLines() {
        var singleText = ""
        var bodyText = ""

        let root = VStack {
            MonochromeSingleLineField(
                text: Binding(get: { singleText }, set: { singleText = $0 }),
                font: NSFont.systemFont(ofSize: 13, weight: .regular),
                placeholder: "Search"
            )
            .frame(width: 156, height: 28)

            MonochromeMarkdownEditor(
                text: Binding(get: { bodyText }, set: { bodyText = $0 }),
                baseFontSize: 15
            )
            .frame(width: 300, height: 150)
        }

        let hosting = NSHostingView(rootView: root)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 220),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()

        func findView<T: NSView>(in view: NSView) -> T? {
            if let matched = view as? T { return matched }
            for sub in view.subviews {
                if let found: T = findView(in: sub) { return found }
            }
            return nil
        }

        guard let singleContainer: SingleLineContainerView = findView(in: hosting),
              let bodyContainer: MarkdownEditorContainerView = findView(in: hosting) else {
            XCTFail("Expected both SingleLineContainerView and MarkdownEditorContainerView")
            return
        }

        singleContainer.layoutSubtreeIfNeeded()
        bodyContainer.layoutSubtreeIfNeeded()

        // Column-0 glyph origin stays aligned at x == 0 (-bleed + lineFragmentPadding == 0)
        // while keeping >= 2pt left clearance inside clipView so the 2pt cursor pill is never sliced to 1pt.
        XCTAssertEqual(
            singleContainer.textView.textContainer?.lineFragmentPadding,
            SingleLineContainerView.horizontalCursorBleed
        )
        XCTAssertEqual(
            bodyContainer.scrollView.frame.minX + (bodyContainer.textView.textContainer?.lineFragmentPadding ?? 0),
            0,
            accuracy: 0.01
        )

        // Multi-line body editor locks cursor height to natural font lineHeight (18pt for 15pt SF Pro),
        // excluding the 6pt paragraph lineSpacing on empty lines.
        let expectedBodyCursorHeight = MonochromeSingleLineField.lineHeight(
            for: MonochromeTheme.bodyNSFont(for: 15)
        )
        XCTAssertEqual(bodyContainer.textView.targetCursorHeight, expectedBodyCursorHeight)

        let indicator = NSTextInsertionIndicator(
            frame: NSRect(x: 2, y: 24, width: 0, height: expectedBodyCursorHeight + 6)
        )
        bodyContainer.textView.addSubview(indicator)
        XCTAssertEqual(indicator.frame.height, expectedBodyCursorHeight, accuracy: 0.01)
    }

    @MainActor
    func testSearchBoxLosesFocusOnOutsideClickAndKeepsArrowCursor() throws {
        let schema = Schema([WordEntry.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let modelContainer = try ModelContainer(for: schema, configurations: [config])
        modelContainer.mainContext.insert(WordEntry(term: "ephemeral", noteMarkdown: "Lasting for a very short time."))
        try modelContainer.mainContext.save()

        let commandController = AppCommandController()
        let rootView = MainSplitView()
            .environment(commandController)
            .modelContainer(modelContainer)
            .frame(width: 980, height: 640)

        let hosting = NSHostingView(rootView: rootView)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 980, height: 640),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()

        func collectViews<T: NSView>(in view: NSView) -> [T] {
            var matches: [T] = []
            if let typed = view as? T {
                matches.append(typed)
            }
            for sub in view.subviews {
                let childMatches: [T] = collectViews(in: sub)
                matches.append(contentsOf: childMatches)
            }
            return matches
        }

        let containers: [SingleLineContainerView] = collectViews(in: hosting)
        guard let searchContainer = containers.first(where: { $0.textView.identifier == MainSplitView.searchFieldIdentifier }) else {
            XCTFail("Expected search SingleLineContainerView with searchFieldIdentifier")
            return
        }
        let searchTextView = searchContainer.textView

        let monitors: [OutsideClickDismissMonitor.MonitorNSView] = collectViews(in: hosting)
        guard let searchMonitor = monitors.first(where: { $0.hitSlop == 0 }) else {
            XCTFail("Expected OutsideClickDismissMonitor attached to searchBox")
            return
        }

        XCTAssertEqual(searchMonitor.bounds.width, 196, accuracy: 0.5)
        XCTAssertEqual(searchMonitor.bounds.height, 28, accuracy: 0.5)

        // 1. Arrow cursor check on search box (must stay .arrow instead of .iBeam)
        XCTAssertTrue(searchContainer.usesArrowCursor)
        XCTAssertTrue(searchTextView.usesArrowCursor)
        XCTAssertEqual(searchTextView.enclosingScrollView?.documentCursor, .arrow)
        XCTAssertEqual(searchTextView.enclosingScrollView?.contentView.documentCursor, .arrow)

        NSCursor.iBeam.set()
        if let syntheticMove = NSEvent.mouseEvent(
            with: .mouseMoved,
            location: searchContainer.convert(NSPoint(x: 20, y: 14), to: nil),
            modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 0,
            pressure: 0
        ) {
            searchTextView.cursorUpdate(with: syntheticMove)
            XCTAssertEqual(NSCursor.current, .arrow)

            NSCursor.iBeam.set()
            searchTextView.mouseEntered(with: syntheticMove)
            XCTAssertEqual(NSCursor.current, .arrow)

            NSCursor.iBeam.set()
            searchTextView.mouseMoved(with: syntheticMove)
            XCTAssertEqual(NSCursor.current, .arrow)
        }

        // 2. Focus search box, type text, and select text
        XCTAssertTrue(window.makeFirstResponder(searchTextView))
        XCTAssertTrue(window.firstResponder === searchTextView)
        searchTextView.insertText("ephem", replacementRange: searchTextView.selectedRange())
        searchTextView.setSelectedRange(NSRange(location: 0, length: 5))
        XCTAssertEqual(searchTextView.selectedRange().length, 5)

        // Clicking INSIDE searchBox capsule bounds must NOT blur searchTextView
        let insidePointInWindow = searchMonitor.convert(NSPoint(x: 98, y: 14), to: nil)
        XCTAssertFalse(searchMonitor.handleWindowMouseDown(locationInWindow: insidePointInWindow, in: window))
        XCTAssertTrue(window.firstResponder === searchTextView)
        XCTAssertEqual(searchTextView.selectedRange().length, 5)

        // Clicking OUTSIDE searchBox (e.g., reading pane or sidebar) must defocus searchTextView and clear selection
        let outsideReadingPoint = NSPoint(x: 420, y: 300)
        XCTAssertTrue(searchMonitor.handleWindowMouseDown(locationInWindow: outsideReadingPoint, in: window))
        XCTAssertFalse(window.firstResponder === searchTextView)
        XCTAssertEqual(searchTextView.selectedRange().length, 0)
        for subview in searchTextView.subviews {
            if let indicator = subview as? NSTextInsertionIndicator {
                XCTAssertEqual(indicator.displayMode, .hidden)
            }
        }
    }
}
