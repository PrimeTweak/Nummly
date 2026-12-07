// StepScenes.swift The 21 scenes of cook mode: the cooking gesture drawn as in
// the approved artwork, with Miette dancing along in each one.

import SwiftUI

/// One scene per verb family, in a 320 x 210 box. Every number is the approved
/// artwork's, so the app and the mockups cannot drift apart.
enum StepScene: String {
    case pour, bake, stir, pan, serve, rest, peel, store, chop, blend, fold
    case spread, simmer, drain, mash, whisk, roll, check, grate, flip, cover

    static let box = CGSize(width: 320, height: 210)

    /// The moment a still frame shows under Reduce Motion: every part in
    /// place and Miette upright.
    var stillAt: Double { self == .flip ? 0 : 1 }

    /// Miette's face in the scene: asleep while the dish rests.
    var pose: MiettePose {
        switch self {
        case .chop, .stir, .blend, .mash, .roll, .cover: return .delighted
        case .simmer, .whisk, .pour, .peel, .fold, .spread, .grate, .check: return .happy
        case .pan, .flip, .bake, .serve: return .star
        case .rest: return .nap
        case .store: return .hello
        case .drain: return .meh
        }
    }

    /// Draws the scene at `t` seconds into its loop, in the 320 x 210 box.
    func draw(at t: Double, miette: CharacterMotion, dark: Bool, in g: GraphicsContext) {
        Draw.backdrop(g, dark: dark)
        let m = Dancer(pose: pose, motion: miette)
        switch self {
        case .chop: Draw.chop(g, t, m)
        case .simmer: Draw.simmer(g, t, m)
        case .pan: Draw.pan(g, t, m)
        case .flip: Draw.flip(g, t, m)
        case .stir: Draw.stir(g, t, m)
        case .whisk: Draw.whisk(g, t, m)
        case .blend: Draw.blend(g, t, m)
        case .pour: Draw.pour(g, t, m)
        case .bake: Draw.bake(g, t, m)
        case .serve: Draw.serve(g, t, m)
        case .rest: Draw.rest(g, t, m)
        case .peel: Draw.peel(g, t, m)
        case .store: Draw.store(g, t, m)
        case .fold: Draw.fold(g, t, m)
        case .spread: Draw.spread(g, t, m)
        case .drain: Draw.drain(g, t, m)
        case .mash: Draw.mash(g, t, m)
        case .roll: Draw.roll(g, t, m)
        case .check: Draw.check(g, t, m)
        case .grate: Draw.grate(g, t, m)
        case .cover: Draw.cover(g, t, m)
        }
    }
}

// MARK: - Motion

/// How a value eases between two keyframes, as the CSS timing curves did.
fileprivate enum Ease {
    case linear, inOut, easeIn, easeOut, strong

    func callAsFunction(_ x: Double) -> Double {
        switch self {
        case .linear: return x
        case .inOut: return x * x * (3 - 2 * x)
        case .easeIn: return x * x
        case .easeOut: return 1 - (1 - x) * (1 - x)
        case .strong: return x * x * x * (x * (6 * x - 15) + 10)
        }
    }
}

/// A looping keyframe track: values at fractions of the period, eased between
/// them. `ahead` starts the loop further on, as a negative CSS delay does.
fileprivate func key(_ t: Double, _ period: Double, _ stops: [(Double, CGFloat)],
                     _ ease: Ease = .inOut, ahead: Double = 0) -> CGFloat {
    let f = ((t + ahead) / period).truncatingRemainder(dividingBy: 1)
    let x = f < 0 ? f + 1 : f
    var previous = stops[0]
    for stop in stops {
        if x <= stop.0 {
            let span = stop.0 - previous.0
            guard span > 0 else { return stop.1 }
            return previous.1 + (stop.1 - previous.1) * CGFloat(ease((x - previous.0) / span))
        }
        previous = stop
    }
    return previous.1
}

/// A value going from `a` to `b` and back, `half` seconds each way.
fileprivate func swing(_ t: Double, _ half: Double, _ a: CGFloat, _ b: CGFloat,
                       _ ease: Ease = .inOut, ahead: Double = 0) -> CGFloat {
    key(t, half * 2, [(0, a), (0.5, b), (1, a)], ease, ahead: ahead)
}

/// A part's movement at one moment, around its pivot: shift, then turn, then
/// stretch, in the order a CSS transform list applies them.
fileprivate struct Move {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var turn: CGFloat = 0
    var sx: CGFloat = 1
    var sy: CGFloat = 1
    var alpha: CGFloat = 1
}

/// Steam's movement: rising from six points below to twenty above, fading in
/// then out.
fileprivate func rising(_ t: Double, _ period: Double, ahead: Double) -> Move {
    Move(y: key(t, period, [(0, 6), (1, -20)], ahead: ahead),
         alpha: key(t, period, [(0, 0), (0.3, 0.9), (1, 0)], ahead: ahead))
}

/// A drop's movement: falling `depth` points, fading in then out.
fileprivate func falling(_ t: Double, _ period: Double, _ depth: CGFloat, ahead: Double) -> Move {
    Move(y: key(t, period, [(0, 0), (1, depth)], .easeIn, ahead: ahead),
         alpha: key(t, period, [(0, 0), (0.15, 1), (1, 0)], .easeIn, ahead: ahead))
}

/// Miette in a scene: her pose and her breath.
fileprivate struct Dancer {
    let pose: MiettePose
    let motion: CharacterMotion

    /// Points of her own 100-unit box that she turns around.
    static let feet = CGPoint(x: 50, y: 94)
    static let middle = CGPoint(x: 50, y: 60)
    static let belly = CGPoint(x: 50, y: 56)

    /// Draws her with her top-left corner at (x, y), moved around `pivot`.
    func dance(_ g: GraphicsContext, x: CGFloat, y: CGFloat, size: CGFloat = 108,
               pivot: CGPoint = Dancer.feet, _ move: Move) {
        let k = size / 100
        var c = g.moved(move, around: CGPoint(x: x + pivot.x * k, y: y + pivot.y * k))
        c.translateBy(x: x, y: y)
        MietteArt.draw(pose, motion, in: &c, side: size)
    }
}

// MARK: - Painting

fileprivate typealias Stops = [(Double, UInt32)]

fileprivate func tone(_ hex: UInt32, _ alpha: Double = 1) -> Color {
    Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
          blue: Double(hex & 0xFF) / 255, opacity: alpha)
}

fileprivate func gradient(_ stops: Stops) -> Gradient {
    Gradient(stops: stops.map { Gradient.Stop(color: tone($0.1), location: CGFloat($0.0)) })
}

fileprivate func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
}

fileprivate func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> Path {
    Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r, style: .circular)
}

