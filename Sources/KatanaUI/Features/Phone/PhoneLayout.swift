#if os(iOS)
import SwiftUI

/// How the screen is split. The three pages have to agree on this, because the cables go from one to the next.
struct PhoneLayout: Equatable {

    static let barHeight: CGFloat = 50
    static let lockHeight: CGFloat = 38
    static let tabsHeight: CGFloat = 52

    /// The whole screen, a page goes from edge to edge.
    let size: CGSize
    /// What the buttons on top leave for the page.
    let content: CGRect

    var isLandscape: Bool { size.width > size.height }

    /// How low the cables cross from one page to the other.
    var ampEdge: CGFloat { content.maxY - 14 }

    init(_ geometry: GeometryProxy, isLocked: Bool) {

        let insets = geometry.safeAreaInsets
        size = CGSize(
            width: geometry.size.width + insets.leading + insets.trailing,
            height: geometry.size.height + insets.top + insets.bottom
        )

        if size.width > size.height {
            let side = max(insets.leading, insets.trailing, 20)
            let top = insets.top + Self.barHeight + 16
            content = CGRect(x: side, y: top, width: size.width - side * 2, height: size.height - 24 - top)
        } else {
            let top = insets.top + Self.barHeight + 14 + (isLocked ? Self.lockHeight + 8 : 0)
            let bottom = size.height - insets.bottom - Self.tabsHeight - 14
            content = CGRect(x: 16, y: top, width: size.width - 32, height: bottom - top)
        }
    }
}
#endif
