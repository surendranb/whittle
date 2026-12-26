import SwiftUI

@main
struct WhittleApp: App {
    let model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
        }
        .commands {
            CommandMenu("Review") {
                Button("Scan Range") { model.requestScan() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("Stop Scan") { model.cancelScan() }
                    .disabled(!model.isScanning)
                Divider()
                Button("AI Settings…") { model.showSettings = true }
                    .keyboardShortcut(",", modifiers: .command)
                Button("Keyboard Shortcuts…") { model.showShortcuts = true }
                    .keyboardShortcut("/", modifiers: .command)
            }
            CommandGroup(replacing: .help) {
                Button("How Decisions Are Made") { model.showDecisionsGuide = true }
            }
        }
    }
}
