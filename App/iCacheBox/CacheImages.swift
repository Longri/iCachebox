import CacheboxCore
import ImageIO
import SwiftUI
import UIKit

/// Reads the downloaded image files and keeps a few of them in memory.
///
/// Thumbnails are built with ImageIO, so that a 2 MB log image does not sit in memory at full size just to
/// be shown 90 points wide.
@MainActor
final class CacheImageCache {
    static let shared = CacheImageCache()

    private let cache = NSCache<NSString, UIImage>()

    private init() {
        cache.countLimit = 120
    }

    /// The image of a file, as a thumbnail of `maxPixel` or, with `nil`, in full.
    func image(at url: URL, maxPixel: CGFloat?) async -> UIImage? {
        let key = "\(url.path)#\(maxPixel.map { String(Int($0)) } ?? "full")" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
            guard let maxPixel else {
                return CGImageSourceCreateImageAtIndex(source, 0, nil).map { UIImage(cgImage: $0) }
            }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
                .map { UIImage(cgImage: $0) }
        }.value
        if let image { cache.setObject(image, forKey: key) }
        return image
    }

    func forget() { cache.removeAllObjects() }
}

/// One image of a cache in a list or a grid. An image that is not downloaded yet shows its placeholder;
/// it is fetched when the user opens it, not by itself.
struct CacheImageThumbnail: View {
    let image: CacheImage
    let side: CGFloat

    @Environment(AppState.self) private var state
    @State private var picture: UIImage?