fileprivate extension GraphicsContext {
    /// This context with a part's movement applied around `pivot`.
    func moved(_ m: Move, around pivot: CGPoint) -> GraphicsContext {
        var g = self
        g.translateBy(x: pivot.x + m.x, y: pivot.y + m.y)
        g.rotate(by: .degrees(Double(m.turn)))
        g.scaleBy(x: abs(m.sx) < 0.001 ? 0.001 : m.sx, y: abs(m.sy) < 0.001 ? 0.001 : m.sy)
        g.translateBy(x: -pivot.x, y: -pivot.y)
        g.opacity *= Double(m.alpha)
        return g
    }

    func faded(_ alpha: Double) -> GraphicsContext {
        var g = self
        g.opacity *= alpha
        return g
    }

    func paint(_ p: Path, _ hex: UInt32, _ alpha: Double = 1) {
        self.fill(p, with: .color(tone(hex, alpha)))
    }

    /// A gradient from the top of the shape's own box to its bottom.
    func paint(_ p: Path, down stops: Stops) {
        let b = p.boundingRect
        self.fill(p, with: .linearGradient(gradient(stops), startPoint: CGPoint(x: b.minX, y: b.minY),
                                           endPoint: CGPoint(x: b.minX, y: b.maxY)))
    }

    /// A gradient from the left of the shape's own box to its right.
    func paint(_ p: Path, across stops: Stops) {
        let b = p.boundingRect
        self.fill(p, with: .linearGradient(gradient(stops), startPoint: CGPoint(x: b.minX, y: b.minY),
                                           endPoint: CGPoint(x: b.maxX, y: b.minY)))
    }

    /// A round gradient stretched to the shape's box: center and radius are
    /// fractions of that box, so a wide plate gets a wide glow.
    func glow(_ p: Path, _ colors: Gradient, at cx: CGFloat, _ cy: CGFloat, radius r: CGFloat) {
        let b = p.boundingRect
        guard b.width > 0, b.height > 0 else { return }
        var g = self
        g.translateBy(x: b.minX, y: b.minY)
        g.scaleBy(x: b.width, y: b.height)
        let unit = p.applying(CGAffineTransform(scaleX: 1 / b.width, y: 1 / b.height)
            .translatedBy(x: -b.minX, y: -b.minY))
        g.fill(unit, with: .radialGradient(colors, center: CGPoint(x: cx, y: cy),
                                           startRadius: 0, endRadius: r))
    }

    func glow(_ p: Path, _ stops: Stops, at cx: CGFloat, _ cy: CGFloat, radius r: CGFloat) {
        glow(p, gradient(stops), at: cx, cy, radius: r)
    }

    func line(_ p: Path, _ hex: UInt32, _ width: CGFloat, _ alpha: Double = 1,
              cap: CGLineCap = .round) {
        self.stroke(p, with: .color(tone(hex, alpha)),
                    style: StrokeStyle(lineWidth: width, lineCap: cap, lineJoin: .round))
    }
}

// MARK: - Outlines

/// Reads SVG path data, so each outline is the artwork's own. Takes M L H V C
/// S Q Z, absolute and relative: the artwork uses nothing else.
fileprivate struct PathReader {
    let text: [Character]
    var at = 0

    mutating func skip() {
        while at < text.count, text[at] == " " || text[at] == "," { at += 1 }
    }

    mutating func hasMore() -> Bool {
        skip()
        return at < text.count
    }

    mutating func letter() -> Character? {
        skip()
        guard at < text.count, text[at].isLetter else { return nil }
        at += 1
        return text[at - 1]
    }

    mutating func number() -> CGFloat? {
        skip()
        var digits = ""
        if at < text.count, text[at] == "-" || text[at] == "+" {
            digits.append(text[at])
            at += 1
        }
        var dot = false
        while at < text.count {
            let c = text[at]
            if c.isASCII && c.isNumber {
                digits.append(c)
            } else if c == ".", !dot {
                dot = true
                digits.append(digits.isEmpty || digits == "-" || digits == "+" ? "0." : ".")
            } else {
                break
            }
            at += 1
        }
        return Double(digits).map { CGFloat($0) }
    }

    mutating func point(from origin: CGPoint) -> CGPoint? {
        guard let x = number(), let y = number() else { return nil }
        return CGPoint(x: origin.x + x, y: origin.y + y)
    }
}

fileprivate func svg(_ data: String) -> Path {
    var reader = PathReader(text: Array(data))
    var path = Path()
    var pen = CGPoint.zero
    var start = CGPoint.zero
    var lastControl: CGPoint?
    var command: Character = "M"
    while reader.hasMore() {
        if let letter = reader.letter() { command = letter }
        let origin = command.isLowercase ? pen : .zero
        switch command {
        case "M", "m":
            guard let p = reader.point(from: origin) else { return path }
            path.move(to: p)
            pen = p
            start = p
            lastControl = nil
            command = command == "m" ? "l" : "L"
        case "L", "l":
            guard let p = reader.point(from: origin) else { return path }
            path.addLine(to: p)
            pen = p
            lastControl = nil
        case "H", "h":
            guard let x = reader.number() else { return path }
            pen = CGPoint(x: origin.x + x, y: pen.y)
            path.addLine(to: pen)
            lastControl = nil
        case "V", "v":
            guard let y = reader.number() else { return path }
            pen = CGPoint(x: pen.x, y: origin.y + y)
            path.addLine(to: pen)
            lastControl = nil
        case "C", "c":
            guard let c1 = reader.point(from: origin), let c2 = reader.point(from: origin),
                  let p = reader.point(from: origin) else { return path }
            path.addCurve(to: p, control1: c1, control2: c2)
            pen = p
            lastControl = c2
        case "S", "s":
            /* The first control mirrors the last one, or sits on the pen. */
            var c1 = pen
            if let last = lastControl { c1 = CGPoint(x: 2 * pen.x - last.x, y: 2 * pen.y - last.y) }
            guard let c2 = reader.point(from: origin), let p = reader.point(from: origin) else { return path }
            path.addCurve(to: p, control1: c1, control2: c2)
            pen = p
            lastControl = c2
        case "Q", "q":
            guard let c = reader.point(from: origin), let p = reader.point(from: origin) else { return path }
            path.addQuadCurve(to: p, control: c)
            pen = p
            lastControl = nil
        case "Z", "z":
            path.closeSubpath()
            pen = start
            lastControl = nil
            /* Only a new command may follow a close. */
            command = " "
        default:
            return path
        }
    }
    return path
}

