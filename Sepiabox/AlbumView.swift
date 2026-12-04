import SwiftUI
import PhotosUI

struct AlbumView: View {
    @Environment(AlbumLibrary.self) private var library
    let albumID: UUID
    @State private var selection: [PhotosPickerItem] = []
    @State private var isPicking = false
    @State private var viewing: String?
    @State private var isSelecting = false
    @State private var chosen: Set<String> = []
    @State private var confirmsDelete = false
    @State private var shared: SharedFiles?
    @AppStorage("gridColumns") private var columns = 3
    @AppStorage("gridSquare") private var square = true
    @State private var pinchStart: Int?
    @AppStorage("photoSort") private var sort = PhotoSort.addedOldest

    private static let columnRange = 1...7
    private var album: Album? { library.albums.first { $0.id == albumID } }

    var body: some View {
        ScrollView {
            if let album {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: columns), spacing: 2) {
                    ForEach(library.photos(of: album, sortedBy: sort), id: \.self) { cell($0, in: album) }
                }
                .animation(.snappy, value: columns)
            }
        }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    let start = pinchStart ?? columns
                    pinchStart = start
                    resize(to: Int((Double(start) / value.magnification).rounded()))
                }
                .onEnded { _ in pinchStart = nil }
        )
        .sensoryFeedback(.selection, trigger: columns)
        .sensoryFeedback(.selection, trigger: chosen)
        .overlay {
            if library.isWorking {
                ProgressView().controlSize(.large)
            } else if album?.photos.isEmpty == true {
                ContentUnavailableView {
                    Label("No Photos", systemImage: "photo")
                } description: {
                    Text("Tap Add Photos to fill this album.")
                } actions: {
                    Button("Add Photos") { isPicking = true }.buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle(isSelecting ? String(localized: "\(chosen.count) selected") : album?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
        .photosPicker(isPresented: $isPicking, selection: $selection, matching: .images)
        .onChange(of: selection) { _, items in
            guard !items.isEmpty else { return }
            selection = []
            Task { await add(items) }
        }
        .confirmationDialog("Remove the selected photos from the album?", isPresented: $confirmsDelete,
                            titleVisibility: .visible) {
            Button("Remove Photo", role: .destructive) { removeChosen() }
        }
        .sheet(item: $shared) { ActivityView(urls: $0.urls) }
        .fullScreenCover(item: Binding(get: { viewing.map(Selected.init) }, set: { viewing = $0?.id })) {
            PhotoViewer(albumID: albumID, selected: $0.id)
        }
    }

    private struct Selected: Identifiable { let id: String }

    private func cell(_ photo: String, in album: Album) -> some View {
        Button {
            if isSelecting { chosen.formSymmetricDifference([photo]) } else { viewing = photo }
        } label: {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    Thumbnail(url: library.repository.url(of: photo, in: album),
                              maxPixel: columns <= 2 ? 1200 : 400, fill: square)
                }
                .clipped()
                .contentShape(.rect)
                .overlay(alignment: .bottomTrailing) {
                    if isSelecting {
                        Image(systemName: chosen.contains(photo) ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, chosen.contains(photo) ? Color.accentColor : .white)
                            .shadow(radius: 2)
                            .padding(4)
                    }
                }
        }
        .accessibilityLabel("Photo")
        .accessibilityAddTraits(chosen.contains(photo) ? .isSelected : [])
        .contextMenu {
            Button("Set as Album Cover", systemImage: "photo.on.rectangle") {
                library.perform { try $0.setCover(photo, of: albumID) }
            }
            copyMenu([photo], from: album)
            Button("Share", systemImage: "square.and.arrow.up") {
                shared = library.shareCopies(of: [photo], in: album)
            }
            Button("Remove Photo", systemImage: "trash", role: .destructive) {
                library.perform { try $0.remove(photo: photo, from: albumID) }
            }
        }
    }

    @ViewBuilder
    private func copyMenu(_ photos: [String], from album: Album) -> some View {
        let others = library.albums.filter { $0.id != albumID }
        if !others.isEmpty {
            Menu("Copy to Album", systemImage: "rectangle.stack.badge.plus") {
                ForEach(others) { other in
                    Button(other.title) {
                        library.perform { try $0.copy(photos, from: album, to: other.id) }
                        isSelecting = false
                        chosen = []
                    }
                }
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        if let album {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !album.photos.isEmpty {
                    Button(isSelecting ? "Done" : "Select") {
                        isSelecting.toggle()
                        chosen = []
                    }
                }
                Menu("More", systemImage: "ellipsis.circle") {
                    Button("Add Photos", systemImage: "plus") { isPicking = true }
                        .keyboardShortcut("o")
                    Button("Zoom In", systemImage: "plus.magnifyingglass") { resize(to: columns - 1) }
                        .keyboardShortcut("+")
                        .disabled(columns <= Self.columnRange.lowerBound)
                    Button("Zoom Out", systemImage: "minus.magnifyingglass") { resize(to: columns + 1) }
                        .keyboardShortcut("-")
                        .disabled(columns >= Self.columnRange.upperBound)
                    Picker(selection: $sort) {
                        ForEach(PhotoSort.allCases) { Text($0.title).tag($0) }
                    } label: {
                        Label("Sort By", systemImage: "arrow.up.arrow.down")
                    }
                    .pickerStyle(.menu)
                    Toggle("Square Thumbnails", systemImage: "square.grid.3x3", isOn: $square)
                    if !album.photos.isEmpty {
                        ShareLink(item: AlbumFile(album: album, repository: library.repository),
                                  preview: SharePreview(album.title)) {
                            Label("Share Album", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            if isSelecting {
                ToolbarItemGroup(placement: .bottomBar) {
                    Button("Share", systemImage: "square.and.arrow.up") {
                        shared = library.shareCopies(of: library.photos(of: album, sortedBy: sort).filter(chosen.contains), in: album)
                    }
                    .disabled(chosen.isEmpty)
                    Spacer()
                    Button(chosen.count == album.photos.count ? "Deselect All" : "Select All") {
                        chosen = chosen.count == album.photos.count ? [] : Set(album.photos)
                    }
                    Spacer()
                    copyMenu(library.photos(of: album, sortedBy: sort).filter(chosen.contains), from: album)
                        .disabled(chosen.isEmpty)
                    Spacer()
                    Button("Remove Photo", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                        .disabled(chosen.isEmpty)
                }
            }
        }
    }

    private func resize(to count: Int) {
        columns = min(max(count, Self.columnRange.lowerBound), Self.columnRange.upperBound)
    }

    private func removeChosen() {
        let photos = chosen
        library.perform { repository in
            for photo in photos { try repository.remove(photo: photo, from: albumID) }
        }
        chosen = []
        isSelecting = false
    }

    private func add(_ items: [PhotosPickerItem]) async {
        library.isWorking = true
        defer { library.isWorking = false; library.reload() }
        do {
            for item in items {
                if let data = try await item.loadTransferable(type: Data.self) {
                    try library.repository.add(data, to: albumID)
                }
            }
        } catch {
            library.report(error)
        }
    }
}
