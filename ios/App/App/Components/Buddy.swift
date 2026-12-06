// Buddy.swift The children's characters: Miette and ten friends drawn in her
// 100-unit box, chosen in a child's profile and shown where the initial was.

import SwiftUI

/// A character a child can wear instead of their initial. None is a food
/// the app helps a family avoid.
enum Buddy: String, CaseIterable, Identifiable {
    case miette, strawberry, broccoli, carrot, avocado, apple, blueberry, lemon, pumpkin, pea, mushroom

    var id: String { rawValue }

    var name: String {
        switch self {
        case .miette: return String(localized: "Miette")
        case .strawberry: return String(localized: "Strawberry")
        case .broccoli: return String(localized: "Broccoli")
        case .carrot: return String(localized: "Carrot")
        case .avocado: return String(localized: "Avocado")
        case .apple: return String(localized: "Apple")
        case .blueberry: return String(localized: "Blueberry")
        case .lemon: return String(localized: "Lemon")
        case .pumpkin: return String(localized: "Pumpkin")
        case .pea: return String(localized: "Pea")
        case .mushroom: return String(localized: "Mushroom")
        }
    }

    /// The colour of the disc behind it, washed over the card colour.
    var tint: Color {
        switch self {
        case .miette: return MietteArt.rgb(0xF07A50)
        case .strawberry: return MietteArt.rgb(0xF0607A)
        case .broccoli: return MietteArt.rgb(0x6DBF4B)
        case .carrot: return MietteArt.rgb(0xF5A04A)
        case .avocado: return MietteArt.rgb(0x9CC24A)
        case .apple: return MietteArt.rgb(0xF0705E)
        case .blueberry: return MietteArt.rgb(0x7A88E8)
        case .lemon: return MietteArt.rgb(0xF5D03A)
        case .pumpkin: return MietteArt.rgb(0xF59A45)
        case .pea: return MietteArt.rgb(0x6CCB5A)
        case .mushroom: return MietteArt.rgb(0xB8956E)
        }
    }
}

/// One character. Lively, it breathes and blinks; with `pokes`, a tap makes
/// it hop. Still in lists, and always with Reduce Motion on.
struct BuddyView: View {
    let buddy: Buddy
    var size: CGFloat = 44
    var lively = false
    var pokes = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var poked = Date.distantPast

    var body: some View {
        let still = !lively || reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: still)) { timeline in
            let motion = CharacterMotion(at: timeline.date, since: poked, pose: .delighted, still: still)
            Canvas { context, canvasSize in
                BuddyArt.draw(buddy, motion, in: &context, side: canvasSize.width)
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .onTapGesture { poked = .now }
        /* Off unless it pokes, so a button around it keeps its taps. */
        .allowsHitTesting(pokes)
        .sensoryFeedback(.impact(weight: .light), trigger: poked)
        .accessibilityHidden(true)
    }
}

/// A character on a soft disc of its own colour, the size of the initial it
/// replaces.
struct BuddyBadge: View {
    let buddy: Buddy
    var size: CGFloat = 44
    var lively = false
    var pokes = false

    var body: some View {
        BuddyView(buddy: buddy, size: size * 0.9, lively: lively, pokes: pokes)
            .frame(width: size, height: size)
            .background {
                Circle().fill(Tone.surface)
                Circle().fill(buddy.tint.opacity(0.26))
            }
    }
}

/// The friends, with Miette's face and feet so the whole cast reads as one
/// family. Every number is the approved mockup's.
private enum BuddyArt {
    static let ink = MietteArt.rgb(0x2E1A12)
    static let blush = MietteArt.rgb(0xFF8F84)
    static let leaf = MietteArt.rgb(0x5DB357)

    static func draw(_ buddy: Buddy, _ m: CharacterMotion,
                     in context: inout GraphicsContext, side: CGFloat) {
        if buddy == .miette {
            MietteArt.draw(.happy, m, in: &context, side: side)
            return
        }
        context.scaleBy(x: side / 100, y: side / 100)
        context.fill(oval(50, 91, 22 - m.lift * 0.6, 3), with: .color(.black.opacity(0.1)))

        /* The breath is anchored at the feet, as Miette's is. */
        context.translateBy(x: 50, y: 88 - m.lift)
        context.scaleBy(x: 1 - m.breath * 0.5, y: 1 + m.breath)
        context.translateBy(x: -50, y: -88)

        switch buddy {
        case .miette: break
        case .strawberry: strawberry(m.eyes, in: &context)
        case .broccoli: broccoli(m.eyes, in: &context)
        case .carrot: carrot(m.eyes, in: &context)
        case .avocado: avocado(m.eyes, in: &context)
        case .apple: apple(m.eyes, in: &context)
        case .blueberry: blueberry(m.eyes, in: &context)
        case .lemon: lemon(m.eyes, in: &context)
        case .pumpkin: pumpkin(m.eyes, in: &context)
        case .pea: pea(m.eyes, in: &context)
        case .mushroom: mushroom(m.eyes, in: &context)
        }
    }

