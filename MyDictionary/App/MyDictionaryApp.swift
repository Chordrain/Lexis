import SwiftData
import SwiftUI

@main
struct MyDictionaryApp: App {
    @State private var commandController = AppCommandController()
    @AppStorage("isTranslucent") private var isTranslucent = true

    init() {
        // Defer until NSApp finishes launching
        DispatchQueue.main.async {
            AppIconManager.applyStoredIconOnLaunch()
        }
    }

    private let sharedModelContainer: ModelContainer = {
        let schema = Schema([WordEntry.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Failed to initialize SwiftData ModelContainer: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup("Lexis") {
            MainSplitView()
                .environment(commandController)
                .frame(minWidth: 740, minHeight: 480)
                .onAppear {
                    AppIconManager.applyStoredIconOnLaunch()
                }
        }
        .modelContainer(sharedModelContainer)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 980, height: 640)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Word") {
                    commandController.openAddWordPopup?()
                }
                .keyboardShortcut("n", modifiers: .command)
            }

            CommandGroup(after: .textEditing) {
                Button("Edit") {
                    commandController.toggleEditing?()
                }
                .keyboardShortcut("e", modifiers: .command)

                Button("Search") {
                    commandController.focusSearch?()
                }
                .keyboardShortcut("f", modifiers: .command)
            }

            CommandGroup(after: .toolbar) {
                Button("Larger Text") {
                    commandController.increaseFontSize?()
                }
                .keyboardShortcut("+", modifiers: .command)

                Button("Smaller Text") {
                    commandController.decreaseFontSize?()
                }
                .keyboardShortcut("-", modifiers: .command)

                Divider()

                Button("Back") {
                    commandController.navigateBack?()
                }
                .keyboardShortcut("[", modifiers: .command)

                Button("Forward") {
                    commandController.navigateForward?()
                }
                .keyboardShortcut("]", modifiers: .command)

                Divider()

                Toggle("Translucent", isOn: $isTranslucent)
                    .keyboardShortcut("t", modifiers: [.command, .shift])
            }
        }

        Settings {
            LexisSettingsView()
        }
    }
}