/// The outlines drawn more than once, each at the origin and moved into place.
fileprivate enum Outline {
    static let bowl = svg("M-75 0h150c0 42-31 68-75 68s-75-26-75-68z")
    static let bowlBand = svg("M-65 18c8 22 30 38 65 40")
    static let bowlRipple = svg("M-40 1c14-6 30 6 44 0s28-6 38 0")
    static let flame = svg("M0 0c-6 0-9-5-7-10 2-5 5-7 7-13 2 6 5 8 7 13 2 5-1 10-7 10z")
        .applying(CGAffineTransform(scaleX: 0.6, y: 0.6))
    static let steam = svg("M0 0c-8-10 8-16 0-28")
    static let heat = svg("M0 0c-5-7 5-11 0-18")
    static let sizzle = svg("M0 0q-4-6 0-12")
    static let drop = svg("M0 0c-3 5-3 8 0 9 3-1 3-4 0-9z")
    static let slice = svg("M0 0c0-4.42 3.58-8 8-8s8 3.58 8 8")
    static let wire = svg("M204 54c-14 24-14 52 0 66 14-14 14-42 0-66")
    static let star = svg("M0-14L4-4 14-3 6 4 8 14 0 8-8 14-6 4-14-3-4-4z")
        .applying(CGAffineTransform(scaleX: 0.5, y: 0.5))
    static let sparkle = svg("M0-14L3-3 14 0 3 3 0 14-3 3-14 0-3-3z")
        .applying(CGAffineTransform(scaleX: 0.8, y: 0.8))
}

// MARK: - The scenes

