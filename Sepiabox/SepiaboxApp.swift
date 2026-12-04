import SwiftUI

@main
struct SepiaboxApp: App {
    @State private var library = AlbumLibrary()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            AlbumListView()
                .environment(library)
                .onOpenURL { url in Task { await library.importArchive(url) } }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active { library.reload() }
                }
        }
    }
}