    // MARK: - The cast

    private static func strawberry(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0xA8243A, in: &context)
        let berry = shape(50, 38, [[70, 33, 80, 48, 75, 63], [70, 77, 59, 86, 50, 87],
                                   [41, 86, 30, 77, 25, 63], [20, 48, 30, 33, 50, 38]])
        context.fill(berry, with: glaze([0xFF8A8A, 0xE63E4C, 0xC02A3A], at: CGPoint(x: 41, y: 50), reach: 48))
        let seeds: [(CGFloat, CGFloat)] = [(33, 47), (67, 47), (27, 57), (73, 57), (41, 75),
                                           (59, 75), (50, 81), (32, 71), (68, 71)]
        for (x, y) in seeds {
            context.fill(oval(x, y, 1.3, 2), with: .color(MietteArt.rgb(0xFFE07A)))
        }
        face(1, eyes: eyes, in: &context)
        for degrees: CGFloat in [-72, -36, 0, 36, 72] {
            context.fill(turned(oval(50, 33, 4.2, 7.5), degrees, 50, 39), with: .color(MietteArt.rgb(0x3E9E4A)))
        }
        context.stroke(curve(50, 33, 50, 26, 54, 22), with: .color(MietteArt.rgb(0x2F7D3A)), style: pen(3))
    }

    private static func broccoli(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0x6E9A45, in: &context)
        let stalk = Path(roundedRect: CGRect(x: 31, y: 50, width: 38, height: 34), cornerRadius: 15)
        context.fill(stalk, with: .linearGradient(
            Gradient(colors: [MietteArt.rgb(0xD6EDB0), MietteArt.rgb(0xA8D07A)]),
            startPoint: CGPoint(x: 50, y: 50), endPoint: CGPoint(x: 50, y: 84)))
        let florets: [(CGFloat, CGFloat, CGFloat)] = [(34, 44, 12), (66, 44, 12), (50, 35, 15),
                                                      (38, 30, 10), (62, 30, 10), (50, 48, 10)]
        for (x, y, r) in florets {
            context.fill(oval(x, y, r, r), with: .color(MietteArt.rgb(0x3F9A4E)))
        }
        let buds: [(CGFloat, CGFloat, CGFloat)] = [(30, 41, 2), (43, 27, 2), (58, 25, 2),
                                                   (69, 40, 2), (53, 40, 1.8), (40, 46, 1.6)]
        for (x, y, r) in buds {
            context.fill(oval(x, y, r, r), with: .color(MietteArt.rgb(0x2F7E3D)))
        }
        face(11, eyes: eyes, in: &context)
    }

    private static func carrot(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0xC85A12, in: &context)
        let tops = MietteArt.rgb(0x4CAF50)
        context.fill(turned(oval(43, 30, 4, 10), -28, 43, 38), with: .color(tops))
        context.fill(oval(50, 27, 4.6, 11), with: .color(tops))
        context.fill(turned(oval(57, 30, 4, 10), 28, 57, 38), with: .color(tops))
        let root = shape(28, 48, [[28, 36, 72, 36, 72, 48], [72, 64, 60, 80, 50, 88],
                                  [40, 80, 28, 64, 28, 48]])
        context.fill(root, with: glaze([0xFFB766, 0xF5832A, 0xD9661A], at: CGPoint(x: 43, y: 54), reach: 40))
        var ridges = line([(31, 67), (37, 68)])
        ridges.addPath(line([(69, 63), (63, 64)]))
        ridges.addPath(line([(43, 79), (48, 80)]))
        context.stroke(ridges, with: .color(MietteArt.rgb(0xD2641A)), style: pen(1.8))
        face(-4, eyes: eyes, in: &context)
    }

    private static func avocado(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0x2F6A2A, in: &context)
        let skin = shape(50, 28, [[64, 28, 68, 40, 72, 50], [80, 68, 70, 88, 50, 88],
                                  [30, 88, 20, 68, 28, 50], [32, 40, 36, 28, 50, 28]])
        context.fill(skin, with: .color(MietteArt.rgb(0x3D7A33)))
        let flesh = shape(50, 33, [[61, 33, 64, 44, 67, 52], [74, 68, 64, 83, 50, 83],
                                   [36, 83, 26, 68, 33, 52], [36, 44, 39, 33, 50, 33]])
        context.fill(flesh, with: glaze([0xF1FAC8, 0xC6E486], at: CGPoint(x: 46, y: 50), reach: 40))
        context.fill(oval(50, 71, 9, 9), with: glaze([0xC48659, 0x8A5530], at: CGPoint(x: 47, y: 68), reach: 12))
        context.fill(oval(47, 68, 2.6, 1.8), with: .color(.white.opacity(0.35)))
        face(-5, eyes: eyes, in: &context)
    }

    private static func apple(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0xA82A26, in: &context)
        let fruit = shape(50, 40, [[58, 32, 78, 34, 78, 56], [78, 76, 64, 88, 56, 86],
                                   [53, 85, 47, 85, 44, 86], [36, 88, 22, 76, 22, 56],
                                   [22, 34, 42, 32, 50, 40]])
        context.fill(fruit, with: glaze([0xFF8C7A, 0xE5453C, 0xBE2E2A], at: CGPoint(x: 42, y: 51), reach: 50))
        context.fill(turned(oval(34, 47, 6, 3.4), -40, 34, 47), with: .color(.white.opacity(0.35)))
        context.stroke(curve(50, 41, 49, 32, 53, 26), with: .color(MietteArt.rgb(0x6D4C33)), style: pen(3.2))
        context.fill(blade(53, 32, 61, 23, 70, 27, 63, 36), with: .color(leaf))
        face(3, eyes: eyes, in: &context)
    }

    private static func blueberry(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0x33409A, in: &context)
        context.fill(oval(50, 60, 26, 26), with: glaze([0xA7B3F7, 0x6070DC, 0x3D49AE], at: CGPoint(x: 42, y: 50), reach: 47))
        context.fill(turned(oval(37, 46, 6, 3.2), -35, 37, 46), with: .color(.white.opacity(0.35)))
        var crown = line([(50, 30.5), (51.76, 34.57), (56.18, 35), (52.85, 37.93), (53.82, 42.26),
                          (50, 40), (46.18, 42.26), (47.15, 37.93), (43.82, 35), (48.24, 34.57)])
        crown.closeSubpath()
        context.fill(crown, with: .color(MietteArt.rgb(0x2C3685)))
        face(3, eyes: eyes, in: &context)
    }

    private static func lemon(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0xC99A0E, in: &context)
        context.fill(oval(19.5, 61, 4.5, 3.6), with: .color(MietteArt.rgb(0xF2C21B)))
        context.fill(oval(80.5, 61, 4.5, 3.6), with: .color(MietteArt.rgb(0xF2C21B)))
        context.fill(oval(50, 61, 29, 24), with: glaze([0xFFF59E, 0xFFDB45, 0xEDB712], at: CGPoint(x: 41, y: 51), reach: 52))
        context.fill(turned(oval(37, 48, 7, 3), -25, 37, 48), with: .color(.white.opacity(0.45)))
        context.fill(blade(50, 38, 55, 27, 66, 27, 61, 38), with: .color(leaf))
        face(3, eyes: eyes, in: &context)
    }

    private static func pumpkin(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0xB85A14, in: &context)
        context.stroke(curve(48, 40, 47, 32, 52, 29), with: .color(MietteArt.rgb(0x6D8B3A)), style: pen(5))
        context.fill(oval(35, 62, 15, 22), with: .color(MietteArt.rgb(0xEE8329)))
        context.fill(oval(65, 62, 15, 22), with: .color(MietteArt.rgb(0xEE8329)))
        let middle = oval(50, 62, 17, 24)
        context.fill(middle, with: glaze([0xFFBE73, 0xF58B2C], at: CGPoint(x: 44, y: 52), reach: 30))
        context.stroke(middle, with: .color(MietteArt.rgb(0xD96A1C)), lineWidth: 1.2)
        face(4, eyes: eyes, in: &context)
    }

    private static func pea(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0x3F8A2C, in: &context)
        var sprout = Path()
        sprout.move(to: CGPoint(x: 50, y: 37))
        sprout.addCurve(to: CGPoint(x: 60, y: 27), control1: CGPoint(x: 50, y: 29), control2: CGPoint(x: 55, y: 25))
        context.stroke(sprout, with: .color(MietteArt.rgb(0x4E9E35)), style: pen(2.6))
        context.fill(blade(53, 30, 47, 23, 42, 26, 46, 32), with: .color(MietteArt.rgb(0x6CC04A)))
        context.fill(oval(50, 61, 25, 25), with: glaze([0xC2EF98, 0x78C54F, 0x4F9A34], at: CGPoint(x: 42, y: 51), reach: 45))
        context.fill(turned(oval(38, 48, 6, 3.2), -35, 38, 48), with: .color(.white.opacity(0.35)))
        face(3, eyes: eyes, in: &context)
    }

    private static func mushroom(_ eyes: CGFloat, in context: inout GraphicsContext) {
        feet(0xBFA68C, in: &context)
        let stem = Path(roundedRect: CGRect(x: 33, y: 50, width: 34, height: 35), cornerRadius: 13)
        context.fill(stem, with: .color(MietteArt.rgb(0xF7EEE2)))
        context.stroke(stem, with: .color(MietteArt.rgb(0xE5D6C3)), lineWidth: 1.4)
        var cap = Path()
        cap.move(to: CGPoint(x: 18, y: 54))
        cap.addCurve(to: CGPoint(x: 82, y: 54), control1: CGPoint(x: 18, y: 30), control2: CGPoint(x: 82, y: 30))
        cap.addCurve(to: CGPoint(x: 74, y: 59), control1: CGPoint(x: 82, y: 58), control2: CGPoint(x: 78, y: 59))
        cap.addLine(to: CGPoint(x: 26, y: 59))
        cap.addCurve(to: CGPoint(x: 18, y: 54), control1: CGPoint(x: 22, y: 59), control2: CGPoint(x: 18, y: 58))
        cap.closeSubpath()
        context.fill(cap, with: glaze([0xE2AE86, 0xB27C54, 0x8C5C3B], at: CGPoint(x: 40, y: 42), reach: 58))
        let spots: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [(36, 43, 4, 3), (56, 39, 5, 3.4), (69, 49, 3, 2.2)]
        for (x, y, rx, ry) in spots {
            context.fill(oval(x, y, rx, ry), with: .color(MietteArt.rgb(0xF2D6BE).opacity(0.8)))
        }
        face(12, eyes: eyes, in: &context)
    }

    // MARK: - Shared parts

    /// Miette's eyes and smile, moved down by `dy`; a blink squashes the eyes.
    private static func face(_ dy: CGFloat, eyes: CGFloat, in context: inout GraphicsContext) {
        let open = max(eyes, 0.12)
        for x: CGFloat in [43, 57] {
            context.fill(oval(x, 56 + dy, 3.4, 4.2 * open), with: .color(ink))
            if open > 0.6 {
                context.fill(oval(x - 1.7, 54.4 + dy, 1.3, 1.3), with: .color(.white))
            }
        }
        context.stroke(curve(47, 63.2 + dy, 50, 65.8 + dy, 53, 63.2 + dy), with: .color(ink), style: pen(2.2))
        context.fill(oval(37, 63 + dy, 3.3, 2), with: .color(blush.opacity(0.8)))
        context.fill(oval(63, 63 + dy, 3.3, 2), with: .color(blush.opacity(0.8)))
    }

    private static func feet(_ hex: UInt32, in context: inout GraphicsContext) {
        context.fill(oval(42, 86, 5.5, 3.2), with: .color(MietteArt.rgb(hex)))
        context.fill(oval(58, 86, 5.5, 3.2), with: .color(MietteArt.rgb(hex)))
    }

    /// A radial glaze lit from the top left, as on Miette's dough.
    private static func glaze(_ hexes: [UInt32], at center: CGPoint, reach: CGFloat) -> GraphicsContext.Shading {
        let step = 1 / CGFloat(max(hexes.count - 1, 1))
        let stops = hexes.enumerated().map { i, hex in
            Gradient.Stop(color: MietteArt.rgb(hex), location: i == hexes.count - 1 ? 1 : CGFloat(i) * step * 1.2)
        }
        return .radialGradient(Gradient(stops: stops), center: center, startRadius: 0, endRadius: reach)
    }

    // MARK: - Geometry

    private static func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }

    /// A closed outline of cubic segments, each written c1x, c1y, c2x, c2y, x, y.
    private static func shape(_ x: CGFloat, _ y: CGFloat, _ segments: [[CGFloat]]) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x, y: y))
        for s in segments {
            p.addCurve(to: CGPoint(x: s[4], y: s[5]),
                       control1: CGPoint(x: s[0], y: s[1]), control2: CGPoint(x: s[2], y: s[3]))
        }
        p.closeSubpath()
        return p
    }

    /// A leaf: out along one curve, back along another.
    private static func blade(_ x0: CGFloat, _ y0: CGFloat, _ cx0: CGFloat, _ cy0: CGFloat,
                              _ x1: CGFloat, _ y1: CGFloat, _ cx1: CGFloat, _ cy1: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: x0, y: y0))
        p.addQuadCurve(to: CGPoint(x: x1, y: y1), control: CGPoint(x: cx0, y: cy0))
        p.addQuadCurve(to: CGPoint(x: x0, y: y0), control: CGPoint(x: cx1, y: cy1))
        p.closeSubpath()
        return p
    }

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

    /// Rotated about (x, y), as an SVG rotate(degrees x y).
    private static func turned(_ path: Path, _ degrees: CGFloat, _ x: CGFloat, _ y: CGFloat) -> Path {
        path.applying(CGAffineTransform(translationX: x, y: y)
            .rotated(by: degrees * CGFloat.pi / 180)
            .translatedBy(x: -x, y: -y))
    }

    private static func pen(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round)
    }
}
