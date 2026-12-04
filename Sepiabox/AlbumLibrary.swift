import SwiftUI
import Observation

@MainActor @Observable
final class AlbumLibrary {
    let repository = AlbumRepository()
    private(set) var albums: [Album] = []
    var errorMessage: String?
    var isWorking = false
    @ObservationIgnored var captureDates: [String: String] = [:]

    func reload() { albums = repository.albums() }

    func perform(_ work: (AlbumRepository) throws -> Void) {
        do { try work(repository) } catch { report(error) }
        reload()
    }

    func report(_ error: Error) {
        errorMessage = String(localized: "Something went wrong. Check free storage and try again.")
            + "\n" + error.localizedDescription
    }

    func importArchive(_ url: URL) async {
        isWorking = true
        defer { isWorking = false; reload() }
        let repository = repository
        do {
            try await Task.detached { try AlbumArchive.read(url, into: repository) }.value
        } catch {
            errorMessage = String(localized: "This album file could not be opened. Ask the sender to share it again.")
        }
    }
}
