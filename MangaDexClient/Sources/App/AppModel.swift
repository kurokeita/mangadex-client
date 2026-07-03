import Foundation
import Observation
import SwiftData

@MainActor
@Observable
final class AppModel {
    let client: MangaDexClient
    let settings: SettingsStore
    let queue: DownloadQueue
    let library: LibraryModel
    let browse: BrowseModel
    let reader: ReaderModel
    let container: ModelContainer

    init(inMemory: Bool = false) {
        let client = MangaDexClient()
        let settings = SettingsStore()
        let queue = DownloadQueue(client: client, settings: settings)
        let container = try! ModelContainer(
            for: LibraryTitle.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: inMemory)
        )
        let repository = SwiftDataLibraryRepository(container: container)
        LibraryMigrator.migrateIfNeeded(repository: repository, legacy: LegacyJSONLibraryStore())
        let library = LibraryModel(client: client, queue: queue, repository: repository)
        let browse = BrowseModel(client: client, queue: queue, library: library, settings: settings)
        let reader = ReaderModel(loader: ReaderPageLoader(client: client), library: library, globalSettings: settings)
        self.client = client
        self.settings = settings
        self.queue = queue
        self.container = container
        self.library = library
        self.browse = browse
        self.reader = reader
    }
}