fileprivate enum Draw {
    // Shared props

    static func backdrop(_ g: GraphicsContext, dark: Bool) {
        let stops: [Gradient.Stop] = dark
            ? [.init(color: .white.opacity(0.09), location: 0), .init(color: .white.opacity(0.05), location: 0.7),
               .init(color: .white.opacity(0), location: 1)]
            : [.init(color: tone(0xFFF4EA), location: 0), .init(color: tone(0xFCE7D8), location: 0.7),
               .init(color: tone(0xF8DCC8, 0), location: 1)]
        g.glow(oval(178, 106, 140, 100), Gradient(stops: stops), at: 0.56, 0.48, radius: 0.58)
    }

    static func ground(_ g: GraphicsContext, _ cx: CGFloat, _ rx: CGFloat, _ y: CGFloat = 186) {
        g.paint(oval(cx, y, rx, 8), 0x7A4E33, 0.12)
    }

    /// Gas flames under a pan, each flickering a beat after the last.
    static func flames(_ g: GraphicsContext, _ t: Double, cx: CGFloat, y: CGFloat, spread: CGFloat) {
        for k in 0..<5 {
            let x = cx + (CGFloat(k) - 2) * spread
            let ahead = Double(k) * 0.13
            let flick = Move(sx: swing(t, 0.4, 1, 0.92, ahead: ahead),
                             sy: swing(t, 0.4, 0.85, 1.08, ahead: ahead))
            g.moved(flick, around: CGPoint(x: x, y: y))
                .paint(Outline.flame.offsetBy(dx: x, dy: y), down: [(0, 0xFFC170), (0.45, 0x78AEFF), (1, 0x2F6FE0)])
        }
    }

    static func burner(_ g: GraphicsContext, cx: CGFloat, y: CGFloat, width w: CGFloat) {
        g.paint(box(cx - w / 2, y, w, 9, 4.5), 0x3B3431)
    }

    /// Soft white wisps, half a second apart.
    static func steam(_ g: GraphicsContext, _ t: Double, xs: [CGFloat], y: CGFloat, period: Double = 2) {
        g.drawLayer { layer in
            layer.addFilter(.blur(radius: 2.2))
            for (k, x) in xs.enumerated() {
                layer.moved(rising(t, period, ahead: Double(k) * 0.5), around: .zero)
                    .line(Outline.steam.offsetBy(dx: x, dy: y), 0xFFFFFF, 6)
            }
        }
    }

    static func bowl(_ g: GraphicsContext, cx: CGFloat, y: CGFloat, fill: UInt32 = 0xE9A07A,
                     top: UInt32 = 0xF6C9A8, band: UInt32 = 0xD77A57) {
        g.paint(Outline.bowl.offsetBy(dx: cx, dy: y), across: [(0, 0xE7DFD3), (0.42, 0xFFFDF9), (1, 0xD8CDBD)])
        g.line(Outline.bowlBand.offsetBy(dx: cx, dy: y), band, 5, 0.5)
        g.paint(oval(cx, y, 75, 14), 0xD9CDBD)
        g.paint(oval(cx, y + 1, 69, 10.5), fill)
        g.line(Outline.bowlRipple.offsetBy(dx: cx, dy: y), top, 3)
    }

    /// The enamel pot: rounded at the bottom, with two handles.
    static func pot(_ g: GraphicsContext, cx: CGFloat, y: CGFloat, deep: CGFloat = 56, water: Bool = true) {
        let h: CGFloat = 58
        var body = Path()
        body.move(to: CGPoint(x: cx - h, y: y))
        body.addLine(to: CGPoint(x: cx + h, y: y))
        body.addArc(tangent1End: CGPoint(x: cx + h, y: y + deep), tangent2End: CGPoint(x: cx - h, y: y + deep), radius: 18)
        body.addArc(tangent1End: CGPoint(x: cx - h, y: y + deep), tangent2End: CGPoint(x: cx - h, y: y), radius: 18)
        body.closeSubpath()
        g.paint(body, across: [(0, 0xB5402A), (0.38, 0xE26A47), (1, 0xA9361F)])
        var shine = Path()
        shine.move(to: CGPoint(x: cx - h + 9, y: y + 9))
        shine.addLine(to: CGPoint(x: cx - h + 9, y: y + deep - 13))
        g.line(shine, 0xFFFFFF, 5, 0.2)
        g.paint(box(cx - h - 18, y + 8, 22, 9, 4.5), 0x8E2E1B)
        g.paint(box(cx + h - 4, y + 8, 22, 9, 4.5), 0x8E2E1B)
        g.paint(oval(cx, y, h + 2, 10), 0x9A3420)
        if water {
            g.paint(oval(cx, y + 1, h - 3, 7.5), down: [(0, 0xE3F0F4), (1, 0xB9D3DD)])
        }
    }

    /// The cast-iron skillet, its wooden handle tilted up to the right.
    static func skillet(_ g: GraphicsContext, cx: CGFloat, y: CGFloat) {
        let rx: CGFloat = 66
        let ry: CGFloat = 24
        let hinge = CGPoint(x: cx + rx, y: y - 4)
        let tilt = CGAffineTransform(translationX: hinge.x, y: hinge.y)
            .rotated(by: -8 * CGFloat.pi / 180)
            .translatedBy(x: -hinge.x, y: -hinge.y)
        g.paint(box(cx + rx - 8, y - 10, 62, 12, 6).applying(tilt), down: [(0, 0xC98B52), (1, 0x9A6234)])
        g.paint(oval(cx, y + 6, rx, ry), down: [(0, 0x3C3836), (1, 0x151413)])
        g.glow(oval(cx, y, rx - 8, ry - 6), [(0, 0x5A5653), (0.7, 0x2E2B29), (1, 0x1E1C1B)], at: 0.45, 0.4, radius: 0.7)
        g.paint(oval(cx - 14, y - 6, 22, 5), 0xFFE7A6, 0.2)
    }

    static func cubes(_ g: GraphicsContext, _ pieces: [(CGFloat, CGFloat, CGFloat)]) {
        for (k, (x, y, turn)) in pieces.enumerated() {
            g.moved(Move(turn: turn), around: CGPoint(x: x + 4, y: y + 3))
                .paint(box(x, y, 9, 7, 2), k % 2 == 0 ? 0xF4E6C8 : 0xE9CFA0)
        }
    }

    /// A lowercase z of the given type size, its baseline at y.
    static func snore(x: CGFloat, baseline y: CGFloat, size: CGFloat) -> Path {
        let w = size * 0.48
        let h = size * 0.52
        var z = Path()
        z.move(to: CGPoint(x: x, y: y - h))
        z.addLine(to: CGPoint(x: x + w, y: y - h))
        z.addLine(to: CGPoint(x: x, y: y))
        z.addLine(to: CGPoint(x: x + w, y: y))
        return z
    }

    /// A snowflake: four strokes crossing at the center.
    static func flake(_ cx: CGFloat, _ cy: CGFloat) -> Path {
        var p = Path()
        for k in 0..<4 {
            let a = Double(k) * Double.pi / 4
            let dx = CGFloat(Foundation.cos(a)) * 5
            let dy = CGFloat(Foundation.sin(a)) * 5
            p.move(to: CGPoint(x: cx - dx, y: cy - dy))
            p.addLine(to: CGPoint(x: cx + dx, y: cy + dy))
        }
        return p
    }

    // Chop: the knife comes down, the pieces hop, Miette hops with them.

    static func chop(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 195, 115)
        g.paint(box(98, 134, 194, 40, 12), down: [(0, 0xC38A52), (1, 0xA8723F)])
        g.paint(box(98, 128, 194, 36, 12), down: [(0, 0xEBC596), (1, 0xD7A56E)])
        g.line(svg("M114 142c30-3 60 3 90 0s50-3 70 1"), 0xB98352, 1.2, 0.35)
        let hop: (Double) -> GraphicsContext = { ahead in
            g.moved(Move(y: key(t, 0.7, [(0, 0), (0.4, 0), (0.55, -7), (1, 0)], .easeOut, ahead: ahead)),
                    around: .zero)
        }
        hop(0).line(Outline.slice.offsetBy(dx: 112, dy: 132), 0xC7A0D6, 5)
        hop(0.2).line(Outline.slice.offsetBy(dx: 132, dy: 132), 0xC7A0D6, 5)
        let garlic = oval(160, 129, 6.5, 4.5)
        hop(0.35).paint(garlic, 0xF7EEDC)
        hop(0.35).line(garlic, 0xE2D0AE, 1.2)
        hop(0.5).paint(box(172, 122, 12, 10, 3), 0xF3CBA8)

        let blade = svg("M190 108h78v8c-24 10-52 13-82 6z")
        let knife = g.moved(Move(turn: key(t, 0.7, [(0, -26), (0.45, 4), (0.55, 4), (1, -26)])),
                            around: CGPoint(x: 306, y: 115))
        knife.paint(blade, down: [(0, 0xFBFBFC), (0.55, 0xD9DCE1), (1, 0xAEB3BB)])
        knife.line(blade, 0x9EA4AD, 0.8)
        knife.line(svg("M194 110h72"), 0xFFFFFF, 1.4, 0.8)
        knife.paint(box(266, 104, 40, 14, 6), down: [(0, 0x5A3B2C), (1, 0x3A2418)])
        knife.paint(oval(278, 111, 1.8, 1.8), 0xD9C2A5)
        knife.paint(oval(294, 111, 1.8, 1.8), 0xD9C2A5)

        let dy = key(t, 0.7, [(0, 0), (0.4, -16), (0.7, 0), (1, 0)])
        let sx = key(t, 0.7, [(0, 1.06), (0.4, 0.95), (0.7, 1), (1, 1.06)])
        let sy = key(t, 0.7, [(0, 0.92), (0.4, 1.06), (0.7, 1), (1, 0.92)])
        m.dance(g, x: 0, y: 80, Move(y: dy, sx: sx, sy: sy))
    }

    // Simmer: bubbles and steam over the flames, Miette bobbing.

    static func simmer(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 196, 90)
        flames(g, t, cx: 196, y: 166, spread: 13)
        burner(g, cx: 196, y: 166, width: 124)
        pot(g, cx: 196, y: 92)
        let bubbles: [(CGFloat, CGFloat, Double)] = [(172, 3, 0), (190, 2.4, 0.4), (206, 3.4, 0.8),
                                                     (222, 2, 1.1), (182, 2, 1.4)]
        for (x, r, ahead) in bubbles {
            let rise = Move(y: key(t, 1.6, [(0, 4), (1, -26)], .easeIn, ahead: ahead),
                            alpha: key(t, 1.6, [(0, 0), (0.2, 1), (1, 0)], .easeIn, ahead: ahead))
            g.moved(rise, around: .zero).paint(oval(x, 90, r, r), 0xFFFFFF, 0.9)
        }
        steam(g, t, xs: [172, 196, 220], y: 70)
        let dy = key(t, 1.6, [(0, 0), (0.5, -6), (1, 0)])
        let turn = key(t, 1.6, [(0, -4), (0.5, 4), (1, -4)])
        m.dance(g, x: 6, y: 78, Move(y: dy, turn: turn))
    }

    // Pan: the pan shakes, the pieces fly, Miette dances.

    static func pan(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 190, 96)
        flames(g, t, cx: 186, y: 170, spread: 14)
        burner(g, cx: 186, y: 170, width: 120)
        let shakeX = key(t, 1.2, [(0, 0), (0.15, -6), (0.3, 4), (0.6, 0), (1, 0)])
        let shakeY = key(t, 1.2, [(0, 0), (0.15, 4), (0.3, -2), (0.6, 0), (1, 0)])
        let shakeTurn = key(t, 1.2, [(0, 0), (0.15, -3), (0.3, 2), (0.6, 0), (1, 0)])
        skillet(g.moved(Move(x: shakeX, y: shakeY, turn: shakeTurn), around: CGPoint(x: 120, y: 118)),
                cx: 186, y: 136)
        let tossY = key(t, 1.2, [(0, 0), (0.3, -30), (0.6, 0), (1, 0)])
        let tossTurn = key(t, 1.2, [(0, 0), (0.3, 10), (0.6, 0), (1, 0)])
        cubes(g.moved(Move(y: tossY, turn: tossTurn), around: CGPoint(x: 188, y: 135)),
              [(160, 118, -12), (176, 124, 18), (192, 114, 8), (206, 124, -20), (182, 128, 0)])
        for (k, x) in [CGFloat(170), 186, 202].enumerated() {
            g.moved(rising(t, 1, ahead: Double(k) * 0.3), around: .zero)
                .line(Outline.sizzle.offsetBy(dx: x, dy: 100), 0xB9A79A, 2)
        }
        m.dance(g, x: 2, y: 80, Move(y: swing(t, 0.6, 0, -8), turn: swing(t, 0.6, -12, 12)))
    }

    // Flip: the pancake turns over in the air, Miette backflips.

    static func flip(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 190, 96)
        flames(g, t, cx: 186, y: 172, spread: 14)
        burner(g, cx: 186, y: 172, width: 120)
        skillet(g, cx: 186, y: 140)
        let up = key(t, 1.8, [(0, 0), (0.15, 0), (0.35, -46), (0.5, -58), (0.65, -30), (0.85, 0), (1, 0)])
        let face = key(t, 1.8, [(0, 1), (0.15, 1), (0.35, -0.6), (0.5, -1), (0.65, 0.4), (0.85, 1), (1, 1)])
        let cake = g.moved(Move(y: up, sy: face), around: CGPoint(x: 190, y: 128))
        cake.glow(oval(190, 128, 38, 10), [(0, 0xF4C77F), (1, 0xD99A45)], at: 0.45, 0.4, radius: 0.7)
        cake.paint(oval(184, 125, 12, 3), 0xFBE0A9, 0.8)
        let jump = key(t, 1.8, [(0, 0), (0.15, 0), (0.5, -40), (0.85, 0), (1, 0)], .strong)
        let turn = key(t, 1.8, [(0, 0), (0.15, 0), (0.5, -180), (0.85, -360), (1, -360)], .strong)
        m.dance(g, x: 0, y: 80, pivot: Dancer.belly, Move(y: jump, turn: turn))
    }

    // Stir: the spoon goes round the bowl, Miette spins.

    static func stir(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 192, 96)
        let reach = key(t, 1.4, [(0, -26), (0.5, 18), (1, -26)])
        let lean = key(t, 1.4, [(0, -14), (0.5, 14), (1, -14)])
        let spoon = g.moved(Move(x: reach, turn: lean), around: CGPoint(x: 208.5, y: 137))
        spoon.paint(box(204, 44, 9, 78, 4.5), across: [(0, 0xD79B60), (1, 0xB57841)])
        spoon.paint(oval(208.5, 124, 10, 13), across: [(0, 0xD79B60), (1, 0xB57841)])
        bowl(g, cx: 192, y: 118)
        g.moved(Move(x: key(t, 1.4, [(0, -6), (0.5, 6), (1, -6)])), around: .zero)
            .line(svg("M160 119c14-6 30 6 44 0s22-6 30 0"), 0xF6C9A8, 3)
        let spin = key(t, 2.8, [(0, 0), (0.4, 0), (0.7, 360), (1, 360)], .strong)
        m.dance(g, x: 0, y: 80, pivot: Dancer.middle, Move(turn: spin))
    }

    // Whisk: the whisk rattles, the froth swells, Miette shakes.

    static func whisk(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 192, 96)
        bowl(g, cx: 192, y: 118, fill: 0xF6D98F, top: 0xFFF0C2, band: 0xE0B455)
        let froth: [(CGFloat, CGFloat, Double)] = [(168, 4, 0), (186, 5, 0.2), (214, 4, 0.4), (226, 3, 0.1)]
        for (x, r, ahead) in froth {
            let s = swing(t, 0.5, 0.8, 1.15, ahead: ahead)
            g.moved(Move(sx: s, sy: s), around: CGPoint(x: x, y: 114)).paint(oval(x, 114, r, r), 0xFFF3D6)
        }
        let whisk = g.moved(Move(turn: swing(t, 0.25, -12, 12)), around: CGPoint(x: 204, y: 28))
        for a in [CGFloat(-22), 0, 22] {
            whisk.moved(Move(turn: a), around: CGPoint(x: 204, y: 92)).line(Outline.wire, 0xC9CDD3, 2.2)
        }
        whisk.paint(box(200, 28, 8, 30, 4), 0xC98B52)
        m.dance(g, x: 0, y: 80, Move(x: swing(t, 0.12, -3, 3, .linear), turn: swing(t, 0.12, -3, 3, .linear)))
    }

    // Blend: the jar rattles and whirls, Miette is dizzy under orbiting stars.

    static func blend(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 196, 80)
        let rattle = Move(x: swing(t, 0.1, -3, 3, .linear), turn: swing(t, 0.1, -3, 3, .linear))
        let jar = g.moved(rattle, around: CGPoint(x: 203, y: 146))
        let glass = svg("M150 50h92l-10 96h-72z")
        jar.faded(0.9).paint(glass, across: [(0, 0xEAF4F7), (1, 0xCFE3EA)])
        jar.line(glass, 0xB7CDD6, 1.5)
        jar.paint(svg("M160 96c20-14 52 14 72 0v44h-66z"), 0x9FCF7A, 0.85)
        let whirl = CGFloat((t / 0.5).truncatingRemainder(dividingBy: 1) * 360)
        jar.moved(Move(turn: whirl), around: CGPoint(x: 196, y: 112))
            .line(svg("M196 104c-14 0-14 16 0 16s14-16 0-16"), 0xFFFFFF, 2.5, 0.8)
        jar.paint(box(146, 40, 100, 12, 5), 0x3B3431)
        jar.line(svg("M242 70h10c4.42 0 8 3.58 8 8v30c0 4.42-3.58 8-8 8h-12"), 0xB7CDD6, 5, cap: .butt)
        g.paint(svg("M146 146h100l6 26h-112z"), down: [(0, 0xE26A47), (1, 0xA9361F)])
        g.paint(oval(196, 160, 6, 6), 0xFFE2D6)
        let sway = key(t, 2, [(0, -10), (0.5, 10), (1, -10)])
        let lift = key(t, 2, [(0, 0), (0.5, -4), (1, 0)])
        m.dance(g, x: 0, y: 80, pivot: Dancer.middle, Move(y: lift, turn: sway))
        for ahead in [0.0, 0.6, 1.2] {
            let x = key(t, 1.8, [(0, -14), (0.25, 10), (0.5, 26), (0.75, 10), (1, -14)], .linear, ahead: ahead)
            let y = key(t, 1.8, [(0, -34), (0.25, -40), (0.5, -34), (0.75, -28), (1, -34)], .linear, ahead: ahead)
            g.moved(Move(x: x, y: y), around: .zero).paint(Outline.star.offsetBy(dx: 54, dy: 96), 0xFFC64A)
        }
    }

    // Pour: the jug tips and pours, Miette rises on tiptoe.

    static func pour(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 186, 96)
        let flow = key(t, 2.4, [(0, 0), (0.25, 0), (0.35, 1), (0.65, 1), (0.75, 0), (1, 0)])
        g.moved(Move(sy: flow, alpha: flow), around: CGPoint(x: 200, y: 42))
            .line(svg("M206 42c-6 20-10 46-12 74"), 0xF7E6B5, 6)
        bowl(g, cx: 186, y: 122, fill: 0xF7E6B5, top: 0xFFF6DA, band: 0xE0B455)
        let tip = key(t, 2.4, [(0, 0), (0.3, -38), (0.7, -38), (1, 0)])
        let jug = g.moved(Move(turn: tip), around: CGPoint(x: 218.5, y: 50))
        let body = svg("M214 34h44l-4 54h-36z")
        jug.paint(body, across: [(0, 0xFFFDF9), (1, 0xDCD2C4)])
        jug.line(body, 0xD3C8B8, 1.2)
        jug.paint(svg("M216 52h40l-2 34h-36z"), 0xF7E6B5)
        jug.line(svg("M258 44c14 0 14 26 0 28"), 0xD3C8B8, 5, cap: .butt)
        let spout = svg("M214 34l-8 4 8 4")
        jug.paint(spout, 0xFFFDF9)
        jug.line(spout, 0xD3C8B8, 1.2)
        let rise = key(t, 2.4, [(0, 0), (0.3, -8), (0.7, -8), (1, 0)])
        let lean = key(t, 2.4, [(0, 0), (0.3, 10), (0.7, 10), (1, 0)])
        m.dance(g, x: 0, y: 80, Move(y: rise, turn: lean))
    }

    // Bake: the oven glows, Miette peeks in.

    static func bake(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 196, 86)
        g.paint(box(132, 40, 130, 130, 16), down: [(0, 0xF1ECE6), (1, 0xD9D1C7)])
        g.paint(box(132, 40, 130, 24, 12), 0x3B3431)
        for x in [CGFloat(150), 168, 186] {
            g.paint(oval(x, 52, 5, 5), 0xE9E4DE)
        }
        g.paint(box(146, 76, 102, 72, 10), 0x2A211C)
        g.faded(Double(swing(t, 1.6, 0.65, 1)))
            .glow(box(150, 80, 94, 64, 8), [(0, 0xFFB357), (1, 0x8A3A1C)], at: 0.5, 0.6, radius: 0.7)
        g.line(svg("M168 128c6-8 20-8 26 0s20 8 26 0"), 0xFFD9A1, 3, 0.8)
        g.paint(box(150, 154, 94, 6, 3), 0xB9AFA3)
        for (k, x) in [CGFloat(170), 198, 226].enumerated() {
            g.moved(rising(t, 2, ahead: Double(k) * 0.5), around: .zero)
                .line(Outline.heat.offsetBy(dx: x, dy: 34), 0xF5B38C, 3, 0.7)
        }
        let dx = key(t, 2, [(0, 0), (0.4, 10), (0.6, 10), (1, 0)])
        let dy = key(t, 2, [(0, 0), (0.4, -6), (0.6, -6), (1, 0)])
        let turn = key(t, 2, [(0, 0), (0.4, 12), (0.6, 12), (1, 0)])
        m.dance(g, x: 6, y: 80, Move(x: dx, y: dy, turn: turn))
    }

    // Serve: the plate slides in under sparkles, Miette presents it.

    static func serve(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 200, 100)
        steam(g, t, xs: [188, 212], y: 96)
        let slide = Move(x: key(t, 2.4, [(0, 40), (0.25, 0), (1, 0)]),
                         alpha: key(t, 2.4, [(0, 0), (0.25, 1), (1, 1)]))
        let plate = g.moved(slide, around: .zero)
        plate.paint(oval(200, 146, 98, 28), 0xD8CDBD)
        plate.glow(oval(200, 141, 94, 25), [(0, 0xFFFFFF), (1, 0xE6DED2)], at: 0.5, 0.4, radius: 0.6)
        plate.paint(oval(200, 139, 66, 16), 0xF1E9DD)
        plate.glow(svg("M160 138c0-28 80-28 80 0z"), [(0, 0xF6B48C), (1, 0xD9714B)], at: 0.45, 0.35, radius: 0.7)
        plate.paint(oval(184, 122, 6, 6), 0x8BBF6A)
        plate.paint(oval(208, 118, 6, 6), 0x7DB35C)
        plate.paint(oval(222, 128, 5, 5), 0x8BBF6A)
        let sparkles: [(CGFloat, CGFloat, Double)] = [(150, 92, 0), (262, 96, 0.4), (232, 64, 0.8)]
        for (x, y, ahead) in sparkles {
            let s = key(t, 1.2, [(0, 0.4), (0.5, 1.1), (1, 0.4)], ahead: ahead)
            let turn = key(t, 1.2, [(0, 0), (0.5, 45), (1, 0)], ahead: ahead)
            let alpha = key(t, 1.2, [(0, 0.2), (0.5, 1), (1, 0.2)], ahead: ahead)
            g.moved(Move(turn: turn, sx: s, sy: s, alpha: alpha), around: CGPoint(x: x, y: y))
                .paint(Outline.sparkle.offsetBy(dx: x, dy: y), 0xFFC64A)
        }
        let lift = key(t, 1.2, [(0, 0), (0.5, 1), (1, 0)])
        m.dance(g, x: 2, y: 88, Move(y: -10 * lift, sx: 1 + 0.05 * lift, sy: 1 + 0.05 * lift))
    }

    // Rest: the lid is on, the steam slows, Miette naps.

    static func rest(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 196, 90)
        pot(g, cx: 196, y: 96, deep: 52, water: false)
        g.paint(oval(196, 88, 58, 10), 0xC2492D)
        g.paint(box(186, 72, 20, 10, 5), 0x8E2E1B)
        steam(g, t, xs: [182, 210], y: 70, period: 3.6)
        let breath = key(t, 3, [(0, 0), (0.5, 1), (1, 0)])
        m.dance(g, x: 2, y: 82, Move(sx: 1 + 0.04 * breath, sy: 1 - 0.05 * breath))
        for (k, size) in [CGFloat(14), 18, 22].enumerated() {
            let ahead = Double(k) * 0.9
            let drift = Move(x: key(t, 2.7, [(0, 0), (1, 22)], .easeOut, ahead: ahead),
                             y: key(t, 2.7, [(0, 0), (1, -40)], .easeOut, ahead: ahead),
                             alpha: key(t, 2.7, [(0, 0), (0.2, 1), (1, 0)], .easeOut, ahead: ahead))
            g.moved(drift, around: .zero).line(snore(x: 86, baseline: 92, size: size), 0xC9A68A, size * 0.16)
        }
    }

    // Peel: the peel spirals down, Miette twists.

    static func peel(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 204, 70)
        g.glow(oval(200, 92, 34, 34), [(0, 0xF7E3A1), (1, 0xD9B45E)], at: 0.38, 0.35, radius: 0.7)
        g.line(svg("M200 58c2-8 6-12 12-14"), 0x7A5A33, 3)
        g.line(svg("M168 90c10 10 54 10 64 0"), 0xB8443A, 7)
        let grow = key(t, 2, [(0, 0.2), (0.6, 1), (1, 1)])
        g.moved(Move(sy: grow, alpha: grow), around: CGPoint(x: 222, y: 96))
            .line(svg("M230 96c18 8-14 22 4 30s-14 22 2 30"), 0xB8443A, 7)
        m.dance(g, x: 8, y: 80, Move(turn: swing(t, 1, -14, 14)))
    }

    // Store: a container slides into the fridge under falling snow, Miette shivers.

    static func store(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 208, 74)
        let door = box(150, 26, 116, 152, 14)
        g.paint(door, down: [(0, 0xF6F4F1), (1, 0xDAD5CE)])
        g.line(door, 0xCFC8BF, 1)
        g.line(svg("M150 84h116"), 0xCFC8BF, 2, cap: .butt)
        g.paint(box(250, 44, 6, 26, 3), 0xB9AFA3)
        g.paint(box(250, 98, 6, 40, 3), 0xB9AFA3)
        let slide = Move(x: key(t, 2.4, [(0, -60), (0.3, 0), (1, 0)]),
                         alpha: key(t, 2.4, [(0, 0), (0.3, 1), (0.8, 1), (1, 0)]))
        let tub = g.moved(slide, around: .zero)
        let tubBody = box(170, 134, 56, 30, 7)
        tub.paint(tubBody, 0xDCEFF2)
        tub.line(tubBody, 0xA9CBD4, 1.5)
        tub.paint(box(166, 128, 64, 10, 5), 0x7FB3C2)
        for (k, x) in [CGFloat(172), 204, 236].enumerated() {
            let ahead = Double(k) * 0.7
            let fall = Move(y: key(t, 2.1, [(0, 0), (1, 70)], .linear, ahead: ahead),
                            turn: key(t, 2.1, [(0, 0), (1, 90)], .linear, ahead: ahead),
                            alpha: key(t, 2.1, [(0, 0), (0.2, 1), (1, 0)], .linear, ahead: ahead))
            g.moved(fall, around: CGPoint(x: x + 5, y: 35)).line(flake(x + 5, 35), 0x9CC6D4, 2)
        }
        m.dance(g, x: 8, y: 80, Move(x: swing(t, 0.08, -3, 3, .linear), turn: swing(t, 0.08, -3, 3, .linear)))
    }

    // Fold: the spatula sweeps through the bowl, Miette bows.

    static func fold(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 192, 96)
        bowl(g, cx: 192, y: 120, fill: 0xFBE3C4, top: 0xFFF4E2, band: 0xE9B07F)
        let sweep = key(t, 1.6, [(0, -30), (0.5, 10), (1, -30)])
        let turn = key(t, 1.6, [(0, -30), (0.5, 30), (1, -30)])
        let spatula = g.moved(Move(x: sweep, turn: turn), around: CGPoint(x: 218, y: 36))
        spatula.paint(box(214, 36, 8, 64, 4), 0xC98B52)
        spatula.paint(svg("M206 96h24l-4 26h-16z"), down: [(0, 0xE2E5E8), (1, 0xB9BEC5)])
        let bow = key(t, 1.6, [(0, 0), (0.5, 1), (1, 0)])
        m.dance(g, x: 0, y: 80, Move(y: 2 * bow, turn: 18 * bow))
    }

    // Spread: the knife slides, the butter grows, Miette skates.

    static func spread(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 200, 84)
        g.paint(svg("M140 150c-6-34 4-62 30-66 6-14 50-16 62 0 26 4 36 32 30 66z"), down: [(0, 0xE8B979), (1, 0xC98B45)])
        g.paint(svg("M150 146c-4-26 4-48 24-52 6-10 40-12 50 0 20 4 28 26 24 52z"), 0xF6DDB0)
        let reach = key(t, 1.6, [(0, 0.3), (0.5, 1), (1, 0.3)])
        g.moved(Move(sx: reach), around: CGPoint(x: 168, y: 117))
            .line(svg("M168 118c14-6 44-6 60 2"), 0xFFE9A3, 10)
        let knife = g.moved(Move(x: key(t, 1.6, [(0, -30), (0.5, 16), (1, -30)]),
                                 y: key(t, 1.6, [(0, 10), (0.5, 14), (1, 10)])), around: .zero)
        let blade = svg("M196 96h60v8h-60c-4 0-6-2-6-4s2-4 6-4z")
        knife.paint(blade, 0xD9DCE1)
        knife.line(blade, 0xAEB3BB, 1)
        knife.paint(box(254, 94, 34, 12, 6), 0x5A3B2C)
        let glide = key(t, 1.6, [(0, 0), (0.5, 14), (1, 0)])
        let lean = key(t, 1.6, [(0, -8), (0.5, 8), (1, -8)])
        m.dance(g, x: 2, y: 80, Move(x: glide, turn: lean))
    }

    // Drain: the colander drips, Miette ducks.

    static func drain(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 200, 84)
        g.paint(svg("M140 70h120c0 40-26 62-60 62s-60-22-60-62z"), across: [(0, 0xE9EDF0), (1, 0xB8C0C8)])
        for x in stride(from: CGFloat(160), through: 244, by: 14) {
            g.paint(oval(x, 88, 2.2, 2.2), 0x8D96A0)
            g.paint(oval(x, 104, 2.2, 2.2), 0x8D96A0)
        }
        g.paint(oval(200, 70, 62, 10), 0xC7CED5)
        g.paint(oval(200, 70, 56, 7), 0xF4D9A8)
        g.paint(box(126, 66, 20, 8, 4), 0x9AA4AE)
        g.paint(box(254, 66, 20, 8, 4), 0x9AA4AE)
        let drops: [(CGFloat, Double)] = [(178, 0), (196, 0.35), (214, 0.7), (230, 0.2)]
        for (x, ahead) in drops {
            g.moved(falling(t, 1, 34, ahead: ahead), around: .zero)
                .paint(Outline.drop.offsetBy(dx: x, dy: 136), 0x8FC3D6)
        }
        let duck = key(t, 1, [(0, 0), (0.6, 0), (0.75, 1), (1, 0)])
        m.dance(g, x: 4, y: 80, Move(sx: 1 + 0.08 * duck, sy: 1 - 0.12 * duck))
    }

    // Mash: the masher pounds, Miette stomps.

    static func mash(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 192, 96)
        bowl(g, cx: 192, y: 122, fill: 0xF2D08A, top: 0xFBE6B4, band: 0xE0B455)
        let press = g.moved(Move(y: key(t, 0.8, [(0, -18), (0.5, 6), (1, -18)])), around: .zero)
        press.paint(box(190, 24, 10, 62, 5), 0xC98B52)
        press.paint(box(170, 84, 50, 8, 4), down: [(0, 0xE2E5E8), (1, 0xAEB3BB)])
        press.line(svg("M174 92v14M184 92v14M195 92v14M206 92v14M216 92v14"), 0xAEB3BB, 3, cap: .butt)
        let stomp = key(t, 0.8, [(0, 0), (0.5, 1), (1, 0)])
        m.dance(g, x: 0, y: 80, Move(y: -10 + 10 * stomp, sx: 0.95 + 0.17 * stomp, sy: 1.05 - 0.19 * stomp))
    }

    // Roll: a ball of dough rolls on the board, Miette rolls too.

    static func roll(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 210, 100)
        g.paint(box(112, 140, 196, 30, 11), down: [(0, 0xC38A52), (1, 0xA8723F)])
        g.paint(box(112, 134, 196, 28, 11), down: [(0, 0xEBC596), (1, 0xD7A56E)])
        let dough: Stops = [(0, 0xFFF4E0), (1, 0xE2BE88)]
        for x in [CGFloat(248), 282] {
            g.glow(oval(x, 134, 15, 9), dough, at: 0.38, 0.35, radius: 0.7)
            g.paint(oval(x - 4, 131, 5, 2.4), 0xFFFFFF, 0.6)
        }
        let travel = key(t, 2, [(0, -30), (0.5, 40), (1, -30)])
        let turn = key(t, 2, [(0, -200), (0.5, 200), (1, -200)])
        let ball = g.moved(Move(x: travel, turn: turn), around: CGPoint(x: 186, y: 118))
        ball.glow(oval(186, 118, 17, 17), dough, at: 0.38, 0.35, radius: 0.7)
        ball.line(svg("M178 110c5-4 12-4 16 1"), 0xFFFFFF, 3, 0.7)
        let glide = key(t, 2, [(0, 0), (0.5, 26), (1, 0)])
        let spin = key(t, 2, [(0, 0), (0.5, 360), (1, 0)])
        m.dance(g, x: 4, y: 86, pivot: Dancer.belly, Move(x: glide, turn: spin))
    }

    // Check: the magnifier sweeps over the pot, Miette leans in.

    static func check(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 196, 90)
        flames(g, t, cx: 196, y: 168, spread: 13)
        burner(g, cx: 196, y: 168, width: 124)
        pot(g, cx: 196, y: 104, deep: 50)
        let sweepX = key(t, 2.2, [(0, -30), (0.5, 24), (1, -30)])
        let sweepY = key(t, 2.2, [(0, 6), (0.5, -4), (1, 6)])
        let lens = g.moved(Move(x: 206 + sweepX, y: 84 + sweepY), around: .zero)
        let glass = oval(0, 0, 22, 22)
        lens.paint(glass, 0xDCEEF5, 0.55)
        lens.line(glass, 0x7A4E33, 6)
        lens.line(svg("M15 15l22 22"), 0x7A4E33, 8)
        lens.line(svg("M-10-8Q-7.3-14.9 0-16"), 0xFFFFFF, 3, cap: .butt)
        let reach = key(t, 2.2, [(0, 0), (0.5, 6), (1, 0)])
        let lean = key(t, 2.2, [(0, -6), (0.5, 14), (1, -6)])
        m.dance(g, x: 4, y: 80, Move(x: reach, turn: lean))
    }

    // Grate: the cheese runs down the grater, shreds fall, Miette shimmies.

    static func grate(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 210, 80)
        g.paint(oval(210, 172, 44, 8), 0xF7D46B, 0.6)
        let grater = svg("M180 40h44l14 120h-72z")
        g.paint(grater, across: [(0, 0xF1F3F5), (1, 0xB7BDC4)])
        g.line(grater, 0xA9B0B8, 1)
        g.line(box(190, 26, 24, 16, 8), 0xA9B0B8, 5)
        var slots = Path()
        for y in stride(from: CGFloat(56), to: 150, by: 12) {
            for k in 0..<4 {
                let x = 186 + (y - 50) * 0.12 + CGFloat(k) * 12
                slots.move(to: CGPoint(x: x, y: y))
                slots.addLine(to: CGPoint(x: x + 6, y: y))
            }
        }
        g.line(slots, 0x8D96A0, 2)
        let rub = g.moved(Move(x: -26, y: swing(t, 0.5, -8, 52)), around: .zero)
        let cheese = svg("M236 70l30-8 8 26-30 8z")
        rub.paint(cheese, 0xF7D46B)
        rub.line(cheese, 0xE2B33F, 1)
        let shreds: [(CGFloat, Double)] = [(196, 0), (208, 0.3), (220, 0.6), (202, 0.9)]
        for (x, ahead) in shreds {
            g.moved(falling(t, 0.9, 34, ahead: ahead), around: .zero)
                .line(svg("M0 0l3 8").offsetBy(dx: x, dy: 150), 0xF2C94C, 3)
        }
        m.dance(g, x: 6, y: 80, Move(x: swing(t, 0.25, -4, 4), turn: swing(t, 0.25, -5, 5)))
    }

    // Cover: the lid lifts and Miette pops out of the pot.

    static func cover(_ g: GraphicsContext, _ t: Double, _ m: Dancer) {
        ground(g, 196, 90)
        /* Clipped above the pot's floor, so nothing of her shows under it. */
        var inside = g
        inside.clip(to: Path(CGRect(x: 0, y: 0, width: 320, height: 150)))
        let pop = key(t, 2.4, [(0, 56), (0.22, 56), (0.4, 0), (0.7, 0), (0.88, 56), (1, 56)])
        m.dance(inside, x: 160, y: 46, size: 72, Move(y: pop))
        pot(g, cx: 196, y: 100, deep: 56, water: false)
        let lift = key(t, 2.4, [(0, 0), (0.2, 0), (0.4, -30), (0.7, -30), (0.9, 0), (1, 0)])
        let tilt = key(t, 2.4, [(0, 0), (0.2, 0), (0.4, -14), (0.7, -14), (0.9, 0), (1, 0)])
        let lid = g.moved(Move(y: lift, turn: tilt), around: CGPoint(x: 158.8, y: 105))
        lid.paint(oval(196, 94, 62, 11), 0xC2492D)
        lid.paint(oval(196, 91, 56, 8), 0xD9573A)
        lid.paint(box(184, 76, 24, 10, 5), 0x8E2E1B)
    }
}