    var body: some View {
        ZStack {
            if let picture {
                Image(uiImage: picture)
                    .resizable()
                    .scaledToFill()
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: image.isDownloaded ? "photo" : "arrow.down.circle")
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
        .accessibilityLabel(image.title.isEmpty ? "Bild" : image.title)
        .task(id: image.fileName) { await load() }
    }

    private func load() async {
        guard let url = state.web.images.fileURL(image) else {
            picture = nil
            return
        }
        picture = await CacheImageCache.shared.image(at: url, maxPixel: side * 3)
    }
}

/// Full screen view of the images of a cache: swipe from one to the next, pinch or double tap to zoom.
struct CacheImageGallery: View {
    let images: [CacheImage]
    @State var index: Int

    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss
    /// Images that were fetched while the gallery is open, by image id.
    @State private var fetched: [String: String] = [:]
    @State private var showsBars = true

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                TabView(selection: $index) {
                    ForEach(Array(images.enumerated()), id: \.offset) { position, image in
                        GalleryPage(image: current(image), onTap: { showsBars.toggle() })
                            .tag(position)
                    }
                }
                // The dots belong to the caption and are drawn with it, so the page style draws none.
                .tabViewStyle(.page(indexDisplayMode: .never))
                .background(.black)
                .ignoresSafeArea(edges: .bottom)
                bars
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(showsBars ? .visible : .hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fertig") { dismiss() } }
                if let url = URL(string: images[safe: index]?.url ?? "") {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                    }
                }
            }
            .task(id: index) { await fetchIfNeeded() }
        }
    }

    private var title: String {
        images.count > 1 ? "Bild \(index + 1) von \(images.count)" : "Bild"
    }

    /// Title, description and page dots over the lower edge of the image.
    @ViewBuilder
    private var bars: some View {
        if showsBars {
            VStack(spacing: 8) {
                if let image = images[safe: index], !(image.title.isEmpty && image.detail.isEmpty) {
                    VStack(spacing: 2) {
                        if !image.title.isEmpty {
                            Text(image.title).font(.subheadline.weight(.semibold))
                        }
                        if !image.detail.isEmpty { Text(image.detail).font(.caption) }
                    }
                    .multilineTextAlignment(.center)
                    // the ZStack offers the bars the whole height, so the text has to ask for its own
                    .fixedSize(horizontal: false, vertical: true)
                }
                if images.count > 1 {
                    HStack(spacing: 7) {
                        ForEach(images.indices, id: \.self) { position in
                            Circle()
                                .fill(.white.opacity(position == index ? 1 : 0.35))
                                .frame(width: 7, height: 7)
                        }
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            // the padding first, else the box is wider than the screen and the text runs off its edge
            .frame(maxWidth: .infinity)
            .background(.black.opacity(0.6))
        }
    }

    /// The image with the file name of a download that happened while the gallery is open.
    private func current(_ image: CacheImage) -> CacheImage {
        guard let fileName = fetched[image.id] else { return image }
        var copy = image
        copy.fileName = fileName
        return copy
    }

    /// Fetches the image the user is looking at, if it is not on the device yet.
    private func fetchIfNeeded() async {
        guard let image = images[safe: index], !current(image).isDownloaded else { return }
        if let fileName = await state.downloadImage(image) { fetched[image.id] = fileName }
    }
}

/// One page of the gallery: the image, or what is in its way.
private struct GalleryPage: View {
    let image: CacheImage
    let onTap: () -> Void

    @Environment(AppState.self) private var state
    @State private var picture: UIImage?
    @State private var isLoading = true

    var body: some View {
        Group {
            if let picture {
                ZoomableImage(image: picture, onTap: onTap)
            } else if isLoading {
                ProgressView().tint(.white)
            } else {
                ContentUnavailableView("Bild nicht geladen", systemImage: "photo.badge.exclamationmark",
                                       description: Text("Das Bild konnte nicht von geocaching.com "
                                                         + "geholt werden."))
                .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
        .task(id: image.fileName) { await load() }
    }

    private func load() async {
        guard let url = state.web.images.fileURL(image) else {
            picture = nil
            isLoading = !image.isDownloaded
            return
        }
        picture = await CacheImageCache.shared.image(at: url, maxPixel: nil)
        isLoading = false
    }
}

/// An image that can be zoomed and pushed around: a `UIScrollView`, because SwiftUI's gestures give no
/// scrolling beyond the edge and no double tap back to the whole image.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage
    let onTap: () -> Void

    func makeUIView(context: Context) -> ZoomScrollView {
        let scrollView = ZoomScrollView()
        scrollView.delegate = context.coordinator
        scrollView.maximumZoomScale = 8
        scrollView.minimumZoomScale = 1
        scrollView.bouncesZoom = true
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.backgroundColor = .black
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.imageView.image = image
        context.coordinator.scrollView = scrollView

        let doubleTap = UITapGestureRecognizer(target: context.coordinator,
                                               action: #selector(Coordinator.doubleTapped(_:)))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)
        let singleTap = UITapGestureRecognizer(target: context.coordinator,
                                               action: #selector(Coordinator.tapped))
        singleTap.require(toFail: doubleTap)
        scrollView.addGestureRecognizer(singleTap)
        return scrollView
    }

    func updateUIView(_ scrollView: ZoomScrollView, context: Context) {
        context.coordinator.onTap = onTap
        if scrollView.imageView.image !== image {
            scrollView.imageView.image = image
            scrollView.zoomScale = 1
            scrollView.setNeedsLayout()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator: NSObject, UIScrollViewDelegate {
        weak var scrollView: ZoomScrollView?
        var onTap: (() -> Void)?

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            (scrollView as? ZoomScrollView)?.imageView
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? ZoomScrollView)?.centreImage()
        }

        @objc func doubleTapped(_ gesture: UITapGestureRecognizer) {
            guard let scrollView = gesture.view as? ZoomScrollView else { return }
            if scrollView.zoomScale > scrollView.minimumZoomScale {
                scrollView.setZoomScale(scrollView.minimumZoomScale, animated: true)
            } else {
                // zoom in on the spot that was tapped
                let point = gesture.location(in: scrollView.imageView)
                let scale = min(scrollView.maximumZoomScale, 3)
                let size = CGSize(width: scrollView.bounds.width / scale,
                                  height: scrollView.bounds.height / scale)
                scrollView.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                           width: size.width, height: size.height), animated: true)
            }
        }

        @objc func tapped() { onTap?() }
    }
}

/// Keeps the image at the size of the view as long as it is not zoomed, and centred while it is smaller
/// than the view. `layoutSubviews` and not the representable, because SwiftUI hands the view over before
/// it knows how large it will be.
final class ZoomScrollView: UIScrollView {
    let imageView = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFit
        imageView.isUserInteractionEnabled = true
        addSubview(imageView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        if zoomScale == minimumZoomScale {
            imageView.frame = CGRect(origin: .zero, size: bounds.size)
            contentSize = bounds.size
        }
        centreImage()
    }

    func centreImage() {
        let extraX = max(0, (bounds.width - imageView.frame.width) / 2)
        let extraY = max(0, (bounds.height - imageView.frame.height) / 2)
        contentInset = UIEdgeInsets(top: extraY, left: extraX, bottom: extraY, right: extraX)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
