// Miette.swift The mascot: a bitten ball of dough in a chef's hat, drawn in the
// same 100-unit box as the mark, so she stays sharp at any size with no asset.

import SwiftUI

/// What Miette is doing at a given moment: her face, and what she holds.
enum MiettePose: Equatable {
    /// Waves: the launch screen and the first onboarding screen.
    case hello
    /// Smiles: three stars, and the rating sheet before a tap.
    case happy
    /// Beams and hops: four or five stars.
    case delighted
    /// Meh: eyes down and a wavy mouth, never a frown: one or two stars.
    case meh
    /// Naps under her hat: nothing on the shopping list.
    case nap
    /// Looks through a magnifier: a search with no match, a scanner with no camera.
    case search
    /// Holds a bookmark: nothing saved yet.
    case bookmark
    /// Holds a star: the ranking is still empty.
    case star

    /// The face a rating calls for.
    static func rating(_ note: Int?) -> MiettePose {
        switch note ?? 3 {
        case ...2: return .meh
        case 3: return .happy
        default: return .delighted
        }
    }
}

/// Miette, breathing and blinking. With Reduce Motion on she holds still.
struct Miette: View {
    let pose: MiettePose
    var size: CGFloat = 96

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// When the current pose began: the wave and the hop play once from it.
    @State private var poseStart = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            let motion = CharacterMotion(at: timeline.date, since: poseStart,
                                      pose: pose, still: reduceMotion)
            Canvas { context, canvasSize in
                MietteArt.draw(pose, motion, in: &context, side: canvasSize.width)
            }
        }
        .frame(width: size, height: size)
        .onAppear { poseStart = .now }
        .onChange(of: pose) { poseStart = .now }
        .accessibilityHidden(true)
    }
}

