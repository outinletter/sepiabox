import SwiftUI
import ImageIO

struct Thumbnail: View {
    let url: URL
    var maxPixel: CGFloat = 400
    var fill = true
    @State private var image: CGImage?

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .aspectRatio(contentMode: fill ? .fill : .fit)
            } else {
                Color.secondary.opacity(0.15)
            }
        }
        .task(id: url) {
            let url = url, maxPixel = maxPixel
            image = await Task.detached(priority: .userInitiated) { Self.load(url, maxPixel) }.value
        }
    }

    nonisolated static func load(_ url: URL, _ maxPixel: CGFloat) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
