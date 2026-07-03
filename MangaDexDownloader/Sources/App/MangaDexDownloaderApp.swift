import SwiftUI
import SwiftData

@main
struct MangaDexDownloaderApp: App {
    @State private var model = AppModel()

    init() {
        URLCache.shared = URLCache(memoryCapacity: 64 * 1024 * 1024, diskCapacity: 512 * 1024 * 1024)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .modelContainer(model.container)
                .frame(minWidth: 900, minHeight: 600)
        }
    }
}
