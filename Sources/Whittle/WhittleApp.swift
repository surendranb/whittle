import SwiftUI

@main
struct WhittleApp: App {
    let model = AppModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
        }
    }
}
