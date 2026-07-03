import Foundation

@MainActor
enum LibraryMigrator {
    static func migrateIfNeeded(repository: LibraryRepository, legacy: LegacyJSONLibraryStore) {
        guard repository.fetchAll().isEmpty, legacy.fileExists() else { return }
        for entry in legacy.load() {
            repository.upsert(entry)
        }
    }
}
