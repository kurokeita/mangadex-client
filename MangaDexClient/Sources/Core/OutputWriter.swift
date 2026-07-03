import Foundation

enum OverwritePolicy: String, CaseIterable, Sendable {
    case skip
    case overwrite
    case rename
}

enum OutputWriter {
    static func resolveTarget(_ url: URL, policy: OverwritePolicy) -> URL? {
        let fileManager = FileManager.default
        if !fileManager.fileExists(atPath: url.path) { return url }
        switch policy {
        case .skip:
            return nil
        case .overwrite:
            return url
        case .rename:
            let directory = url.deletingLastPathComponent()
            let ext = url.pathExtension
            let stem = ext.isEmpty ? url.lastPathComponent : url.deletingPathExtension().lastPathComponent
            var counter = 1
            while true {
                let name = ext.isEmpty ? "\(stem) (\(counter))" : "\(stem) (\(counter)).\(ext)"
                let candidate = directory.appendingPathComponent(name)
                if !fileManager.fileExists(atPath: candidate.path) { return candidate }
                counter += 1
            }
        }
    }

    static func writeCBZ(_ target: URL, pages: [Page], comicInfo: Data) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(
            at: target.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        var entries = [ZipEntry(name: "ComicInfo.xml", data: comicInfo, compress: true)]
        entries += pages.map { ZipEntry(name: $0.name, data: $0.data, compress: false) }
        let archive = ZipArchive.build(entries)
        let tmp = target.appendingPathExtension("tmp")
        try archive.write(to: tmp)
        if fileManager.fileExists(atPath: target.path) {
            try fileManager.removeItem(at: target)
        }
        try fileManager.moveItem(at: tmp, to: target)
    }

    static func writeFolder(_ directory: URL, pages: [Page], comicInfo: Data) throws {
        let fileManager = FileManager.default
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try comicInfo.write(to: directory.appendingPathComponent("ComicInfo.xml"))
        for page in pages {
            try page.data.write(to: directory.appendingPathComponent(page.name))
        }
    }
}
