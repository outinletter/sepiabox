import SwiftUI

struct PhotoViewer: View {
    @Environment(AlbumLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    let albumID: UUID
    @State var selected: String
    @State private var showsChrome = true
    @State private var confirmsDelete = false
    @State private var showsInfo = false
    @State private var shared: SharedFiles?
    @AppStorage("photoSort") private var sort = PhotoSort.addedOldest

    private var album: Album? { library.albums.first { $0.id == albumID } }

    var body: some View {
        NavigationStack {
            if let album {
                let photos = library.photos(of: album, sortedBy: sort)
                TabView(selection: $selected) {
                    ForEach(photos, id: \.self) { photo in
                        ZoomableImage(url: library.repository.url(of: photo, in: album),
                                      onTap: { showsChrome.toggle() },
                                      onSwipeDown: { dismiss() },
                                      onSwipeUp: { showsInfo = true })
                            .ignoresSafeArea()
                            .tag(photo)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .ignoresSafeArea()
                .background(Color.black)
                .safeAreaInset(edge: .bottom) {
                    if showsChrome { filmstrip(album) }
                }
                .navigationTitle("\((photos.firstIndex(of: selected) ?? 0) + 1) of \(photos.count)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "chevron.backward") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("Share", systemImage: "square.and.arrow.up") {
                            shared = library.shareCopies(of: [selected], in: album)
                        }
                        Spacer()
                        Button("Info", systemImage: "info.circle") { showsInfo = true }
                            .keyboardShortcut("i")
                        Spacer()
                        Button("Remove Photo", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                            .keyboardShortcut(.delete, modifiers: [])
                    }
                }
                .toolbar(showsChrome ? .visible : .hidden, for: .navigationBar, .bottomBar)
                .statusBarHidden(!showsChrome)
                .confirmationDialog("Remove this photo from the album?", isPresented: $confirmsDelete,
                                    titleVisibility: .visible) {
                    Button("Remove Photo", role: .destructive) { removeSelected(from: album) }
                }
                .sheet(isPresented: $showsInfo) {
                    PhotoInfoView(url: library.repository.url(of: selected, in: album))
                }
                .sheet(item: $shared) { ActivityView(urls: $0.urls) }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func filmstrip(_ album: Album) -> some View {
        let photos = library.photos(of: album, sortedBy: sort)
        return Filmstrip(
            urls: photos.map { library.repository.url(of: $0, in: album) },
            index: Binding(
                get: { photos.firstIndex(of: selected) ?? 0 },
                set: { if photos.indices.contains($0) { selected = photos[$0] } }))
            .frame(height: 56)
    }

    private func removeSelected(from album: Album) {
        let photos = library.photos(of: album, sortedBy: sort)
        guard let index = photos.firstIndex(of: selected) else { return }
        let removed = selected
        let remaining = photos.filter { $0 != removed }
        if remaining.isEmpty { dismiss() } else { selected = remaining[min(index, remaining.count - 1)] }
        library.perform { try $0.remove(photo: removed, from: albumID) }
    }
}
