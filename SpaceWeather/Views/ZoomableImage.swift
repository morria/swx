import SwiftUI
import UIKit

/// A full-screen viewer for one solar image, with pinch, pan and double-tap zoom.
struct SolarImageViewer: View {
    let image: SolarImage
    let refresh: Int
    @Environment(\.dismiss) private var dismiss
    @State private var picture: UIImage?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let picture {
                    ZoomableImage(image: picture)
                        .ignoresSafeArea()
                        .accessibilityLabel("\(image.title) image")
                        .accessibilityHint("Pinch or double-tap to zoom")
                } else if failed {
                    ContentUnavailableView("Image Unavailable", systemImage: "exclamationmark.triangle")
                } else {
                    ProgressView().tint(.white)
                }
            }
            .navigationTitle(image.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            guard let url = image.url(refresh: refresh),
                  let (data, _) = try? await URLSession.shared.data(from: url),
                  let loaded = UIImage(data: data) else {
                failed = true
                return
            }
            picture = loaded
        }
    }
}

/// Wraps a scroll view, which gives the same zoom and bounce as Photos.
struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView() }

    func updateUIView(_ view: ZoomScrollView, context: Context) {
        if view.image !== image { view.image = image }
    }
}

final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    private let imageView = UIImageView()
    private var fittedBounds = CGSize.zero

    var image: UIImage? {
        didSet {
            imageView.image = image
            fittedBounds = .zero
            setNeedsLayout()
        }
    }

    init() {
        super.init(frame: .zero)
        delegate = self
        maximumZoomScale = 8
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.size != fittedBounds, let size = image?.size, size.width > 0, size.height > 0 {
            // Fit the whole image on screen again after a rotation or a new image.
            fittedBounds = bounds.size
            zoomScale = 1
            let scale = min(bounds.width / size.width, bounds.height / size.height)
            imageView.frame = CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
            contentSize = imageView.frame.size
        }
        centre()
    }

    private func centre() {
        let x = max(0, (bounds.width - contentSize.width) / 2)
        let y = max(0, (bounds.height - contentSize.height) / 2)
        let inset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
        if contentInset != inset { contentInset = inset }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    func scrollViewDidZoom(_ scrollView: UIScrollView) { centre() }

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        if zoomScale > 1 {
            setZoomScale(1, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let width = bounds.width / 3, height = bounds.height / 3
            zoom(to: CGRect(x: point.x - width / 2, y: point.y - height / 2, width: width, height: height), animated: true)
        }
    }
}

private struct RenderKey: Equatable {
    let side: CGFloat
    let dark: Bool
}

/// A full-screen, zoomable copy of one band's map.
struct BandMapViewer: View {
    let map: BandMap
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(PathStore.self) private var paths
    @Environment(Station.self) private var station
    @State private var picture: UIImage?

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ZStack {
                    Color(.systemBackground).ignoresSafeArea()
                    if let picture {
                        ZoomableImage(image: picture)
                            .ignoresSafeArea()
                            .accessibilityLabel("\(map.band.name) band map")
                            .accessibilityHint("Pinch or double-tap to zoom")
                    } else {
                        ProgressView()
                    }
                }
                .task(id: RenderKey(side: min(geometry.size.width, geometry.size.height), dark: colorScheme == .dark)) {
                    // Drawn once at high resolution so it stays sharp when zoomed.
                    let side = min(geometry.size.width, geometry.size.height)
                    guard side > 0 else { return }
                    let renderer = ImageRenderer(content:
                        PolarDiagram(map: map, showsLabels: true)
                            .frame(width: side, height: side)
                            .environment(paths)
                            .environment(station)
                            .environment(\.colorScheme, colorScheme)
                    )
                    renderer.scale = 6
                    picture = renderer.uiImage
                }
            }
            .navigationTitle("\(map.band.name) · \(map.band.mhz.formatted(.number.precision(.fractionLength(1)))) MHz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }
}
