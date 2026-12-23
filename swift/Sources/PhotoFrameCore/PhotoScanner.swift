import Foundation

/// Finds the photos under a folder, every sub-folder included.
public enum PhotoScanner {
    public static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "jpe", "jfif", "png", "gif", "bmp", "tif", "tiff", "heic", "heif",
        "cr2", "cr3", "nef", "arw", "dng", "orf", "raf", "rw2", "pef", "srw",
    ]

    /// Folders that only hold derivatives, never originals worth showing.
    static let skipDirectoryNames: Set<String> = [
        "thumbnails", "previews", "resources", "database", "private",
        ".photoslibrary_derivatives", "caches", "cache",
    ]

    /// Photo libraries are packages: only their originals are read.
    static let librarySuffixes = [".photoslibrary", ".aplibrary", ".migratedphotolibrary", ".photolibrary"]
    static let libraryOriginalNames: Set<String> = ["originals", "masters"]

    /// Zero-byte and placeholder files are skipped.
    public static let minimumFileBytes: Int = 1024

    /// Returns the sorted paths. `progress` is called every few hundred finds, and once at the end.
    public static func scan(folder: URL, progress: (Int) -> Void = { _ in }) -> [String] {
        var found: [String] = []
        var lastReport = 0
        let fileManager = FileManager.default

        func walk(_ directory: URL, inLibrary: Bool) {
            guard let names = try? fileManager.contentsOfDirectory(atPath: directory.path) else { return }
            for name in names where !name.hasPrefix(".") {
                let path = directory.appendingPathComponent(name).path
                var isDirectory: ObjCBool = false
                guard fileManager.fileExists(atPath: path, isDirectory: &isDirectory) else { continue }
                let isSymlink = (try? fileManager.attributesOfItem(atPath: path)[.type] as? FileAttributeType) == .typeSymbolicLink

                if isDirectory.boolValue {
                    if isSymlink { continue }          // like os.walk: don't follow linked folders
                    let lower = name.lowercased()
                    let isLibrary = librarySuffixes.contains { lower.hasSuffix($0) }
                    if !isLibrary && inLibrary && skipDirectoryNames.contains(lower) && !libraryOriginalNames.contains(lower) {
                        continue
                    }
                    walk(URL(fileURLWithPath: path, isDirectory: true), inLibrary: inLibrary || isLibrary)
                } else {
                    let ext = (name as NSString).pathExtension.lowercased()
                    guard imageExtensions.contains(ext) else { continue }
                    let size = (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
                    guard size >= minimumFileBytes else { continue }
                    found.append(path)
                    if found.count - lastReport >= 500 {
                        lastReport = found.count
                        progress(found.count)
                    }
                }
            }
        }

        let startsInLibrary = folder.pathComponents.contains { component in
            librarySuffixes.contains { component.lowercased().hasSuffix($0) }
        }
        walk(folder, inLibrary: startsInLibrary)
        found.sort()
        progress(found.count)
        return found
    }
}

/// The scanned list, cached on disk so a restart shows photos at once.
public struct PhotoIndex: Codable, Equatable {
    public var folder: String
    public var scannedAt: Date
    public var paths: [String]

    public init(folder: String, scannedAt: Date, paths: [String]) {
        self.folder = folder
        self.scannedAt = scannedAt
        self.paths = paths
    }

    /// The cached list, but only when it was made for this folder.
    public static func load(from url: URL, folder: String) -> PhotoIndex? {
        guard let data = try? Data(contentsOf: url),
              let index = try? JSONDecoder().decode(PhotoIndex.self, from: data),
              index.folder == folder else { return nil }
        return index
    }

    public func save(to url: URL) throws {
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}
