import SwiftUI

// Simple animated stick-figure demos. Coordinates live in a 100 × 100 box,
// the floor is at y = 92, figures face right (side view).

private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

struct Pose {
    var head, sh, el, ha, hip, kn, ft, el2, ha2, kn2, ft2: CGPoint

    init(head: CGPoint, sh: CGPoint, el: CGPoint, ha: CGPoint, hip: CGPoint, kn: CGPoint, ft: CGPoint,
         el2: CGPoint? = nil, ha2: CGPoint? = nil, kn2: CGPoint? = nil, ft2: CGPoint? = nil) {
        self.head = head; self.sh = sh; self.el = el; self.ha = ha
        self.hip = hip; self.kn = kn; self.ft = ft
        self.el2 = el2 ?? el; self.ha2 = ha2 ?? ha
        self.kn2 = kn2 ?? kn; self.ft2 = ft2 ?? ft
    }

    func with(_ change: (inout Pose) -> Void) -> Pose {
        var c = self
        change(&c)
        return c
    }

    func lerp(to o: Pose, _ t: CGFloat) -> Pose {
        func m(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
        var r = self
        r.head = m(head, o.head); r.sh = m(sh, o.sh); r.el = m(el, o.el); r.ha = m(ha, o.ha)
        r.hip = m(hip, o.hip); r.kn = m(kn, o.kn); r.ft = m(ft, o.ft)
        r.el2 = m(el2, o.el2); r.ha2 = m(ha2, o.ha2); r.kn2 = m(kn2, o.kn2); r.ft2 = m(ft2, o.ft2)
        return r
    }
}

enum Prop {
    case dumbbell
    case bench(CGRect)
    case box(CGRect)
    case cable(CGPoint)
    case slope(CGPoint, CGPoint)
    case wall(CGFloat)
}

struct Figure {
    let a: Pose
    let b: Pose
    var props: [Prop] = []
    var ground = true
    var period: Double = 2.8

    var hasDumbbell: Bool {
        props.contains { if case .dumbbell = $0 { return true } else { return false } }
    }
}

enum Figures {
    static func figure(for exerciseID: String) -> Figure? {
        let key: String
        switch exerciseID {
        case "cardio5": key = "walk"
        case "warmA": key = "squat"
        case "warmB": key = "bridge"
        case "incline25", "incline30", "incline20": key = "incline"
        case "circuit": key = "stepup"
        case "stretchA", "stretchB", "stretchF", "stretch10", "stretch15": key = "quad"
        default: key = exerciseID
        }
        return all[key]
    }

    private static let stand = Pose(head: p(50, 17), sh: p(50, 27), el: p(50, 40), ha: p(50, 52),
                                    hip: p(50, 53), kn: p(50, 72), ft: p(50, 91))

