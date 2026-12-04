import SwiftUI
import ImageIO

struct PhotoInfoView: View {
    @Environment(\.dismiss) private var dismiss
    let url: URL

    var body: some View {
        NavigationStack {
            List {
                if let date = captureDate {
                    LabeledContent("Date Taken", value: date.formatted(date: .long, time: .shortened))
                }
                if let size = pixelSize {
                    LabeledContent("Dimensions", value: size)
                }
                if let bytes = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    LabeledContent("File Size", value: Int64(bytes).formatted(.byteCount(style: .file)))
                }
                LabeledContent("Format", value: url.pathExtension.uppercased())
            }
            .navigationTitle("Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }

    private var captureDate: Date? {
        guard let text = PhotoSort.captureDate(of: url) else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return formatter.date(from: text)
    }

    private var pixelSize: String? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        // Orientations 5...8 are rotated a quarter turn.
        let rotated = (properties[kCGImagePropertyOrientation] as? Int ?? 1) >= 5
        return rotated ? "\(height) × \(width)" : "\(width) × \(height)"
    }
}
