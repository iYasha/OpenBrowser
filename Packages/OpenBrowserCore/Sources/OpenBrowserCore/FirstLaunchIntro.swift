import CoreGraphics
import Foundation

/// The short show before the onboarding cover the first time OpenBrowser opens (GitHub #1877), as Arc's welcome screen
/// opens on its `introAnimation` step. In about five seconds: OpenBrowser's four colours come into the dark one at a time
/// and circle the middle; they stretch and curl into OpenBrowser's mark, which settles where the cover shows it as the cover's
/// words come in. It is silent and has no buttons (Escape skips it), plays once, and not at all with Reduce Motion on.
///
/// Everything here is in the onboarding window's points (928 × 544, origin top left).
public enum FirstLaunchIntro {
    /// The show ends and the cover is live.
    public static let length: Double = 5.1

    /// What decides whether the intro plays.
    public enum Start: Equatable, Sendable {
        /// The intro plays.
        case plays
        /// Not the first launch (onboarding from the menu, or onboarding already done).
        case notFirstLaunch
        /// It played on an earlier launch that quit before onboarding finished.
        case alreadyPlayed
        /// System Settings ▸ Accessibility ▸ Display ▸ Reduce motion is on.
        case reduceMotion

        public var plays: Bool { self == .plays }
    }

    public static func start(firstRun: Bool, played: Bool, reduceMotion: Bool) -> Start {
        guard firstRun else { return .notFirstLaunch }
        guard !played else { return .alreadyPlayed }
        guard !reduceMotion else { return .reduceMotion }
        return .plays
    }

    /// Escape ends the intro this fast: the show fades and the cover comes in whole.
    public static let skipFade: Double = 0.4

    // MARK: - The beats

    /// The show's beats, in seconds from the start.
    public enum Beat {
        /// When each colour comes in, in order around the ring, then the arrow.
        public static let dots: [Double] = [0.5, 0.9, 1.3, 1.7]
        /// A colour grows in this fast, with a little overshoot; its ripple spreads and fades this slowly.
        public static let pop = 0.4
        public static let ripple = 1.1
        /// The colours stretch and curl into the mark, one just after the other.
        public static let curl = 2.5...3.3
        public static let curlStagger = 0.06
        /// The whole thing turns from the first colour until just after the mark is whole.
        public static let spin = 0.0...3.5
        /// The mark goes to its place on the cover.
        public static let settle = 3.75...4.65
        /// The intro's black (or white) goes, showing the cover's art.
        public static let stageOut = 4.0...4.8
        /// The cover's title, words and button come in, one after the other.
        public static let coverTitle = 4.15...4.75
        public static let coverBody = 4.3...4.9
        public static let coverButton = 4.45...5.05
    }

    /// Ease-in-ease-out progress through `span`: 0 before it, 1 after.
    public static func progress(_ t: Double, _ span: ClosedRange<Double>) -> Double {
        guard t > span.lowerBound else { return 0 }
        guard t < span.upperBound else { return 1 }
        return ease((t - span.lowerBound) / (span.upperBound - span.lowerBound))
    }

    static func progress(_ t: Double, from start: Double, for length: Double) -> Double {
        progress(t, start...(start + length))
    }

    /// Core Animation's easeInEaseOut, close enough for a fade: smoothstep.
    public static func ease(_ x: Double) -> Double {
        let x = min(max(x, 0), 1)
        return x * x * (3 - 2 * x)
    }

    static func lerp(_ a: Double, _ b: Double, _ p: Double) -> Double { a + (b - a) * p }
    static func lerp(_ a: CGPoint, _ b: CGPoint, _ p: Double) -> CGPoint {
        CGPoint(x: lerp(a.x, b.x, p), y: lerp(a.y, b.y, p))
    }

    // MARK: - The colours

    /// The colours circle the middle this far out, each straight out from its place in the mark.
    public static let orbit: Double = 150
    /// A colour's size as it circles: the stroke it becomes starts this wide.
    public static let dotSize: Double = 16
    /// How far a colour's ripple spreads.
    public static let rippleRadius: Double = 46

    /// How far round everything has turned at `t`, in degrees: it starts this far back and comes to rest as the
    /// mark is whole, so the colours' circling carries straight on into the curl.
    public static let spinFrom: Double = -150
    public static func spin(at t: Double) -> Double {
        spinFrom * (1 - progress(t, Beat.spin))
    }

    /// One of the four colours before it becomes a stroke of the mark.
    public struct Dot: Equatable, Sendable {
        /// 0...3: three ring segments and the arrow.
        public var colour: Int
        public var center: CGPoint
        /// Its size now: grows in from nothing with a little overshoot.
        public var size: Double
        public var opacity: Double
        /// The ring it sends out as it comes in, like a drop on still water.
        public var ripple: Double
        public var rippleOpacity: Double
    }

    /// Where colour `k` circles at `t`: on the orbit, straight out from its place in the turning mark.
    public static func orbitPoint(_ k: Int, at t: Double) -> CGPoint {
        let a = (orbitAngles[k] + spin(at: t)) * .pi / 180
        return CGPoint(x: heroCenter.x + orbit * cos(a), y: heroCenter.y + orbit * sin(a))
    }

    /// The four colours at `t`, until the curl takes them over.
    public static func dots(at t: Double) -> [Dot] {
        guard t < Beat.curl.lowerBound else { return [] }
        return Beat.dots.enumerated().map { k, at in
            let x = min(max((t - at) / Beat.pop, 0), 1)
            // Smoothstep with a lift in the middle: it grows a touch past its size and settles back.
            let size = dotSize * ease(x) * (1 + 0.3 * sin(.pi * x))
            let r = min(max((t - at) / Beat.ripple, 0), 1)
            let rippleOut = 1 - pow(1 - r, 3)
            return Dot(colour: k, center: orbitPoint(k, at: t), size: size, opacity: x > 0 ? 1 : 0,
                       ripple: dotSize / 2 + (rippleRadius - dotSize / 2) * rippleOut,
                       rippleOpacity: r > 0 && r < 1 ? 0.55 * (1 - r) : 0)
        }
    }