    static let all: [String: Figure] = {
        var f: [String: Figure] = [:]

        // Goblet squat: dumbbell at chest, sit down between the heels.
        let gobletTop = stand.with { $0.el = p(55, 38); $0.ha = p(55, 30); $0.kn = p(51, 72) }
        let gobletLow = Pose(head: p(54, 38), sh: p(50, 46), el: p(57, 55), ha: p(58, 47),
                             hip: p(38, 68), kn: p(57, 70), ft: p(50, 91))
        f["goblet"] = Figure(a: gobletTop, b: gobletLow, props: [.dumbbell])

        // Bodyweight squat warm-up: arms reach forward at the bottom.
        f["squat"] = Figure(a: stand, b: gobletLow.with { $0.el = p(62, 48); $0.ha = p(74, 48) })

        // Dumbbell bench press, lying on a bench.
        let benchTop = Pose(head: p(20, 55), sh: p(29, 58), el: p(29, 45), ha: p(29, 33),
                            hip: p(56, 58), kn: p(70, 62), ft: p(74, 91))
        f["bench"] = Figure(a: benchTop, b: benchTop.with { $0.el = p(21, 62); $0.ha = p(30, 50) },
                            props: [.bench(CGRect(x: 18, y: 62, width: 50, height: 5)), .dumbbell])

        // Reverse lunge: step back, back knee toward the floor.
        let lungeLow = Pose(head: p(47, 33), sh: p(47, 43), el: p(47, 55), ha: p(47, 66),
                            hip: p(47, 67), kn: p(63, 70), ft: p(63, 91), kn2: p(40, 88), ft2: p(26, 90))
        f["lunge"] = Figure(a: stand, b: lungeLow, props: [.dumbbell])

        // Seated shoulder press.
        let pressLow = Pose(head: p(48, 28), sh: p(48, 37), el: p(55, 44), ha: p(55, 33),
                            hip: p(47, 63), kn: p(64, 63), ft: p(64, 91))
        f["press"] = Figure(a: pressLow, b: pressLow.with { $0.el = p(51, 24); $0.ha = p(52, 11) },
                            props: [.bench(CGRect(x: 36, y: 64, width: 22, height: 5)), .dumbbell])

        // Forearm plank: hold a straight line.
        let plank = Pose(head: p(20, 70), sh: p(28, 75), el: p(28, 90), ha: p(40, 90),
                         hip: p(56, 78), kn: p(72, 84), ft: p(86, 90))
        f["plank"] = Figure(a: plank, b: plank.with { $0.hip = p(56, 76.5) }, period: 4)

        // Romanian deadlift: hips back, flat back, dumbbells slide down the legs.
        let rdlLow = Pose(head: p(71, 37), sh: p(63, 42), el: p(63, 55), ha: p(63, 67),
                          hip: p(42, 52), kn: p(46, 71), ft: p(48, 91))
        f["rdl"] = Figure(a: stand.with { $0.el = p(51, 41); $0.ha = p(51, 54) }, b: rdlLow, props: [.dumbbell])

        // Hip thrust: upper back on the bench, drive hips up.
        let thrustLow = Pose(head: p(20, 52), sh: p(29, 60), el: p(36, 72), ha: p(43, 78),
                             hip: p(44, 80), kn: p(62, 68), ft: p(66, 91))
        let thrustTop = thrustLow.with { $0.el = p(38, 62); $0.ha = p(46, 62); $0.hip = p(47, 62); $0.kn = p(65, 63) }
        f["hip"] = Figure(a: thrustLow, b: thrustTop,
                          props: [.bench(CGRect(x: 4, y: 60, width: 26, height: 6)), .dumbbell])

        // Glute bridge warm-up on the floor.
        let bridgeLow = Pose(head: p(18, 85), sh: p(27, 87), el: p(36, 90), ha: p(46, 90),
                             hip: p(48, 88), kn: p(62, 72), ft: p(68, 91))
        f["bridge"] = Figure(a: bridgeLow, b: bridgeLow.with { $0.hip = p(48, 74); $0.kn = p(63, 70) })

        // Lat pulldown: pull the bar to the upper chest.
        let pulldownTop = Pose(head: p(46, 30), sh: p(46, 39), el: p(49, 26), ha: p(51, 13),
                               hip: p(44, 64), kn: p(62, 64), ft: p(62, 91))
        f["pulldown"] = Figure(a: pulldownTop, b: pulldownTop.with { $0.el = p(42, 50); $0.ha = p(52, 38) },
                               props: [.cable(p(52, 2)), .bench(CGRect(x: 32, y: 65, width: 22, height: 5))])

        // Cable row: elbows back, squeeze the shoulder blades.
        let rowStart = Pose(head: p(45, 19), sh: p(44, 28), el: p(56, 36), ha: p(68, 40),
                            hip: p(40, 53), kn: p(45, 72), ft: p(41, 91))
        f["row"] = Figure(a: rowStart, b: rowStart.with { $0.el = p(33, 40); $0.ha = p(45, 40) },
                          props: [.cable(p(94, 70))])

        // Face pull: rope to the forehead, elbows high.
        let faceStart = Pose(head: p(43, 18), sh: p(42, 27), el: p(54, 24), ha: p(66, 21),
                             hip: p(42, 53), kn: p(42, 72), ft: p(42, 91))
        f["face"] = Figure(a: faceStart, b: faceStart.with { $0.el = p(33, 22); $0.ha = p(43, 13) },
                           props: [.cable(p(94, 20))])

        // Dead bug: low back stays down, opposite arm and leg reach out.
        let bugStart = Pose(head: p(18, 85), sh: p(27, 87), el: p(27, 75), ha: p(27, 63),
                            hip: p(52, 87), kn: p(52, 71), ft: p(66, 71))
        f["bug"] = Figure(a: bugStart,
                          b: bugStart.with { $0.el2 = p(15, 86); $0.ha2 = p(4, 85); $0.kn2 = p(68, 85); $0.ft2 = p(86, 87) })

        // Walking: one stride, legs and arms swap.
        func stride(floorFront: CGFloat, floorBack: CGFloat) -> (Pose, Pose) {
            let a = Pose(head: p(53, 15), sh: p(52, 25), el: p(56, 37), ha: p(60, 47),
                         hip: p(50, 50), kn: p(57, 67), ft: p(60, floorFront),
                         el2: p(46, 37), ha2: p(42, 46), kn2: p(46, 69), ft2: p(40, floorBack))
            let b = a.with {
                $0.el = p(46, 37); $0.ha = p(42, 46); $0.kn = p(46, 69); $0.ft = p(40, floorBack)
                $0.el2 = p(56, 37); $0.ha2 = p(60, 47); $0.kn2 = p(57, 67); $0.ft2 = p(60, floorFront)
            }
            return (a, b)
        }
        let flat = stride(floorFront: 91, floorBack: 91)
        f["walk"] = Figure(a: flat.0, b: flat.1, period: 1.4)
        let hill = stride(floorFront: 86, floorBack: 89)
        f["incline"] = Figure(a: hill.0, b: hill.1, props: [.slope(p(4, 95), p(96, 82))], ground: false, period: 1.6)

        // Step-up onto the bench: push through the top foot, no jumping.
        let stepLow = Pose(head: p(48, 20), sh: p(47, 29), el: p(47, 41), ha: p(48, 53),
                           hip: p(46, 54), kn: p(60, 62), ft: p(64, 78), kn2: p(46, 73), ft2: p(45, 91))
        let stepTop = Pose(head: p(62, 8), sh: p(62, 17), el: p(62, 29), ha: p(62, 41),
                           hip: p(62, 42), kn: p(63, 60), ft: p(64, 78), kn2: p(62, 60), ft2: p(66, 78))
        f["stepup"] = Figure(a: stepLow, b: stepTop, props: [.box(CGRect(x: 56, y: 78, width: 32, height: 14))])

        // Side plank on the forearm, top arm up.
        let side = Pose(head: p(14, 60), sh: p(22, 64), el: p(22, 90), ha: p(32, 90),
                        hip: p(52, 76), kn: p(70, 83), ft: p(86, 90), el2: p(24, 52), ha2: p(26, 40))
        f["side"] = Figure(a: side, b: side.with { $0.hip = p(52, 73.5) }, period: 4)

        // Standing quad stretch: pull the heel toward the glute.
        let quad = stand.with {
            $0.el = p(60, 34); $0.ha = p(70, 32)
            $0.el2 = p(45, 42); $0.ha2 = p(41, 56); $0.kn2 = p(49, 72); $0.ft2 = p(41, 57)
        }
        f["quad"] = Figure(a: quad, b: quad.with { $0.ft2 = p(40, 55); $0.ha2 = p(40, 54) }, period: 4)

        // Easy climbing: alternate reaching up the wall.
        let climbA = Pose(head: p(64, 22), sh: p(62, 31), el: p(66, 20), ha: p(70, 10),
                          hip: p(62, 56), kn: p(68, 66), ft: p(70, 80),
                          el2: p(66, 40), ha2: p(70, 46), kn2: p(64, 76), ft2: p(70, 90))
        let climbB = Pose(head: p(64, 19), sh: p(62, 28), el: p(66, 40), ha: p(70, 46),
                          hip: p(62, 53), kn: p(64, 76), ft: p(70, 90),
                          el2: p(66, 20), ha2: p(70, 10), kn2: p(68, 66), ft2: p(70, 80))
        f["climb"] = Figure(a: climbA, b: climbB, props: [.wall(73)], period: 3.2)

        return f
    }()
}

struct FigureView: View {
    let figure: Figure
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { ctx in
            let s = ctx.date.timeIntervalSinceReferenceDate
            let t: CGFloat = reduceMotion ? 1 : CGFloat((1 - cos(2 * Double.pi * s / figure.period)) / 2)
            Canvas { c, size in
                FigureView.draw(&c, size: size, pose: figure.a.lerp(to: figure.b, t), figure: figure)
            }
        }
        .accessibilityHidden(true)
    }

