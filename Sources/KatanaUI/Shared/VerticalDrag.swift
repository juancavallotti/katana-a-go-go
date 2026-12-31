import SwiftUI

extension View {

    /// For knobs and faders: tells how far the finger went up or down since it started.
    ///
    /// On the phone a sideways move belongs to the pages, even when it starts on top of a knob.
    func onVerticalDrag(changed: @escaping (CGFloat) -> Void, ended: @escaping () -> Void) -> some View {
        #if os(iOS)
        gesture(VerticalPan(changed: changed, ended: ended))
        #else
        gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { changed($0.translation.height) }
                .onEnded { _ in ended() }
        )
        #endif
    }
}

#if os(iOS)
private struct VerticalPan: UIGestureRecognizerRepresentable {

    let changed: (CGFloat) -> Void
    let ended: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let ret = UIPanGestureRecognizer()
        ret.maximumNumberOfTouches = 1
        ret.delegate = context.coordinator
        return ret
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: changed(recognizer.translation(in: recognizer.view).y)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.y) > abs(speed.x)
        }

        /// The pages and the sheets wait until we know if this one is for the knob.
        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
        ) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}
#endif
