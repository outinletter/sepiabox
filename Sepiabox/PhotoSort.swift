import Foundation
import ImageIO

enum PhotoSort: String, CaseIterable, Identifiable {
    case addedOldest, addedNewest, takenNewest, takenOldest

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .addedOldest: "Date Added (Oldest First)"
        case .addedNewest: "Date Added (Newest First)"
        case .takenNewest: "Date Taken (Newest First)"
        case .takenOldest: "Date Taken (Oldest First)"
        }
    }

    /// EXIF capture time, "yyyy:MM:dd HH:mm:ss", which sorts correctly as text.
    static func captureDate(of url: URL) -> String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        else { return nil }
        return exif[kCGImagePropertyExifDateTimeOriginal] as? String
    }
}

extension AlbumLibrary {
    /// Photos without a capture date go last, in the order they were added.
    func photos(of album: Album, sortedBy sort: PhotoSort) -> [String] {
        switch sort {
        case .addedOldest: return album.photos
        case .addedNewest: return album.photos.reversed()
        case .takenNewest, .takenOldest:
            let dated = album.photos.map { (name: $0, date: captureDate($0, in: album)) }
            let known = dated.filter { !$0.date.isEmpty }.sorted {
                sort == .takenNewest ? $0.date > $1.date : $0.date < $1.date
            }
            return (known + dated.filter { $0.date.isEmpty }).map(\.name)
        }
    }

    private func captureDate(_ photo: String, in album: Album) -> String {
        if let cached = captureDates[photo] { return cached }
        let date = PhotoSort.captureDate(of: repository.url(of: photo, in: album)) ?? ""
        captureDates[photo] = date
        return date
    }
}