    static func draw(_ c: inout GraphicsContext, size: CGSize, pose q: Pose, figure f: Figure) {
        let k = min(size.width, size.height) / 100
        let ox = (size.width - 100 * k) / 2
        let oy = (size.height - 100 * k) / 2
        func P(_ pt: CGPoint) -> CGPoint { CGPoint(x: ox + pt.x * k, y: oy + pt.y * k) }
        func R(_ r: CGRect) -> CGRect { CGRect(x: ox + r.minX * k, y: oy + r.minY * k, width: r.width * k, height: r.height * k) }
        func line(_ pts: [CGPoint]) -> Path {
            var path = Path()
            path.addLines(pts.map(P))
            return path
        }
        func dot(_ c0: CGPoint, _ r: CGFloat) -> Path {
            Path(ellipseIn: R(CGRect(x: c0.x - r, y: c0.y - r, width: r * 2, height: r * 2)))
        }

        let ink = GraphicsContext.Shading.color(.primary)
        let soft = GraphicsContext.Shading.color(.secondary)
        let faint = GraphicsContext.Shading.color(Color(.systemGray3))
        let accent = GraphicsContext.Shading.color(.coral)
        let limb = StrokeStyle(lineWidth: 3.6 * k, lineCap: .round, lineJoin: .round)
        let thin = StrokeStyle(lineWidth: 1.6 * k, lineCap: .round)

        if f.ground { c.stroke(line([p(4, 92), p(96, 92)]), with: faint, style: thin) }

        for prop in f.props {
            switch prop {
            case .bench(let r):
                c.fill(Path(roundedRect: R(r), cornerRadius: 1.5 * k), with: faint)
                c.stroke(line([p(r.minX + 4, r.maxY), p(r.minX + 4, 92)]), with: faint, style: thin)
                c.stroke(line([p(r.maxX - 4, r.maxY), p(r.maxX - 4, 92)]), with: faint, style: thin)
            case .box(let r):
                c.fill(Path(roundedRect: R(r), cornerRadius: 1.5 * k), with: faint)
            case .slope(let a, let b):
                c.stroke(line([a, b]), with: faint, style: StrokeStyle(lineWidth: 3 * k, lineCap: .round))
            case .wall(let x):
                c.stroke(line([p(x, 0), p(x, 92)]), with: faint, style: StrokeStyle(lineWidth: 3 * k))
                for y in Swift.stride(from: CGFloat(12), through: 84, by: 18) {
                    c.fill(dot(p(x - 1.5, y), 1.8), with: accent)
                }
            case .cable(let a):
                c.stroke(line([a, q.ha]), with: soft, style: StrokeStyle(lineWidth: 1.2 * k, dash: [2 * k, 2 * k]))
                c.fill(dot(a, 2), with: soft)
            case .dumbbell:
                break
            }
        }

        // far-side limbs first, lighter
        c.stroke(line([q.sh, q.el2, q.ha2]), with: soft, style: limb)
        c.stroke(line([q.hip, q.kn2, q.ft2]), with: soft, style: limb)
        // body and near-side limbs
        c.stroke(line([q.head, q.sh, q.hip]), with: ink, style: limb)
        c.stroke(line([q.hip, q.kn, q.ft]), with: ink, style: limb)
        c.stroke(line([q.sh, q.el, q.ha]), with: ink, style: limb)
        c.fill(dot(q.head, 5), with: ink)

        if f.hasDumbbell {
            for h in [q.ha, q.ha2] {
                c.fill(Path(roundedRect: R(CGRect(x: h.x - 5, y: h.y - 2.2, width: 10, height: 4.4)), cornerRadius: 1.2 * k),
                       with: accent)
            }
        }
    }
}
