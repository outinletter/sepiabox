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

    static func write(_ album: Album, from repository: AlbumRepository) throws -> URL {
        let photos = try album.photos.map { name in
            let url = repository.url(of: name, in: album)
            return Photo(fileExtension: url.pathExtension, data: removingLocation(try Data(contentsOf: url)))
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let safe = album.title.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        let file = URL.temporaryDirectory.appending(path: "\(safe.prefix(60)).sepiabox")
        try encoder.encode(AlbumArchive(title: album.title, photos: photos)).write(to: file, options: .atomic)
        return file
    }

    static func read(_ url: URL, into repository: AlbumRepository) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let archive = try PropertyListDecoder().decode(AlbumArchive.self, from: Data(contentsOf: url))
        let album = try repository.create(title: archive.title)
        do {
            for photo in archive.photos { try repository.add(photo.data, to: album.id) }
        } catch {
            try? repository.delete(album.id)
            throw error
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
    let album: Album
    let repository: AlbumRepository

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .sepiabox) { file in
            SentTransferredFile(try AlbumArchive.write(file.album, from: file.repository))
        }
    }
}
