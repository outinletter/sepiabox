import SwiftUI
import UIKit

/// The thumbnail strip under a photo. Scrolling it changes the photo, like the system Photos app.
struct Filmstrip: UIViewRepresentable {
    let urls: [URL]
    @Binding var index: Int

    func makeUIView(context: Context) -> FilmstripView { FilmstripView() }

    func updateUIView(_ view: FilmstripView, context: Context) {
        view.onSelect = { index = $0 }
        view.update(urls: urls, index: index)
    }
}

final class FilmstripView: UICollectionView, UICollectionViewDataSource, UICollectionViewDelegate {
    var onSelect: (Int) -> Void = { _ in }
    private var urls: [URL] = []
    private var current = 0
    private var laidOutWidth: CGFloat = 0
    private let feedback = UISelectionFeedbackGenerator()
    private static let item = CGSize(width: 36, height: 52)

    init() {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.itemSize = Self.item
        layout.minimumLineSpacing = 2
        super.init(frame: .zero, collectionViewLayout: layout)
        backgroundColor = .clear
        showsHorizontalScrollIndicator = false
        decelerationRate = .fast
        dataSource = self
        delegate = self
        register(FilmstripCell.self, forCellWithReuseIdentifier: "photo")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func update(urls: [URL], index: Int) {
        let changed = urls != self.urls
        let moved = index != current
        self.urls = urls
        current = index
        if changed { reloadData() }
        // While the finger is on the strip, the strip leads and must not be repositioned.
        if (changed || moved) && !isUserScrolling {
            center(animated: !changed && !UIAccessibility.isReduceMotionEnabled)
        }
    }

    private var isUserScrolling: Bool { isTracking || isDragging || isDecelerating }
    private var step: CGFloat { Self.item.width + 2 }

    private func center(animated: Bool) {
        guard bounds.width > 0, urls.indices.contains(current) else { return }
        layoutIfNeeded()
        setContentOffset(CGPoint(x: CGFloat(current) * step - contentInset.left, y: 0), animated: animated)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width != laidOutWidth else { return }
        laidOutWidth = bounds.width
        let side = (bounds.width - Self.item.width) / 2
        contentInset = UIEdgeInsets(top: 0, left: side, bottom: 0, right: side)
        center(animated: false)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int { urls.count }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt path: IndexPath) -> UICollectionViewCell {
        let cell = dequeueReusableCell(withReuseIdentifier: "photo", for: path) as! FilmstripCell
        cell.load(urls[path.item])
        cell.accessibilityLabel = String(localized: "Photo") + " \(path.item + 1)"
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt path: IndexPath) {
        current = path.item
        center(animated: !UIAccessibility.isReduceMotionEnabled)
        onSelect(current)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard isUserScrolling, !urls.isEmpty else { return }
        let position = Int(((contentOffset.x + contentInset.left) / step).rounded())
        let index = min(max(position, 0), urls.count - 1)
        guard index != current else { return }
        current = index
        feedback.selectionChanged()
        onSelect(index)
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                   targetContentOffset target: UnsafeMutablePointer<CGPoint>) {
        let position = ((target.pointee.x + contentInset.left) / step).rounded()
        let index = min(max(position, 0), CGFloat(max(urls.count - 1, 0)))
        target.pointee.x = index * step - contentInset.left
    }
}

final class FilmstripCell: UICollectionViewCell {
    private let imageView = UIImageView()
    private var url: URL?

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFill
        imageView.clipsToBounds = true
        imageView.layer.cornerRadius = 4
        imageView.frame = contentView.bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.addSubview(imageView)
        isAccessibilityElement = true
        accessibilityTraits = .button
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func load(_ url: URL) {
        self.url = url
        imageView.image = nil
        imageView.backgroundColor = .darkGray
        Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { Thumbnail.load(url, 160) }.value
            guard let self, self.url == url, let image else { return }
            imageView.image = UIImage(cgImage: image)
        }
    }
}
