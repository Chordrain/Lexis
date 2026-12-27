import Foundation
import Observation

/// Lightweight browser-style `<` / `>` navigation history stack for viewed word IDs.
@Observable
final class NavigationHistory {
    private(set) var stack: [UUID] = []
    private(set) var currentIndex: Int = -1

    var canGoBack: Bool {
        currentIndex > 0
    }

    var canGoForward: Bool {
        currentIndex >= 0 && currentIndex < stack.count - 1
    }

    var currentID: UUID? {
        guard stack.indices.contains(currentIndex) else { return nil }
        return stack[currentIndex]
    }

    func record(_ id: UUID) {
        if currentID == id {
            return
        }
        if currentIndex >= 0 && currentIndex < stack.count - 1 {
            stack.removeSubrange((currentIndex + 1)..<stack.count)
        }
        stack.append(id)
        currentIndex = stack.count - 1
    }

    func goBack() -> UUID? {
        guard canGoBack else { return nil }
        currentIndex -= 1
        return currentID
    }

    func goForward() -> UUID? {
        guard canGoForward else { return nil }
        currentIndex += 1
        return currentID
    }

    func remove(_ id: UUID) {
        guard !stack.isEmpty else { return }

        var newStack: [UUID] = []
        var newIndex = -1

        for (idx, item) in stack.enumerated() {
            if item == id {
                if idx <= currentIndex {
                    newIndex = newStack.count - 1
                }
                continue
            }
            // Collapse adjacent duplicates caused by removing an intermediate entry
            if newStack.last == item {
                if idx <= currentIndex {
                    newIndex = newStack.count - 1
                }
                continue
            }
            newStack.append(item)
            if idx <= currentIndex {
                newIndex = newStack.count - 1
            }
        }

        if newStack.isEmpty {
            stack = []
            currentIndex = -1
        } else {
            stack = newStack
            currentIndex = max(0, min(newIndex, newStack.count - 1))
        }
    }
}
