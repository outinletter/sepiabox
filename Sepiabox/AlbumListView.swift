import SwiftUI
import UniformTypeIdentifiers

struct AlbumListView: View {
    @Environment(AlbumLibrary.self) private var library
    @State private var isNaming = false
    @State private var isImporting = false
    @State private var newTitle = ""
    @State private var pendingDelete: Album?
    @State private var renaming: Album?
    @State private var renamedTitle = ""
    @State private var search = ""
    @AppStorage("albumsAsList") private var asList = false
    @AppStorage("albumSize") private var size = AlbumSize.medium
    @State private var pinchStart: AlbumSize?
    @State private var isSelecting = false
    @State private var chosen: Set<UUID> = []

    private var albums: [Album] {
        search.isEmpty ? library.albums : library.albums.filter { $0.title.localizedStandardContains(search) }
    }

    var body: some View {
        dialogs(browser)
            .sensoryFeedback(.success, trigger: library.albums.count)
    }

    private var browser: some View {
        NavigationStack {
            Group {
                if asList { list } else { grid }
            }
            .simultaneousGesture(
                MagnifyGesture()
                    .onChanged { value in
                        let start = pinchStart ?? size
                        pinchStart = start
                        let steps = value.magnification > 1.3 ? 1 : value.magnification < 0.75 ? -1 : 0
                        size = AlbumSize(rawValue: start.rawValue + steps) ?? start
                    }
                    .onEnded { _ in pinchStart = nil }
            )
            .sensoryFeedback(.selection, trigger: size)
            .sensoryFeedback(.selection, trigger: chosen)
            .overlay {
                if library.isWorking {
                    ProgressView().controlSize(.large)
                } else if library.albums.isEmpty {
                    ContentUnavailableView("No Albums", systemImage: "photo.stack",
                        description: Text("Create an album, or share photos from the Photos app to Sepiabox."))
                }
            }
            .navigationTitle(isSelecting ? String(localized: "\(chosen.count) selected") : "Sepiabox")
            .searchable(text: $search, prompt: "Search Albums")
            .navigationDestination(for: UUID.self) { AlbumView(albumID: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Link(destination: URL(string: "https://outinletter.github.io/privacy-policy/sepiabox.html")!) {
                        Label("Privacy Policy", systemImage: "hand.raised")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if !library.albums.isEmpty {
                        Button(isSelecting ? "Done" : "Select") {
                            isSelecting.toggle()
                            chosen = []
                        }
                    }
                    Button(asList ? "Show as Grid" : "Show as List",
                           systemImage: asList ? "square.grid.2x2" : "list.bullet") { asList.toggle() }
                    Button("Album Size", systemImage: "square.resize") {
                        size = AlbumSize(rawValue: (size.rawValue + 1) % AlbumSize.allCases.count) ?? .medium
                    }
                    .accessibilityValue(Text(size.title))
                    Button("Open Album File", systemImage: "square.and.arrow.down") { isImporting = true }
                    Button("New Album", systemImage: "plus") { isNaming = true }
                        .keyboardShortcut("n")
                }
            }
            .toolbar {
                if isSelecting {
                    ToolbarItemGroup(placement: .bottomBar) {
                        let all = Set(albums.map(\.id))
                        Button(chosen == all ? "Deselect All" : "Select All") { chosen = chosen == all ? [] : all }
                        Spacer()
                        ShareLink(item: AlbumFile(albums: albums.filter { chosen.contains($0.id) },
                                                  repository: library.repository),
                                  preview: SharePreview(String(localized: "Sepiabox Albums"))) {
                            Label("Share Albums", systemImage: "square.and.arrow.up")
                        }
                        .disabled(chosen.isEmpty)
                    }
                }
            }
            .fileImporter(isPresented: $isImporting, allowedContentTypes: [.sepiabox]) { result in
                if case .success(let url) = result { Task { await library.importArchive(url) } }
            }
        }
    }

    private func dialogs(_ content: some View) -> some View {
        content
            .alert("New Album", isPresented: $isNaming) {
                TextField("Title", text: $newTitle)
                Button("Cancel", role: .cancel) { newTitle = "" }
                Button("Create") {
                    let title = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    newTitle = ""
                    if !title.isEmpty { library.perform { _ = try $0.create(title: title) } }
                }
            }
            .alert("Rename Album", isPresented: Binding(
                get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { album in
                TextField("Title", text: $renamedTitle)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    let title = renamedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !title.isEmpty { library.perform { try $0.rename(album.id, to: title) } }
                }
            }
            .confirmationDialog("Delete this album and its photos?", isPresented: Binding(
                get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                titleVisibility: .visible, presenting: pendingDelete) { album in
                Button("Delete Album", role: .destructive) { library.perform { try $0.delete(album.id) } }
            }
            .alert("Error", isPresented: Binding(
                get: { library.errorMessage != nil }, set: { if !$0 { library.errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(library.errorMessage ?? "")
            }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: size.gridWidth), spacing: 16)], spacing: 20) {
                ForEach(albums) { album in
                    link(album) { cell(album) }
                        .buttonStyle(.plain)
                        .contextMenu { actions(album) }
                }
            }
            .padding()
        }
    }

    private var list: some View {
        List(albums) { album in
            link(album) {
                HStack(spacing: 12) {
                    Color.secondary.opacity(0.15)
                        .frame(width: size.rowSide, height: size.rowSide)
                        .overlay {
                            if let cover = album.cover {
                                Thumbnail(url: library.repository.url(of: cover, in: album), maxPixel: size.rowSide * 3)
                            }
                        }
                        .clipShape(.rect(cornerRadius: 8))
                    VStack(alignment: .leading) {
                        Text(album.title).font(.headline)
                        Text("\(album.photos.count) photos").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Delete Album", systemImage: "trash") { pendingDelete = album }.tint(.red)
            }
            .swipeActions(edge: .leading) {
                Button("Rename Album", systemImage: "pencil") { startRename(album) }.tint(.orange)
            }
            .contextMenu { actions(album) }
        }
        .listStyle(.plain)
    }

    /// Opens the album, or in selection mode ticks it for sharing.
    @ViewBuilder
    private func link(_ album: Album, @ViewBuilder label: () -> some View) -> some View {
        if isSelecting {
            Button { chosen.formSymmetricDifference([album.id]) } label: {
                label().overlay(alignment: .topTrailing) {
                    Image(systemName: chosen.contains(album.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, chosen.contains(album.id) ? Color.accentColor : .white)
                        .shadow(radius: 2)
                        .padding(6)
                }
                .contentShape(.rect)
            }
            .accessibilityAddTraits(chosen.contains(album.id) ? .isSelected : [])
        } else {
            NavigationLink(value: album.id, label: label)
        }
    }

    @ViewBuilder
    private func actions(_ album: Album) -> some View {
        if !album.photos.isEmpty {
            ShareLink(item: AlbumFile(album: album, repository: library.repository),
                      preview: SharePreview(album.title)) {
                Label("Share Album", systemImage: "square.and.arrow.up")
            }
        }
        Button("Rename Album", systemImage: "pencil") { startRename(album) }
        Divider()
        Button("Delete Album", systemImage: "trash", role: .destructive) { pendingDelete = album }
    }

    private func startRename(_ album: Album) {
        renamedTitle = album.title
        renaming = album
    }

    private func cell(_ album: Album) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.secondary.opacity(0.15)
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    if let cover = album.cover {
                        Thumbnail(url: library.repository.url(of: cover, in: album),
                                  maxPixel: size == .large ? 1200 : 600)
                            .id(size)
                    } else {
                        Image(systemName: "photo").font(.largeTitle).foregroundStyle(.secondary)
                    }
                }
                .clipShape(.rect(cornerRadius: 12))
            Text(album.title).font(.headline).lineLimit(1)
            Text("\(album.photos.count) photos").font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

enum AlbumSize: Int, CaseIterable, Identifiable {
    case small, medium, large

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        }
    }

    /// Minimum column width: about three, two and one columns on an iPhone in portrait.
    var gridWidth: CGFloat {
        switch self {
        case .small: 100
        case .medium: 150
        case .large: 300
        }
    }

    var rowSide: CGFloat {
        switch self {
        case .small: 44
        case .medium: 60
        case .large: 96
        }
    }
}
