import Foundation

/// Keeps the loud notes under the maximum without changing their shape.
///
/// It holds the sound for a moment, so when a loud note is coming it has time to turn down the volume gradually. Turning
/// it down at once is the same as cutting the top of the wave, and that's the distortion we want to avoid.
///
/// The audio thread uses it, so it asks for all of its memory when it's created. The times are for 48 kHz.
final class Limiter {

    /// How late it makes the sound, in samples. These are 2 ms, much more than that and we would feel it when playing.
    static let delay = 96

    //a bit under the maximum, so nothing breaks up on the way out.
    static let ceiling: Float = 0.95
    //the lowest string of a bass takes some 16 ms from one peak to the next. If the volume moves in between it bends the
    //wave too, so we wait a bit longer than that.
    private static let patience = 960
    //and then it takes around half a second to come back.
    private static let recovery: Float = 0.99996

    //left and right one after the other.
    private let held = UnsafeMutablePointer<Float>.allocate(capacity: Limiter.delay * 2)
    private var next = 0

    private var peak: Float = 0
    private var waited = 0
    private var limit: Float = 1
    private var step: Float = 0

    init() { held.initialize(repeating: 0, count: Self.delay * 2) }

    deinit { held.deallocate() }

    func process(_ left: Float, _ right: Float) -> (left: Float, right: Float) {

        let loud = max(abs(left), abs(right))
        if loud >= peak {
            peak = loud
            waited = 0
        } else if waited < Self.patience {
            waited += 1
        } else {
            peak = max(loud, peak * Self.recovery)
        }

        let wanted = peak > Self.ceiling ? Self.ceiling / peak : 1
        if wanted < limit {
            //fast enough to be there by the time this note comes out, and never slower than what an earlier one needed.
            step = max(step, (limit - wanted) / Float(Self.delay))
            limit = max(wanted, limit - step)
        } else {
            limit = wanted
            step = 0
        }

        let ret = (left: held[next] * limit, right: held[next + 1] * limit)
        held[next] = left
        held[next + 1] = right
        next = (next + 2) % (Self.delay * 2)
        return ret
    }
}

/// Takes out the lows that the small speakers of a computer can't play. They only make them rattle, and leave less room
/// for the rest of the sound. It's the usual second order filter, the numbers come from the Audio EQ Cookbook.
struct LowCut {

    private let b0: Float, a1: Float, a2: Float
    private var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

    init(below frequency: Double, rate: Double) {
        let w = 2 * Double.pi * frequency / rate
        let alpha = sin(w) / 2.0.squareRoot()
        b0 = Float((1 + cos(w)) / 2 / (1 + alpha))
        a1 = Float(-2 * cos(w) / (1 + alpha))
        a2 = Float((1 - alpha) / (1 + alpha))
    }

    mutating func process(_ x: Float) -> Float {
        let ret = b0 * (x - 2 * x1 + x2) - a1 * y1 - a2 * y2
        x2 = x1
        x1 = x
        y2 = y1
        y1 = ret
        return ret
    }
}
