import CacheboxCore
import PhotosUI
import SwiftUI
import UIKit

// The pictures that go with a written log (Cachebox `EditDraft` has a camera button and keeps the pictures
// with the draft; it sends them over the official API). Here the picture is picked or taken, made smaller,
// written next to the draft, and hung on the log after it has been posted - see `GCWebLogImage`.

/// Makes a picture ready to go out: smaller, and a JPEG.
///
/// A photo off a phone is twelve megapixels and several megabytes; geocaching.com shows log pictures at
/// about 1024 px. Sending the original would cost minutes on a connection in the woods and buy nothing,
/// so it is scaled to `GCWebLogImage.maxPixels` on its long side. A picture that is already small enough
/// and already a JPEG goes out untouched.
enum LogImagePreparer {
    struct Prepared {
        var data: Data
        var ending: String
    }

    /// Reads the bytes of a picked file or photo and makes them ready.
    static func prepare(_ data: Data) -> Prepared? {
        let isJPEG = GCWebLogImage.mimeType(of: data) == "image/jpeg"
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height) * image.scale
        if isJPEG, longest <= CGFloat(GCWebLogImage.maxPixels), data.count <= GCWebLogImage.maxBytes {
            return Prepared(data: data, ending: "jpg")
        }
        guard let scaled = scale(image, to: CGFloat(GCWebLogImage.maxPixels)),
              var jpeg = scaled.jpegData(compressionQuality: GCWebLogImage.jpegQuality) else { return nil }
        // Should a picture still be over the limit, it goes round once more with harder compression
        // rather than being refused at the last step.
        if jpeg.count > GCWebLogImage.maxBytes, let smaller = scaled.jpegData(compressionQuality: 0.5) {
            jpeg = smaller
        }
        return Prepared(data: jpeg, ending: "jpg")
    }

    /// Scales so that the long side is at most `longest`, keeping the proportions. A picture that is
    /// already smaller is only redrawn (which is what turns a HEIC into something `jpegData` can write).
    private static func scale(_ image: UIImage, to longest: CGFloat) -> UIImage? {
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let factor = min(1, longest / max(pixels.width, pixels.height))
        let size = CGSize(width: (pixels.width * factor).rounded(), height: (pixels.height * factor).rounded())
        guard size.width >= 1, size.height >= 1 else { return nil }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

/// The camera, as a sheet. SwiftUI has no camera of its own, so this is `UIImagePickerController`.
struct CameraPicker: UIViewControllerRepresentable {
    let taken: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage,
               let data = image.jpegData(compressionQuality: 0.95) {
                parent.taken(data)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// Whether this device has a camera at all (the simulator has none).
enum Camera {
    static var isAvailable: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
}

// MARK: - Showing them

/// Small pictures out of the log folder, kept in memory so that a list does not read them again on every
/// scroll (`CacheImageCache` does the same for the downloaded ones).
@MainActor
final class LogImageCache {
    static let shared = LogImageCache()
    private let cache = NSCache<NSString, UIImage>()

    private init() { cache.countLimit = 120 }

    func thumbnail(at url: URL, maxPixel: CGFloat) async -> UIImage? {
        let key = "\(url.path)-\(Int(maxPixel))" as NSString
        if let image = cache.object(forKey: key) { return image }
        let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return nil
            }
            return UIImage(cgImage: cg)
        }.value
        if let image { cache.setObject(image, forKey: key) }
        return image
    }

    func forget() { cache.removeAllObjects() }
}

/// One picture of a log, as a small square.
struct LogImageThumbnail: View {
    let image: LogDraftImage
    var side: CGFloat = 72

    @State private var loaded: UIImage?

    var body: some View {
        ZStack {
            if let loaded {
                Image(uiImage: loaded)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.black.opacity(0.08)
                Image(systemName: "photo")
                    .foregroundStyle(Color.black.opacity(0.35))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.black.opacity(0.7), lineWidth: 1)
        }
        .overlay(alignment: .bottomTrailing) {
            // a cloud marks the pictures geocaching.com already has
            if image.isUploaded {
                Image(systemName: "checkmark.icloud.fill")
                    .font(.caption2)
                    .foregroundStyle(.white)
                    .padding(3)
                    .background(Circle().fill(Color.black.opacity(0.55)))
                    .padding(3)
            }
        }
        .task(id: image.fileName) { await load() }
    }

    private func load() async {
        let url = LogImageStore.documents().fileURL(image)
        loaded = await LogImageCache.shared.thumbnail(at: url, maxPixel: side * 3)
    }
}