/// Miette with one line in a speech bubble: the onboarding's guide. The line
/// adds to the screen's title, it never repeats it.
struct MietteSays: View {
    let pose: MiettePose
    let line: String
    var size: CGFloat = 66

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            Miette(pose: pose, size: size)
            Text(line)
                .scaledFont(Type.secondary, weight: .medium)
                .foregroundStyle(Tone.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                /* The tail, under the bubble, pointing at her. */
                .background(alignment: .bottomLeading) {
                    Rectangle()
                        .fill(Tone.surface)
                        .frame(width: 12, height: 12)
                        .rotationEffect(.degrees(45))
                        .offset(x: -5, y: -14)
                }
                .background(Tone.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: Tone.text.opacity(0.07), radius: 10, y: 3)
                .padding(.bottom, 8)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The small movements of a living character: breathing, blinking, and the
/// one-off wave or hop that greets a new pose. All zero when motion is reduced.
/// The children's characters move the same way.
struct CharacterMotion {
    var breath: CGFloat = 0
    var eyes: CGFloat = 1
    var lift: CGFloat = 0
    var wave: CGFloat = 0

    init(at date: Date, since start: Date, pose: MiettePose, still: Bool) {
        guard !still else { return }
        let t = date.timeIntervalSinceReferenceDate
        breath = 0.022 * CGFloat(Foundation.sin(t * 2 * Double.pi / 3.2))
        let blink = t.truncatingRemainder(dividingBy: 4.4)
        if blink < 0.18 { eyes = CGFloat(abs(blink / 0.09 - 1)) }

        let e = date.timeIntervalSince(start)
        switch pose {
        case .delighted where e < 0.75:
            lift = e < 0.5 ? 12 * CGFloat(Foundation.sin(Double.pi * e / 0.5))
                           : 4 * CGFloat(Foundation.sin(Double.pi * (e - 0.5) / 0.25))
        case .hello where e < 1.4:
            wave = 16 * CGFloat(Foundation.sin(2 * Double.pi * e / 0.7))
        default:
            break
        }
    }
}

private extension MiettePose {
    /// How high the pose stands off the ground, as drawn in the artwork.
    var restingHop: CGFloat {
        switch self {
        case .hello: return 4
        case .delighted: return 7
        case .star: return 2
        default: return 0
        }
    }
}

/// The drawing, in the 100-unit box of the approved artwork: every number is
/// the artwork's, so the app and the mockups cannot drift apart.
enum MietteArt {
    static let ink = rgb(0x3A1F14)
    static let crust = rgb(0xB93A20)
    static let cream = rgb(0xFFFDF8)
    static let seam = rgb(0xE2D5C4)
    static let blush = rgb(0xFF9C8A)
    static let wood = rgb(0x7A4E33)

    static func draw(_ pose: MiettePose, _ m: CharacterMotion,
                     in context: inout GraphicsContext, side: CGFloat) {
        context.scaleBy(x: side / 100, y: side / 100)
        let hop = pose.restingHop + m.lift
        context.fill(oval(50, 91, 24 - hop * 0.6, 3.2), with: .color(.black.opacity(0.1)))

        /* The breath is anchored at the feet, so she swells upward. */
        context.translateBy(x: 50, y: 88 - hop)
        context.scaleBy(x: 1 - m.breath * 0.5, y: 1 + m.breath)
        context.translateBy(x: -50, y: -88)

        context.fill(oval(42, 85.5, 5.5, 3.2), with: .color(crust))
        context.fill(oval(57, 85.5, 5.5, 3.2), with: .color(crust))
        dough(in: &context)
        face(pose, eyes: m.eyes, in: &context)
        hat(napping: pose == .nap, in: &context)
        prop(pose, wave: m.wave, in: &context)
    }

    private static func dough(in context: inout GraphicsContext) {
        var bite = Path()
        bite.addEllipse(in: CGRect(x: 67.5, y: 34.5, width: 21, height: 21))
        bite.addEllipse(in: CGRect(x: 70.5, y: 53.5, width: 21, height: 21))
        let ball = Path(ellipseIn: CGRect(x: 23, y: 31, width: 54, height: 54)).subtracting(bite)
        let glaze = Gradient(stops: [.init(color: rgb(0xFF9A6E), location: 0),
                                     .init(color: rgb(0xE8603A), location: 0.6),
                                     .init(color: rgb(0xC23D22), location: 1)])
        context.fill(ball, with: .radialGradient(glaze, center: CGPoint(x: 41.9, y: 47.2),
                                                 startRadius: 0, endRadius: 48.6))
        let shine = oval(0, 0, 7, 3.6)
            .applying(CGAffineTransform(translationX: 37, y: 42).rotated(by: -35 * CGFloat.pi / 180))
        context.fill(shine, with: .color(.white.opacity(0.4)))
    }

    private static func face(_ pose: MiettePose, eyes: CGFloat, in context: inout GraphicsContext) {
        let open = max(eyes, 0.12)
        switch pose {
        case .delighted, .star:
            context.stroke(curve(38.5, 57, 42, 52, 45.5, 57), with: .color(ink), style: pen(2.4))
            context.stroke(curve(52.5, 57, 56, 52, 59.5, 57), with: .color(ink), style: pen(2.4))
            var mouth = curve(44.5, 61.5, 49, 69.5, 53.5, 61.5)
            mouth.closeSubpath()
            context.fill(mouth, with: .color(ink))
            context.fill(oval(49, 65.2, 2, 1.1), with: .color(rgb(0xFF8A8A)))
        case .nap:
            context.stroke(curve(38.5, 56, 42, 59, 45.5, 56), with: .color(ink), style: pen(2.2))
            context.stroke(curve(52.5, 56, 56, 59, 59.5, 56), with: .color(ink), style: pen(2.2))
            context.fill(oval(49, 64, 1.7, 1.7), with: .color(ink))
        case .meh:
            eyePair(y: 57.5, rx: 3.2, ry: 3.6, glint: 1.1, dx: -0.6, dy: 1.1, open: open, in: &context)
            var mouth = curve(45.5, 64.6, 47.25, 63.3, 49, 64.6)
            mouth.addQuadCurve(to: CGPoint(x: 52.5, y: 64.6), control: CGPoint(x: 50.75, y: 65.9))
            context.stroke(mouth, with: .color(ink),
                           style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
        case .search:
            eyePair(y: 56, rx: 3.4, ry: 4.2, glint: 1.3, dx: -1.8, dy: -1.6, open: open, in: &context)
            context.stroke(curve(46, 63.5, 49, 65.5, 52, 63.5), with: .color(ink), style: pen(2.2))
        case .hello, .happy, .bookmark:
            eyePair(y: 56, rx: 3.4, ry: 4.2, glint: 1.3, dx: -1, dy: -1.6, open: open, in: &context)
            context.stroke(curve(45.5, 63, 49, 66.5, 52.5, 63), with: .color(ink), style: pen(2.2))
        }
        context.fill(oval(35, 63, 3.4, 2.1), with: .color(blush))
        context.fill(oval(63, 63, 3.4, 2.1), with: .color(blush))
    }

    /// Two eyes; a blink squashes them and hides the glint.
    private static func eyePair(y: CGFloat, rx: CGFloat, ry: CGFloat, glint: CGFloat,
                                dx: CGFloat, dy: CGFloat, open: CGFloat,
                                in context: inout GraphicsContext) {
        for x: CGFloat in [42, 56] {
            context.fill(oval(x, y, rx, ry * open), with: .color(ink))
            if open > 0.6 {
                context.fill(oval(x + dx, y + dy, glint, glint), with: .color(.white))
            }
        }
    }

    /// The toque: three puffs on a band. Napping, it slides over her eyes.
    private static func hat(napping: Bool, in context: inout GraphicsContext) {
        let degrees: CGFloat = napping ? -28 : -10
        let tilt = CGAffineTransform(translationX: napping ? 47 : 50, y: napping ? 36 : 30)
            .rotated(by: degrees * CGFloat.pi / 180)
            .translatedBy(x: -50, y: -30)
        let puffs: [(CGFloat, CGFloat, CGFloat)] = [(40, 27, 8.5), (60, 27, 8.5), (50, 21, 11)]
        for (x, y, r) in puffs {
            let puff = oval(x, y, r, r).applying(tilt)
            context.fill(puff, with: .color(cream))
            context.stroke(puff, with: .color(seam), lineWidth: 1.6)
        }
        /* Filled again inside, so the puffs read as one cloud, not three rings. */
        for (x, y, r) in puffs {
            context.fill(oval(x, y, r - 1.1, r - 1.1).applying(tilt), with: .color(cream))
        }
        let band = Path(roundedRect: CGRect(x: 37, y: 28.5, width: 26, height: 10), cornerRadius: 3.5)
            .applying(tilt)
        context.fill(band, with: .color(cream))
        context.stroke(band, with: .color(seam), lineWidth: 1.6)
    }

    /// What she holds, with the arm that holds it.
    private static func prop(_ pose: MiettePose, wave: CGFloat, in context: inout GraphicsContext) {
        let arm = pen(7)
        switch pose {
        case .hello:
            let swing = CGAffineTransform(translationX: 25, y: 60)
                .rotated(by: wave * CGFloat.pi / 180)
                .translatedBy(x: -25, y: -60)
            context.stroke(line([(25, 60), (14, 47)]).applying(swing), with: .color(crust), style: arm)
        case .search:
            context.stroke(line([(30, 70), (22, 74)]), with: .color(crust), style: arm)
            context.stroke(line([(17, 72), (9, 84)]), with: .color(wood), style: pen(5))
            let lens = oval(22, 62, 11, 11)
            context.fill(lens, with: .color(rgb(0xCFE9FF).opacity(0.55)))
            context.stroke(lens, with: .color(wood), lineWidth: 3.6)
            context.stroke(curve(15.5, 58, 17, 54, 21, 53), with: .color(.white), style: pen(2))
        case .bookmark:
            context.stroke(line([(26, 66), (19, 70)]), with: .color(crust), style: arm)
            var ribbon = line([(8, 50), (22, 50), (22, 80), (15, 74), (8, 80)])
            ribbon.closeSubpath()
            context.fill(ribbon, with: .color(cream))
            context.stroke(ribbon, with: .color(rgb(0xD2472A)),
                           style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
        case .star:
            context.stroke(line([(25, 58), (16, 46)]), with: .color(crust), style: arm)
            var star = line([(14, 30), (17.2, 36.6), (24.4, 37.6), (19.2, 42.6), (20.4, 49.8),
                             (14, 46.4), (7.6, 49.8), (8.8, 42.6), (3.6, 37.6), (10.8, 36.6)])
            star.closeSubpath()
            context.fill(star, with: .color(rgb(0xFFC64A)))
            context.stroke(star, with: .color(rgb(0xE0A12A)),
                           style: StrokeStyle(lineWidth: 1.4, lineJoin: .round))
        case .nap:
            var snore = line([(74, 14), (80, 14), (74, 21), (80, 21)])
            snore.addPath(line([(82, 6), (86, 6), (82, 10.5), (86, 10.5)]))
            context.stroke(snore, with: .color(rgb(0x9A8F84)),
                           style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
        case .happy, .delighted, .meh:
            break
        }
    }

    // MARK: - Geometry

    private static func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }

    /// A quadratic curve from (x0, y0) to (x1, y1), pulled towards (cx, cy).
    private static func curve(_ x0: CGFloat, _ y0: CGFloat, _ cx: CGFloat, _ cy: CGFloat,
                              _ x1: CGFloat, _ y1: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x0, y: y0))
        p.addQuadCurve(to: CGPoint(x: x1, y: y1), control: CGPoint(x: cx, y: cy))
        return p
    }

    private static func line(_ points: [(CGFloat, CGFloat)]) -> Path {
        var p = Path()
        p.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        return p
    }

    private static func pen(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round)
    }

    static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255,
              green: Double((hex >> 8) & 0xFF) / 255,
              blue: Double(hex & 0xFF) / 255)
    }
}
