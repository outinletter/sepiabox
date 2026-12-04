import SwiftUI
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? [])
            .flatMap { $0.attachments ?? [] }
            .filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        let host = UIHostingController(rootView: ShareView(providers: providers,
            done: { [weak self] in self?.extensionContext?.completeRequest(returningItems: nil) },
            cancel: { [weak self] in self?.extensionContext?.cancelRequest(withError: CocoaError(.userCancelled)) }))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }
}

struct ShareView: View {
    let providers: [NSItemProvider]
    let done: () -> Void
    let cancel: () -> Void
    private let repository = AlbumRepository()
    @State private var albums: [Album] = []
    @State private var newTitle = ""
    @State private var progress: Int?
    @State private var failed = false

    private var trimmed: String { newTitle.trimmingCharacters(in: .whitespacesAndNewlines) }
    @State private var previews: [CGImage] = []
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    /// iPhone in landscape: too short to stack the preview above the albums.
    private var isShort: Bool { verticalSizeClass == .compact }

    var body: some View {
        NavigationStack {
            HStack(spacing: 0) {
                if isShort {
                    previewStack
                        .frame(width: 200)
                        .frame(maxHeight: .infinity)
                        .accessibilityHidden(true)
                }
                albumList
            }
            .background(Color(.systemGroupedBackground))
            .disabled(progress != nil)
            .overlay {
                if let progress {
                    ProgressView(value: Double(progress), total: Double(max(providers.count, 1)))
                        .padding(32)
                        .background(.regularMaterial, in: .rect(cornerRadius: 16))
                        .padding()
                }
            }
            .navigationTitle("\(providers.count) photos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: cancel).disabled(progress != nil)
                }
            }
            .alert("Could not save every photo. Check free storage and try again.", isPresented: $failed) {
                Button("OK", role: .cancel, action: done)
            }
        }
        .onAppear { albums = repository.albums() }
        .task { await loadPreviews() }
    }

    private var albumList: some View {
        List {
            if !isShort {
                Section {
                    previewStack
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                        .accessibilityHidden(true)
                }
            }
            Section("New Album") {
                HStack(spacing: 12) {
                    Image(systemName: "rectangle.stack.badge.plus")
                        .font(.title2)
                        .foregroundStyle(.tint)
                    TextField("Album name", text: $newTitle)
                        .submitLabel(.done)
                        .onSubmit { if !trimmed.isEmpty { save(to: nil) } }
                    Button("Save") { save(to: nil) }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .disabled(trimmed.isEmpty)
                }
                .frame(minHeight: 44)
            }
            if !albums.isEmpty {
                Section("Add to Album") {
                    ForEach(albums) { row($0) }
                }
            }
        }
        .listSectionSpacing(.compact)
    }

    /// The photos being saved, fanned out like a small pile of prints.
    private var previewStack: some View {
        ZStack {
            if previews.isEmpty {
                Image(systemName: "photo.stack").font(.system(size: 56)).foregroundStyle(.secondary)
            }
            ForEach(Array(previews.enumerated().reversed()), id: \.offset) { index, image in
                Color.clear
                    .frame(width: 128, height: 128)
                    .overlay { Image(decorative: image, scale: 1).resizable().scaledToFill() }
                    .clipShape(.rect(cornerRadius: 8))
                    .padding(6)
                    .background(.white, in: .rect(cornerRadius: 12))
                    .shadow(radius: 6, y: 3)
                    .rotationEffect(.degrees(Double([0, -9, 9][index])))
            }
        }
        .frame(height: 170)
    }

    private func row(_ album: Album) -> some View {
        Button { save(to: album.id) } label: {
            HStack(spacing: 12) {
                Color.secondary.opacity(0.15)
                    .frame(width: 56, height: 56)
                    .overlay {
                        if let cover = album.cover {
                            Thumbnail(url: repository.url(of: cover, in: album), maxPixel: 168)
                        } else {
                            Image(systemName: "photo").foregroundStyle(.secondary)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(album.title).font(.body.weight(.medium)).foregroundStyle(.primary)
                    Text("\(album.photos.count) photos").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(.tint)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func loadPreviews() async {
        for provider in providers.prefix(3) {
            let image: CGImage? = await withCheckedContinuation { continuation in
                _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, _ in
                    continuation.resume(returning: url.flatMap { Thumbnail.load($0, 400) })
                }
            }
            if let image { previews.append(image) }
        }
    }

    private func save(to existing: UUID?) {
        progress = 0
        Task {
            do {
                let id = try existing ?? repository.create(title: trimmed).id
                // One at a time: share extensions have a small memory limit.
                for (index, provider) in providers.enumerated() {
                    try await copy(provider, to: id)
                    progress = index + 1
                }
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                done()
            } catch {
                progress = nil
                failed = true
            }
        }
    }

    private func copy(_ provider: NSItemProvider, to id: UUID) async throws {
        let repository = repository
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { url, error in
                continuation.resume(with: Result {
                    guard let url else { throw error ?? CocoaError(.fileReadUnknown) }
                    try repository.add(Data(contentsOf: url, options: .mappedIfSafe), to: id)
                })
            }
        }
    }
}
