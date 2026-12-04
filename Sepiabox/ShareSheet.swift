import SwiftUI
import UIKit

struct SharedFiles: Identifiable {
    let id = UUID()
    let urls: [URL]
}

struct ActivityView: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: urls, applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

extension AlbumLibrary {
    /// Temporary copies without location data, ready for the system share sheet.
    func shareCopies(of photos: [String], in album: Album) -> SharedFiles? {
        do {
            let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let urls = try photos.map { photo in
                let data = try Data(contentsOf: repository.url(of: photo, in: album))
                let copy = folder.appending(path: photo)
                try AlbumArchive.removingLocation(data).write(to: copy)
                return copy
            }
            return SharedFiles(urls: urls)
        } catch {
            report(error)
            return nil
        }
    }
}
