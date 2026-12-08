import Foundation
import ImageIO
import UniformTypeIdentifiers
import CoreTransferable

extension UTType {
    static let sepiabox = UTType(exportedAs: "com.addvalue.sepiabox.album")
}

/// A whole album in one file, so it can be sent by AirDrop, Messages or Mail without a server.
struct AlbumArchive: Codable {
    struct Photo: Codable {
        var fileExtension: String
        var data: Data
    }
    var version = 1
    var title: String
    var photos: [Photo]
    /// Set when the file holds several albums at once; title and photos are then unused.
    var albums: [AlbumArchive]?

    private static func pack(_ album: Album, from repository: AlbumRepository) throws -> AlbumArchive {
        let photos = try album.photos.map { name in
            let url = repository.url(of: name, in: album)
            return Photo(fileExtension: url.pathExtension, data: removingLocation(try Data(contentsOf: url)))
        }
        return AlbumArchive(title: album.title, photos: photos)
    }

    static func write(_ albums: [Album], from repository: AlbumRepository) throws -> URL {
        let archive = albums.count == 1
            ? try pack(albums[0], from: repository)
            : AlbumArchive(version: 2, title: "", photos: [], albums: try albums.map { try pack($0, from: repository) })
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let name = albums.count == 1 ? albums[0].title : String(localized: "Sepiabox Albums")
        let safe = name.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        let file = URL.temporaryDirectory.appending(path: "\(safe.prefix(60)).sepiabox")
        try encoder.encode(archive).write(to: file, options: .atomic)
        return file
    }

    static func read(_ url: URL, into repository: AlbumRepository) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let archive = try PropertyListDecoder().decode(AlbumArchive.self, from: Data(contentsOf: url))
        for item in archive.albums ?? [archive] {
            let album = try repository.create(title: item.title)
            do {
                for photo in item.photos { try repository.add(photo.data, to: album.id) }
            } catch {
                try? repository.delete(album.id)
                throw error
            }
        }
    }

    /// Shared copies must not reveal where a photo was taken.
    static func removingLocation(_ data: Data) -> Data {
        let output = NSMutableData()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source),
              let destination = CGImageDestinationCreateWithData(output, type, 1, nil)
        else { return data }
        CGImageDestinationAddImageFromSource(destination, source, 0,
            [kCGImagePropertyGPSDictionary: kCFNull as Any] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? output as Data : data
    }
}

struct AlbumFile: Transferable {
    let albums: [Album]
    let repository: AlbumRepository

    init(album: Album, repository: AlbumRepository) { self.init(albums: [album], repository: repository) }
    init(albums: [Album], repository: AlbumRepository) { self.albums = albums; self.repository = repository }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .sepiabox) { file in
            SentTransferredFile(try AlbumArchive.write(file.albums, from: file.repository))
        }
    }
}
