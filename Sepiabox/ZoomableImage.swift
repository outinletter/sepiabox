import SwiftUI
import UIKit

/// Pinch and double-tap zoom, single tap, and swipe down to close, like the system Photos app.
struct ZoomableImage: UIViewRepresentable {
    let url: URL
    let onTap: () -> Void
    let onSwipeDown: () -> Void

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView() }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        view.onTap = onTap
        view.onSwipeDown = onSwipeDown
        view.load(url)
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    var onTap: () -> Void = {}
    var onSwipeDown: () -> Void = {}
    private let imageView = UIImageView()
    private let closePan = UIPanGestureRecognizer()
    private var url: URL?
    private var laidOutSize = CGSize.zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        maximumZoomScale = 5
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = true
        imageView.accessibilityLabel = String(localized: "Photo")
        imageView.accessibilityTraits = .image
        addSubview(imageView)

        let double = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        double.numberOfTapsRequired = 2
        let single = UITapGestureRecognizer(target: self, action: #selector(tapped))
        single.require(toFail: double)
        closePan.addTarget(self, action: #selector(panned))
        [double, single, closePan].forEach(addGestureRecognizer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func load(_ url: URL) {
        guard url != self.url else { return }
        self.url = url
        Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { Thumbnail.load(url, 3600) }.value
            guard let self, self.url == url, let image else { return }
            imageView.image = UIImage(cgImage: image)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != laidOutSize else { return }
        laidOutSize = bounds.size
        zoomScale = 1
        imageView.frame = CGRect(origin: .zero, size: bounds.size)
        contentSize = bounds.size
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    override func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
        if gesture === closePan {
            let velocity = closePan.velocity(in: self)
            return zoomScale <= 1 && velocity.y > abs(velocity.x) * 1.5
        }
        // At normal size let the pager own horizontal swipes.
        if gesture === panGestureRecognizer && zoomScale <= 1 { return false }
        return super.gestureRecognizerShouldBegin(gesture)
    }

    @objc private func panned() {
        let offset = max(0, closePan.translation(in: superview).y)
        switch closePan.state {
        case .changed:
            transform = CGAffineTransform(translationX: 0, y: offset)
        case .ended where offset > 120:
            onSwipeDown()
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: 0.2) { self.transform = .identity }
        default:
            break
        }
    }

    @objc private func tapped() { onTap() }

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        let animated = !UIAccessibility.isReduceMotionEnabled
        if zoomScale > 1 {
            setZoomScale(1, animated: animated)
        } else {
            let point = gesture.location(in: imageView)
            let size = CGSize(width: bounds.width / 2.5, height: bounds.height / 2.5)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: animated)
        }
    }
}
