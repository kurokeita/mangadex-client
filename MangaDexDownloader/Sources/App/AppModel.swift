import Foundation
import Observation

@MainActor
@Observable
final class AppModel {
    let client: MangaDexClient
    let settings: SettingsStore
    let queue: DownloadQueue
    let library: LibraryModel
    let browse: BrowseModel

    init() {
        let client = MangaDexClient()
        let settings = SettingsStore()
        let queue = DownloadQueue(client: client, settings: settings)
        let library = LibraryModel(client: client, queue: queue, repository: JSONLibraryRepository())
        let browse = BrowseModel(client: client, queue: queue, library: library, settings: settings)
        self.client = client
        self.settings = settings
        self.queue = queue
        self.library = library
        self.browse = browse
    }
}
