import SwiftUI

@main
struct ImageToAvifApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 600, minHeight: 500)
        }
        .windowStyle(.automatic)
        .defaultSize(width: 700, height: 600)
    }
}