    // MARK: - The mark

    /// Use the same Beyond geometry as the home page and resources/brand/openbrowser-mark.svg.
    public static let orbitAngles = HomeMark.ring.map { ($0.0 + $0.1) * 90 / .pi } + [0]
    private static let markViewBox: Double = 120

    /// The mark at the show's middle, three times the cover's size.
    public static let heroCenter = CGPoint(x: 464, y: 272)
    public static let heroSize: Double = 168
    /// Where the cover shows the mark: BrandMark(size: 56) at the column's top left (32, 150).
    public static let coverMark = CGRect(x: 32, y: 150, width: 56, height: 56)

    /// One mark stroke as drawn at a moment: a polyline with round caps.
    public struct Stroke: Equatable, Sendable {
        public var points: [CGPoint]
        public var width: Double
        public var colour: Int
    }

    /// The mark at `t`: nothing before the curl, then four strokes pulled in from the circling colours and curling
    /// into the mark, which then settles on the cover.
    public struct Mark: Equatable, Sendable {
        public var strokes: [Stroke]
        public var ink: Double
    }

    public static func mark(at t: Double) -> Mark? {
        guard t >= Beat.curl.lowerBound else { return nil }
        let settle = progress(t, Beat.settle)
        let center = lerp(heroCenter, CGPoint(x: coverMark.midX, y: coverMark.midY), settle)
        let size = lerp(heroSize, coverMark.width, settle)
        let turn = spin(at: t) * .pi / 180
        let scale = size / markViewBox
        let span = Beat.curl.upperBound - Beat.curl.lowerBound - Beat.curlStagger * Double(Beat.dots.count - 1)
        let strokes = Beat.dots.indices.map { k -> Stroke in
            let p = progress(t, from: Beat.curl.lowerBound + Beat.curlStagger * Double(k), for: span)
            let from = orbitPoint(k, at: t)
            func place(_ point: CGPoint) -> CGPoint {
                let x = (point.x - markViewBox / 2) * scale
                let y = (point.y - markViewBox / 2) * scale
                let end = CGPoint(x: center.x + x * cos(turn) - y * sin(turn),
                                  y: center.y + x * sin(turn) + y * cos(turn))
                return lerp(from, end, p)
            }
            if k == HomeMark.ring.count {
                let a = HomeMark.arrow
                let points = [a[0], a[1], a[2], a[1], a[3]].map(place)
                return Stroke(points: points, width: lerp(dotSize, 9 * scale, p), colour: k)
            }
            let (start, end) = HomeMark.ring[k]
            // Grow each arc out from its midpoint as it moves in from the orbit.
            let middle = (start + end) / 2
            let points = (0...32).map { i -> CGPoint in
                let angle = lerp(middle, lerp(start, end, Double(i) / 32), p)
                return place(CGPoint(x: HomeMark.center.x + HomeMark.radius * cos(angle),
                                     y: HomeMark.center.y + HomeMark.radius * sin(angle)))
            }
            return Stroke(points: points, width: lerp(dotSize, 12 * scale, p), colour: k)
        }
        return Mark(strokes: strokes, ink: progress(t, Beat.curl))
    }

    // MARK: - A frame

    /// How far the cover's own parts have come in, 0 to 1.
    public struct Cover: Equatable, Sendable {
        public var mark: Double
        public var title: Double
        public var body: Double
        public var button: Double

        public static let shown = Cover(mark: 1, title: 1, body: 1, button: 1)
        public static let hidden = Cover(mark: 0, title: 0, body: 0, button: 0)
    }

    /// Everything the intro shows at one moment.
    public struct Frame: Equatable, Sendable {
        /// The intro's backdrop over the cover's art.
        public var stage: Double
        /// The intro's own drawing (colours and mark): 1 while it plays, down to 0 after Escape.
        public var show: Double
        public var dots: [Dot]
        public var mark: Mark?
        public var cover: Cover
        public var ended: Bool
    }

    public static func frame(at t: Double) -> Frame {
        let done = t >= length
        return Frame(
            stage: 1 - progress(t, Beat.stageOut),
            show: done ? 0 : 1,
            dots: dots(at: t),
            mark: done ? nil : mark(at: t),
            // The cover's own mark takes over from the drawn one when the show ends, in the same place.
            cover: Cover(mark: done ? 1 : 0, title: progress(t, Beat.coverTitle), body: progress(t, Beat.coverBody),
                         button: progress(t, Beat.coverButton)),
            ended: done)
    }

    /// After Escape at `skippedAt`: the show as it was then fades out over `skipFade` while the cover comes in
    /// whole.
    public static func frame(at t: Double, skippedAt: Double?) -> Frame {
        guard let s = skippedAt, s < length else { return frame(at: t) }
        let k = 1 - progress(t, s...(s + skipFade))
        var f = frame(at: s)
        f.stage *= k
        f.show = k
        func up(_ v: Double) -> Double { v + (1 - v) * (1 - k) }
        f.cover = Cover(mark: up(f.cover.mark), title: up(f.cover.title), body: up(f.cover.body),
                        button: up(f.cover.button))
        f.ended = k == 0
        if f.ended { f.dots = []; f.mark = nil; f.cover = .shown }
        return f
    }
}
