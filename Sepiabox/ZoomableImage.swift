import SwiftUI
import UIKit

/// Pinch and double-tap zoom, single tap, and swipe down to close, like the system Photos app.
struct ZoomableImage: UIViewRepresentable {
    let url: URL
    let onTap: () -> Void
    let onSwipeDown: () -> Void
    var onSwipeUp: () -> Void = {}

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView() }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        view.onTap = onTap
        view.onSwipeDown = onSwipeDown
        view.onSwipeUp = onSwipeUp
        view.load(url)
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    var onTap: () -> Void = {}
    var onSwipeDown: () -> Void = {}
    var onSwipeUp: () -> Void = {}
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

        // Full-size photos are large: drop them in the background or under memory pressure.
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(unloadImage), name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(unloadImage), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        center.addObserver(self, selector: #selector(reloadImage), name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    func load(_ url: URL) {
        guard url != self.url else { return }
        self.url = url
        Task { [weak self] in
            let image = await Task.detached(priority: .userInitiated) { Thumbnail.load(url, 2400) }.value
            guard let self, self.url == url, let image else { return }
            imageView.image = UIImage(cgImage: image)
        }
    }

    @objc private func unloadImage() { imageView.image = nil }

    @objc private func reloadImage() {
        guard let url, imageView.image == nil else { return }
        self.url = nil
        load(url)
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
            return zoomScale <= 1 && abs(velocity.y) > abs(velocity.x) * 1.5
        }
        // At normal size let the pager own horizontal swipes.
        if gesture === panGestureRecognizer && zoomScale <= 1 { return false }
        return super.gestureRecognizerShouldBegin(gesture)
    }

    /// Like Photos: dragging down shrinks the photo under the finger and closes; dragging up opens Info.
    @objc private func panned() {
        let move = closePan.translation(in: superview)
        switch closePan.state {
        case .changed:
            if move.y >= 0 {
                let scale = max(0.6, 1 - move.y / 900)
                transform = CGAffineTransform(translationX: move.x, y: move.y).scaledBy(x: scale, y: scale)
            } else {
                transform = CGAffineTransform(translationX: 0, y: move.y / 3)
            }
        case .ended where move.y > 120 || closePan.velocity(in: superview).y > 900:
            onSwipeDown()
        case .ended where move.y < -80 || closePan.velocity(in: superview).y < -700:
            onSwipeUp()
            fallthrough
        case .ended, .cancelled, .failed:
            UIView.animate(withDuration: 0.25, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
                self.transform = .identity
            }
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
