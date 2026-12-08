import Foundation
import CryptoKit
import ImageIO
import UniformTypeIdentifiers

struct Album: Identifiable, Codable, Hashable {
    var id = UUID()
    var title: String
    var createdAt = Date()
    var photos: [String] = []
    var coverPhoto: String?
    /// SHA-256 of each photo's bytes, used to skip duplicates. Filled in lazily for older albums.
    var hashes: [String: String]?

    var cover: String? { coverPhoto.flatMap { photos.contains($0) ? $0 : nil } ?? photos.first }
}

/// Albums live in the App Group container so the share extension can write to them.
/// Layout: Albums/<id>/album.json plus the image files. Every change re-reads the disk.
struct AlbumRepository: Sendable {
    static let groupID = "group.com.addvalue.sepiabox"
    let root: URL

    init(root: URL? = nil) {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.groupID)
            ?? URL.applicationSupportDirectory
        self.root = root ?? base.appending(path: "Albums", directoryHint: .isDirectory)
    }

    private func folder(_ id: UUID) -> URL { root.appending(path: id.uuidString, directoryHint: .isDirectory) }
    func url(of photo: String, in album: Album) -> URL { folder(album.id).appending(path: photo) }

    func albums() -> [Album] {
        let folders = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return folders.compactMap { folder in
            guard let data = try? Data(contentsOf: folder.appending(path: "album.json")) else { return nil }
            return try? JSONDecoder().decode(Album.self, from: data)
        }
        .sorted { $0.createdAt > $1.createdAt }
    }

    func album(_ id: UUID) -> Album? { albums().first { $0.id == id } }

    func save(_ album: Album) throws {
        try FileManager.default.createDirectory(at: folder(album.id), withIntermediateDirectories: true)
        try JSONEncoder().encode(album).write(to: folder(album.id).appending(path: "album.json"), options: .atomic)
    }

    func create(title: String) throws -> Album {
        let album = Album(title: title)
        try save(album)
        return album
    }

    /// Adds the photo unless the album already holds identical bytes. Returns false for a duplicate.
    @discardableResult
    func add(_ data: Data, fileExtension: String, to id: UUID) throws -> Bool {
        guard var album = album(id) else { throw CocoaError(.fileNoSuchFile) }
        let hash = Self.hash(of: data)
        if try knownHashes(&album).contains(hash) { return false }
        let name = UUID().uuidString + "." + fileExtension
        try data.write(to: url(of: name, in: album), options: .atomic)
        album.photos.append(name)
        album.hashes = (album.hashes ?? [:]).merging([name: hash]) { $1 }
        try save(album)
        return true
    }

    @discardableResult
    func add(_ data: Data, to id: UUID) throws -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source) as String?,
              let ext = UTType(type)?.preferredFilenameExtension
        else { throw CocoaError(.fileReadCorruptFile) }
        return try add(data, fileExtension: ext, to: id)
    }

    /// Adds an image file without loading it into memory (share extensions have a small limit).
    @discardableResult
    func add(contentsOf file: URL, to id: UUID) throws -> Bool {
        guard var album = album(id) else { throw CocoaError(.fileNoSuchFile) }
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let type = CGImageSourceGetType(source) as String?,
              let ext = UTType(type)?.preferredFilenameExtension
        else { throw CocoaError(.fileReadCorruptFile) }
        let hash = try Self.hash(ofFile: file)
        if try knownHashes(&album).contains(hash) { return false }
        let name = UUID().uuidString + "." + ext
        try FileManager.default.copyItem(at: file, to: url(of: name, in: album))
        album.photos.append(name)
        album.hashes = (album.hashes ?? [:]).merging([name: hash]) { $1 }
        try save(album)
        return true
    }

    /// Hashes of every photo in the album; computes the ones an older album file lacks.
    private func knownHashes(_ album: inout Album) throws -> Set<String> {
        var hashes = album.hashes ?? [:]
        hashes = hashes.filter { album.photos.contains($0.key) }
        for photo in album.photos where hashes[photo] == nil {
            hashes[photo] = try Self.hash(ofFile: url(of: photo, in: album))
        }
        album.hashes = hashes
        return Set(hashes.values)
    }

    static func hash(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func hash(ofFile url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func remove(photo: String, from id: UUID) throws {
        guard var album = album(id) else { return }
        album.photos.removeAll { $0 == photo }
        album.hashes?[photo] = nil
        try save(album)
        try? FileManager.default.removeItem(at: url(of: photo, in: album))
    }

    func rename(_ id: UUID, to title: String) throws {
        guard var album = album(id) else { return }
        album.title = title
        try save(album)
    }

    func setCover(_ photo: String, of id: UUID) throws {
        guard var album = album(id) else { return }
        album.coverPhoto = photo
        try save(album)
    }

    func copy(_ photos: [String], from source: Album, to id: UUID) throws {
        for photo in photos { try add(contentsOf: url(of: photo, in: source), to: id) }
    }

    func delete(_ id: UUID) throws { try FileManager.default.removeItem(at: folder(id)) }
}
