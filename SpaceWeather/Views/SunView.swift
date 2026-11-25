import SwiftUI

/// A live solar image published by NOAA SWPC.
struct SolarImage: Identifiable, Hashable {
    let title: String
    let subtitle: String
    let path: String
    let about: String
    let lookFor: String
    var id: String { path }

    func url(refresh: Int) -> URL? {
        // The token only changes after a manual refresh, to step around the cache.
        URL(string: "https://services.swpc.noaa.gov/images/animations/\(path)" + (refresh > 0 ? "?r=\(refresh)" : ""))
    }

    static let all: [SolarImage] = [
        SolarImage(
            title: "Sunspots", subtitle: "Visible light",
            path: "sdo-hmii/latest.jpg",
            about: "The Sun’s visible surface from the Solar Dynamics Observatory. Sunspots are cooler regions of intense magnetic field.",
            lookFor: "More and larger spot groups mean a higher sunspot number and solar flux, and better high-band conditions. Large, complex groups are where big flares come from."
        ),
        SolarImage(
            title: "Corona", subtitle: "Extreme UV, 195 Å",
            path: "suvi/primary/195/latest.png",
            about: "The million-degree corona from the GOES SUVI telescope. Bright loops trace active regions; dark patches are coronal holes.",
            lookFor: "A dark coronal hole near the centre of the disk sends a fast solar wind stream toward Earth, which usually raises the K index two to four days later."
        ),
        SolarImage(
            title: "Chromosphere", subtitle: "Extreme UV, 304 Å",
            path: "suvi/primary/304/latest.png",
            about: "The cooler layer just above the surface, from GOES SUVI. Prominences and filaments stand out here.",
            lookFor: "A filament that lifts off can launch a coronal mass ejection even without a major flare."
        ),
        SolarImage(
            title: "Flare Regions", subtitle: "Extreme UV, 131 Å",
            path: "suvi/primary/131/latest.png",
            about: "The hottest flare plasma, around ten million degrees, from GOES SUVI.",
            lookFor: "A sudden brilliant point is a flare in progress. Expect a matching jump in X-ray flux and, on the sunlit side of Earth, fading on the lower bands."
        ),
        SolarImage(
            title: "Coronagraph", subtitle: "LASCO C3",
            path: "lasco-c3/latest.jpg",
            about: "The SOHO spacecraft blocks the Sun’s disk to reveal the faint outer corona out to 30 solar radii.",
            lookFor: "A coronal mass ejection shows as an expanding cloud. One that forms a halo all the way around the disk is aimed along the Sun–Earth line and can bring a geomagnetic storm in one to three days."
        ),
        SolarImage(
            title: "Inner Corona", subtitle: "LASCO C2",
            path: "lasco-c2/latest.jpg",
            about: "A closer coronagraph view from SOHO, covering the first six solar radii.",
            lookFor: "Eruptions appear here first, before they reach the wider C3 field of view."
        ),
    ]
}

struct SunView: View {
    @State private var refresh = 0
    @ScaledMetric private var tileMinimum: CGFloat = 156

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: tileMinimum), spacing: 12)], spacing: 12) {
                        ForEach(SolarImage.all) { image in
                            NavigationLink(value: image) {
                                SolarImageTile(image: image, refresh: refresh)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Latest images from the NOAA Space Weather Prediction Center.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Sun")
            .toolbarTitleDisplayMode(.inlineLarge)
            .refreshable { refresh += 1 }
            .navigationDestination(for: SolarImage.self) { image in
                SolarImageDetailView(image: image, refresh: refresh)
            }
        }
    }
}

/// A square, black-backed solar image that loads on demand.
private struct SolarPicture: View {
    let image: SolarImage
    let refresh: Int

    var body: some View {
        Color.black
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                AsyncImage(url: image.url(refresh: refresh)) { phase in
                    switch phase {
                    case .success(let picture):
                        picture.resizable().scaledToFit()
                    case .failure:
                        Image(systemName: "exclamationmark.triangle")
                            .font(.title2)
                            .foregroundStyle(.white.opacity(0.6))
                            .accessibilityLabel("Image unavailable")
                    default:
                        ProgressView().tint(.white)
                    }
                }
            }
            .accessibilityLabel("\(image.title) image")
    }
}

private struct SolarImageTile: View {
    let image: SolarImage
    let refresh: Int

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                SolarPicture(image: image, refresh: refresh)
                    .clipShape(.rect(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(image.title)
                        .font(.headline)
                    Text(image.subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
        }
        .contentShape(.rect(cornerRadius: 22))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(image.title), \(image.subtitle)")
        .accessibilityAddTraits(.isButton)
    }
}

private struct SolarImageDetailView: View {
    let image: SolarImage
    let refresh: Int
    @State private var zooming = false

    var body: some View {
        List {
            Section {
                Button {
                    zooming = true
                } label: {
                    SolarPicture(image: image, refresh: refresh)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(8)
                                .background(.black.opacity(0.5), in: .circle)
                                .padding(10)
                                .accessibilityHidden(true)
                        }
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
                .accessibilityHint("Opens full screen to zoom")
            } footer: {
                Text("\(image.subtitle). Tap the image to zoom.")
            }

            Section("About") {
                Text(image.about)
            }

            Section {
                Text(image.lookFor)
            } header: {
                Text("What to Look For")
            } footer: {
                Text("Source: NOAA Space Weather Prediction Center")
            }
        }
        .navigationTitle(image.title)
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $zooming) {
            SolarImageViewer(image: image, refresh: refresh)
        }
    }
}
