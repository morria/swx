import SwiftUI
import UIKit

extension EnvironmentValues {
    /// True when the app is in an iPad window with room for the large-screen layouts.
    /// Phones, narrow iPad windows and accessibility text sizes use the compact layouts.
    @Entry var isWide = false
    /// True when a page's status line also fits beside the tab bar.
    @Entry var fitsStatus = false
}

@MainActor
enum Pad {
    static let isPad = UIDevice.current.userInterfaceIdiom == .pad
    static let wideThreshold: CGFloat = 700
    static let statusThreshold: CGFloat = 960
}

/// Follows the window's width, so the layout adapts to rotation and resizing.
private struct WideLayout: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.isWide, Pad.isPad && width >= Pad.wideThreshold && !typeSize.isAccessibilitySize)
            .environment(\.fitsStatus, Pad.isPad && width >= Pad.statusThreshold && !typeSize.isAccessibilitySize)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}

extension View {
    func adaptsToWindow() -> some View { modifier(WideLayout()) }

    /// Keeps a list at a comfortable reading width in a wide window.
    func readableWidth(_ isWide: Bool) -> some View {
        modifier(ReadableWidth(isWide: isWide))
    }
}

private struct ReadableWidth: ViewModifier {
    let isWide: Bool
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.horizontal, isWide ? max((width - 680) / 2, 20) : nil, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}

/// A scrolling page that tells its content how much room there is, so that it can fill the window.
struct PadPage<Content: View>: View {
    @ViewBuilder var content: (CGSize) -> Content

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                content(CGSize(width: max(geometry.size.width - 32, 0), height: max(geometry.size.height - 16, 0)))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
            }
        }
    }
}

/// Rows of equally wide views. Everything in a row is as tall as its tallest view.
struct TileRows<Item: Identifiable, Tile: View>: View {
    let items: [Item]
    let columns: Int
    var spacing: CGFloat = 12
    @ViewBuilder var tile: (Item) -> Tile

    var body: some View {
        VStack(spacing: spacing) {
            ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
                HStack(spacing: spacing) {
                    ForEach(items[start..<min(start + columns, items.count)]) { item in
                        tile(item)
                    }
                    // Keep the columns aligned when the last row is short.
                    ForEach(0..<max(start + columns - items.count, 0), id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A detail page: one list on a phone, two side by side in a wide window.
struct DetailColumns<Primary: View, Secondary: View>: View {
    @Environment(\.isWide) private var isWide
    @ViewBuilder var primary: Primary
    @ViewBuilder var secondary: Secondary

    var body: some View {
        if isWide {
            HStack(spacing: 20) {
                List { primary }
                List { secondary }
            }
            .background(Color(.systemGroupedBackground))
        } else {
            List {
                primary
                secondary
            }
        }
    }
}

/// A heading above a block of cards.
struct PadSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// The page's status line. iPad's tab bar takes the place of the title and subtitle that
/// carry it on a phone. In a narrower window it goes in the page's footnote instead.
struct PadStatus: ToolbarContent {
    let text: String
    let isShown: Bool

    var body: some ToolbarContent {
        if isShown, !text.isEmpty {
            ToolbarItem(placement: .topBarLeading) {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
            .sharedBackgroundVisibility(.hidden)
        }
    }
}
