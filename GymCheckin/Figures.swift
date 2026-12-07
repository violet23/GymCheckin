import SwiftUI

// Simple animated stick-figure demos. Coordinates live in a 100 × 100 box,
// the floor is at y = 92, figures face right (side view). Each figure is two
// poses; the view eases back and forth between them.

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
    case dumbbell        // in both hands
    case dumbbellNear    // in the near hand only
    case bench(CGRect)
    case box(CGRect)
    case cable(CGPoint)
    case slope(CGPoint, CGPoint)
    case wall(CGFloat)       // climbing wall with holds
    case plainWall(CGFloat)
}

struct Figure {
    let a: Pose
    let b: Pose
    var props: [Prop] = []
    var ground = true
    var period: Double = 2.8
}

enum Figures {
    /// Every move shown for an exercise, with a short label when there is more than one.
    static func figures(for exerciseID: String) -> [(label: String, figure: Figure, how: String)] {
        (groups[exerciseID] ?? []).compactMap { item in
            all[item.1].map { (label: item.0, figure: $0, how: howTo[item.1] ?? "") }
        }
    }

    /// One-line how-to for each small move shown in a group (warm-ups, circuits, stretches).
    static let howTo: [String: String] = [
        "squat": "双脚与肩同宽，屁股往后坐，蹲到大腿接近水平",
        "bridge": "仰躺屈膝，脚踩地，臀部发力把髋顶起，停 1 秒",
        "armCircles": "双臂伸直，从体侧往前上方画大圈",
        "catCow": "四点跪姿，吸气塌腰抬头，呼气拱背低头",
        "airRow": "站直，双手往前伸再往后拉，肩胛骨夹紧",
        "stepup": "一只脚踩上凳子，用这条腿发力站上去，慢慢下来",
        "inclinePush": "双手撑凳边，身体一条线，胸口贴近凳子再推起",
        "woodchop": "双手握绳从高处斜着拉到另一侧低处，转身带动",
        "carry": "单手提哑铃走，身体保持正直不歪",
        "quad": "单脚站，同侧手把脚跟拉向臀部，膝盖朝下",
        "glute": "仰躺，一只脚踝搭在另一条腿膝盖上，抱腿拉近",
        "chest": "小臂竖着贴墙或门框，手肘和肩同高，身体往前迈一小步",
        "hamstring": "坐地伸直双腿，背挺直往前俯身够脚尖",
        "lat": "双手扶凳子，往后坐，胸口往下压，感到腋下拉开",
        "forearm": "手臂前伸，另一只手把手指往回扳，掌心朝外再朝里各一次",
        "calf": "双手扶墙，后腿伸直脚跟踩实，身体往前靠",
        "child": "跪坐在脚跟上，身体往前趴，手臂往前伸",
    ]

    /// Figures for any exercise, including ones the coach swapped in: known ids first, then the English name.
    static func figures(for e: Exercise) -> [(label: String, figure: Figure, how: String)] {
        let known = figures(for: e.id)
        if !known.isEmpty { return known }
        // a library move added by hand keeps its original id after "|"
        if let base = e.id.split(separator: "|").last.map(String.init), base != e.id {
            let fromBase = figures(for: base)
            if !fromBase.isEmpty { return fromBase }
        }
        let name = e.en.lowercased()
        for (word, key) in keywords where name.contains(word) {
            if let fig = all[key] { return [(label: "", figure: fig, how: "")] }
        }
        return []
    }

    /// English-name keywords → figure, most specific first.
    private static let keywords: [(String, String)] = [
        ("floor press", "floorPress"), ("standing", "standingPress"), ("overhead press", "standingPress"),
        ("shoulder press", "press"), ("bench press", "bench"), ("chest press", "bench"),
        ("push-up", "inclinePush"), ("push up", "inclinePush"), ("pushup", "inclinePush"),
        ("goblet", "goblet"), ("split squat", "lunge"), ("lunge", "lunge"), ("squat", "squat"),
        ("romanian", "rdl"), ("deadlift", "rdl"), ("rdl", "rdl"), ("hip thrust", "hip"), ("bridge", "bridge"),
        ("pulldown", "pulldown"), ("pull-down", "pulldown"), ("face pull", "face"), ("row", "row"),
        ("dead bug", "bug"), ("side plank", "side"), ("plank", "plank"), ("step-up", "stepup"), ("step up", "stepup"),
        ("carry", "carry"), ("woodchop", "woodchop"), ("chop", "woodchop"), ("incline walk", "incline"),
        ("walk", "walk"), ("stretch", "quad")
    ]

    static let groups: [String: [(String, String)]] = [
        "cardio5": [("", "walk")],
        "warmA": [("深蹲", "squat"), ("臀桥", "bridge"), ("手臂绕环", "armCircles")],
        "warmB": [("臀桥", "bridge"), ("猫牛式", "catCow"), ("空手划船", "airRow")],
        "goblet": [("", "goblet")],
        "bench": [("", "bench")],
        "lunge": [("", "lunge")],
        "press": [("", "press")],
        "plank": [("", "plank")],
        "rdl": [("", "rdl")],
        "hip": [("", "hip")],
        "pulldown": [("", "pulldown")],
        "row": [("", "row")],
        "face": [("", "face")],
        "bug": [("", "bug")],
        "side": [("", "side")],
        "climb": [("", "climb")],
        "incline25": [("", "incline")],
        "incline30": [("", "incline")],
        "incline20": [("", "incline")],
        "circuit": [("① 登凳\n每腿 10 下", "stepup"), ("② 斜板俯卧撑\n10 下", "inclinePush"), ("③ 绳索伐木\n每侧 10 下", "woodchop"), ("④ 提箱走\n每手 30 秒", "carry")],
        "stretchA": [("大腿前侧", "quad"), ("臀部", "glute"), ("胸", "chest")],
        "stretchB": [("腘绳肌", "hamstring"), ("背阔肌", "lat"), ("小臂", "forearm")],
        "stretchF": [("小腿", "calf"), ("大腿前侧", "quad"), ("大腿后侧", "hamstring"), ("臀部", "glute"), ("胸", "chest"), ("背", "child")],
        "stretch10": [("小腿", "calf"), ("大腿前侧", "quad"), ("大腿后侧", "hamstring"), ("臀部", "glute"), ("胸", "chest"), ("背", "child")],
        "stretch15": [("小臂", "forearm"), ("背阔肌", "lat"), ("胸", "chest"), ("大腿前侧", "quad")]
    ]

    // Generated from the pose table; edit the numbers to tweak a move.
    static let all: [String: Figure] = {
        var f: [String: Figure] = [:]
        f["goblet"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(55, 38), ha: p(55, 30), hip: p(50, 53), kn: p(51, 72), ft: p(50, 91)),
                          b: Pose(head: p(54, 38), sh: p(50, 46), el: p(57, 55), ha: p(58, 47), hip: p(38, 68), kn: p(57, 70), ft: p(50, 91)),
                          props: [.dumbbell], ground: true, period: 2.8)
        f["squat"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(50, 40), ha: p(50, 52), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91)),
                          b: Pose(head: p(54, 38), sh: p(50, 46), el: p(62, 48), ha: p(74, 48), hip: p(38, 68), kn: p(57, 70), ft: p(50, 91)),
                          props: [], ground: true, period: 2.8)
        f["bench"] = Figure(a: Pose(head: p(20, 55), sh: p(29, 58), el: p(29, 45), ha: p(29, 33), hip: p(56, 58), kn: p(70, 62), ft: p(74, 91)),
                          b: Pose(head: p(20, 55), sh: p(29, 58), el: p(21, 62), ha: p(30, 50), hip: p(56, 58), kn: p(70, 62), ft: p(74, 91)),
                          props: [.bench(CGRect(x: 18, y: 62, width: 50, height: 5)), .dumbbell], ground: true, period: 2.8)
        f["lunge"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(50, 40), ha: p(50, 52), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91)),
                          b: Pose(head: p(47, 33), sh: p(47, 43), el: p(47, 55), ha: p(47, 66), hip: p(47, 67), kn: p(63, 70), ft: p(63, 91), kn2: p(40, 88), ft2: p(26, 90)),
                          props: [.dumbbell], ground: true, period: 2.8)
        f["press"] = Figure(a: Pose(head: p(48, 28), sh: p(48, 37), el: p(55, 44), ha: p(55, 33), hip: p(47, 63), kn: p(64, 63), ft: p(64, 91)),
                          b: Pose(head: p(48, 28), sh: p(48, 37), el: p(51, 24), ha: p(52, 11), hip: p(47, 63), kn: p(64, 63), ft: p(64, 91)),
                          props: [.bench(CGRect(x: 36, y: 64, width: 22, height: 5)), .dumbbell], ground: true, period: 2.8)
        f["plank"] = Figure(a: Pose(head: p(20, 70), sh: p(28, 75), el: p(28, 90), ha: p(40, 90), hip: p(56, 78), kn: p(72, 84), ft: p(86, 90)),
                          b: Pose(head: p(20, 70), sh: p(28, 75), el: p(28, 90), ha: p(40, 90), hip: p(56, 76.5), kn: p(72, 84), ft: p(86, 90)),
                          props: [], ground: true, period: 4)
        f["rdl"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(51, 41), ha: p(51, 54), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91)),
                          b: Pose(head: p(73, 55), sh: p(65, 56), el: p(65, 68), ha: p(65, 79), hip: p(42, 50), kn: p(46, 70), ft: p(48, 91)),
                          props: [.dumbbell], ground: true, period: 2.8)
        f["hip"] = Figure(a: Pose(head: p(20, 52), sh: p(29, 60), el: p(36, 72), ha: p(43, 78), hip: p(44, 80), kn: p(62, 68), ft: p(66, 91)),
                          b: Pose(head: p(20, 52), sh: p(29, 60), el: p(38, 62), ha: p(46, 62), hip: p(47, 62), kn: p(65, 63), ft: p(66, 91)),
                          props: [.bench(CGRect(x: 4, y: 60, width: 26, height: 6)), .dumbbell], ground: true, period: 2.8)
        f["bridge"] = Figure(a: Pose(head: p(18, 85), sh: p(27, 87), el: p(36, 90), ha: p(46, 90), hip: p(48, 88), kn: p(62, 72), ft: p(68, 91)),
                          b: Pose(head: p(18, 85), sh: p(27, 87), el: p(36, 90), ha: p(46, 90), hip: p(48, 74), kn: p(63, 70), ft: p(68, 91)),
                          props: [], ground: true, period: 2.8)
        f["pulldown"] = Figure(a: Pose(head: p(46, 30), sh: p(46, 39), el: p(49, 26), ha: p(51, 13), hip: p(44, 64), kn: p(62, 64), ft: p(62, 91)),
                          b: Pose(head: p(46, 30), sh: p(46, 39), el: p(42, 50), ha: p(52, 38), hip: p(44, 64), kn: p(62, 64), ft: p(62, 91)),
                          props: [.cable(p(52, 2)), .bench(CGRect(x: 32, y: 65, width: 22, height: 5))], ground: true, period: 2.8)
        f["row"] = Figure(a: Pose(head: p(45, 19), sh: p(44, 28), el: p(56, 36), ha: p(68, 40), hip: p(40, 53), kn: p(45, 72), ft: p(41, 91)),
                          b: Pose(head: p(45, 19), sh: p(44, 28), el: p(33, 40), ha: p(45, 40), hip: p(40, 53), kn: p(45, 72), ft: p(41, 91)),
                          props: [.cable(p(94, 70))], ground: true, period: 2.8)
        f["airRow"] = Figure(a: Pose(head: p(45, 19), sh: p(44, 28), el: p(56, 36), ha: p(68, 40), hip: p(40, 53), kn: p(45, 72), ft: p(41, 91)),
                          b: Pose(head: p(45, 19), sh: p(44, 28), el: p(33, 40), ha: p(45, 40), hip: p(40, 53), kn: p(45, 72), ft: p(41, 91)),
                          props: [], ground: true, period: 2.8)
        f["face"] = Figure(a: Pose(head: p(43, 18), sh: p(42, 27), el: p(54, 24), ha: p(66, 21), hip: p(42, 53), kn: p(42, 72), ft: p(42, 91)),
                          b: Pose(head: p(43, 18), sh: p(42, 27), el: p(33, 22), ha: p(43, 13), hip: p(42, 53), kn: p(42, 72), ft: p(42, 91)),
                          props: [.cable(p(94, 20))], ground: true, period: 2.8)
        f["bug"] = Figure(a: Pose(head: p(18, 85), sh: p(27, 87), el: p(27, 75), ha: p(27, 63), hip: p(52, 87), kn: p(52, 71), ft: p(66, 71)),
                          b: Pose(head: p(18, 85), sh: p(27, 87), el: p(27, 75), ha: p(27, 63), hip: p(52, 87), kn: p(52, 71), ft: p(66, 71), el2: p(15, 86), ha2: p(4, 85), kn2: p(68, 85), ft2: p(86, 87)),
                          props: [], ground: true, period: 2.8)
        f["walk"] = Figure(a: Pose(head: p(53, 15), sh: p(52, 25), el: p(56, 37), ha: p(60, 47), hip: p(50, 50), kn: p(57, 67), ft: p(60, 91), el2: p(46, 37), ha2: p(42, 46), kn2: p(46, 69), ft2: p(40, 91)),
                          b: Pose(head: p(53, 15), sh: p(52, 25), el: p(46, 37), ha: p(42, 46), hip: p(50, 50), kn: p(46, 69), ft: p(40, 91), el2: p(56, 37), ha2: p(60, 47), kn2: p(57, 67), ft2: p(60, 91)),
                          props: [], ground: true, period: 1.4)
        f["incline"] = Figure(a: Pose(head: p(53, 15), sh: p(52, 25), el: p(56, 37), ha: p(60, 47), hip: p(50, 50), kn: p(57, 67), ft: p(60, 86), el2: p(46, 37), ha2: p(42, 46), kn2: p(46, 69), ft2: p(40, 89)),
                          b: Pose(head: p(53, 15), sh: p(52, 25), el: p(46, 37), ha: p(42, 46), hip: p(50, 50), kn: p(46, 69), ft: p(40, 89), el2: p(56, 37), ha2: p(60, 47), kn2: p(57, 67), ft2: p(60, 86)),
                          props: [.slope(p(4, 95), p(96, 82))], ground: false, period: 1.6)
        f["carry"] = Figure(a: Pose(head: p(53, 15), sh: p(52, 25), el: p(51, 39), ha: p(51, 52), hip: p(50, 50), kn: p(57, 67), ft: p(60, 91), el2: p(46, 37), ha2: p(42, 46), kn2: p(46, 69), ft2: p(40, 91)),
                          b: Pose(head: p(53, 15), sh: p(52, 25), el: p(51, 39), ha: p(51, 52), hip: p(50, 50), kn: p(46, 69), ft: p(40, 91), el2: p(56, 37), ha2: p(60, 47), kn2: p(57, 67), ft2: p(60, 91)),
                          props: [.dumbbellNear], ground: true, period: 1.6)
        f["stepup"] = Figure(a: Pose(head: p(48, 20), sh: p(47, 29), el: p(47, 41), ha: p(48, 53), hip: p(46, 54), kn: p(60, 62), ft: p(64, 78), kn2: p(46, 73), ft2: p(45, 91)),
                          b: Pose(head: p(62, 8), sh: p(62, 17), el: p(62, 29), ha: p(62, 41), hip: p(62, 42), kn: p(63, 60), ft: p(64, 78), kn2: p(62, 60), ft2: p(66, 78)),
                          props: [.box(CGRect(x: 56, y: 78, width: 32, height: 14))], ground: true, period: 2.8)
        f["quad"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(60, 34), ha: p(70, 32), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91), el2: p(45, 42), ha2: p(41, 56), kn2: p(49, 72), ft2: p(41, 57)),
                          b: Pose(head: p(50, 17), sh: p(50, 27), el: p(60, 34), ha: p(70, 32), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91), el2: p(45, 42), ha2: p(40, 54), kn2: p(49, 72), ft2: p(40, 55)),
                          props: [], ground: true, period: 4)
        f["side"] = Figure(a: Pose(head: p(14, 60), sh: p(22, 64), el: p(22, 90), ha: p(32, 90), hip: p(52, 76), kn: p(70, 83), ft: p(86, 90), el2: p(24, 52), ha2: p(26, 40)),
                          b: Pose(head: p(14, 60), sh: p(22, 64), el: p(22, 90), ha: p(32, 90), hip: p(52, 73.5), kn: p(70, 83), ft: p(86, 90), el2: p(24, 52), ha2: p(26, 40)),
                          props: [], ground: true, period: 4)
        f["climb"] = Figure(a: Pose(head: p(64, 22), sh: p(62, 31), el: p(66, 20), ha: p(70, 10), hip: p(62, 56), kn: p(68, 66), ft: p(70, 80), el2: p(66, 40), ha2: p(70, 46), kn2: p(64, 76), ft2: p(70, 90)),
                          b: Pose(head: p(64, 19), sh: p(62, 28), el: p(66, 40), ha: p(70, 46), hip: p(62, 53), kn: p(64, 76), ft: p(70, 90), el2: p(66, 20), ha2: p(70, 10), kn2: p(68, 66), ft2: p(70, 80)),
                          props: [.wall(73)], ground: true, period: 3.2)
        f["armCircles"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(55, 16), ha: p(57, 4), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91)),
                          b: Pose(head: p(50, 17), sh: p(50, 27), el: p(44, 38), ha: p(40, 49), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91)),
                          props: [], ground: true, period: 2)
        f["catCow"] = Figure(a: Pose(head: p(20, 72), sh: p(30, 66), el: p(30, 78), ha: p(30, 91), hip: p(62, 64), kn: p(62, 91), ft: p(82, 91)),
                          b: Pose(head: p(21, 55), sh: p(30, 70), el: p(30, 78), ha: p(30, 91), hip: p(62, 70), kn: p(62, 91), ft: p(82, 91)),
                          props: [], ground: true, period: 3.4)
        f["inclinePush"] = Figure(a: Pose(head: p(24, 51), sh: p(32, 56), el: p(32, 63), ha: p(32, 70), hip: p(58, 72), kn: p(72, 82), ft: p(86, 91)),
                          b: Pose(head: p(26, 60), sh: p(34, 64), el: p(42, 61), ha: p(32, 70), hip: p(60, 77), kn: p(72, 82), ft: p(86, 91)),
                          props: [.bench(CGRect(x: 18, y: 70, width: 26, height: 5))], ground: true, period: 2.8)
        f["woodchop"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(58, 20), ha: p(66, 13), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91)),
                          b: Pose(head: p(47, 22), sh: p(48, 32), el: p(44, 44), ha: p(36, 58), hip: p(50, 57), kn: p(55, 74), ft: p(50, 91)),
                          props: [.cable(p(94, 8))], ground: true, period: 2.8)
        f["glute"] = Figure(a: Pose(head: p(18, 85), sh: p(27, 87), el: p(40, 78), ha: p(55, 73), hip: p(50, 87), kn: p(60, 70), ft: p(68, 90), kn2: p(67, 62), ft2: p(58, 72)),
                          b: Pose(head: p(18, 85), sh: p(27, 87), el: p(38, 77), ha: p(52, 71), hip: p(50, 87), kn: p(57, 68), ft: p(66, 88), kn2: p(63, 59), ft2: p(55, 70)),
                          props: [], ground: true, period: 4)
        f["chest"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(37, 28), ha: p(37, 15), hip: p(50, 53), kn: p(52, 72), ft: p(52, 91), el2: p(51, 40), ha2: p(53, 52), kn2: p(48, 72), ft2: p(46, 91)),
                          b: Pose(head: p(58, 20), sh: p(56, 30), el: p(37, 28), ha: p(37, 15), hip: p(54, 55), kn: p(63, 72), ft: p(66, 91), el2: p(57, 43), ha2: p(59, 55), kn2: p(48, 72), ft2: p(46, 91)),
                          props: [.plainWall(35)], ground: true, period: 4)
        f["hamstring"] = Figure(a: Pose(head: p(46, 57), sh: p(44, 66), el: p(50, 75), ha: p(57, 81), hip: p(40, 89), kn: p(60, 89), ft: p(78, 89)),
                          b: Pose(head: p(66, 72), sh: p(58, 75), el: p(67, 81), ha: p(77, 85), hip: p(40, 89), kn: p(60, 89), ft: p(78, 89)),
                          props: [], ground: true, period: 4)
        f["lat"] = Figure(a: Pose(head: p(64, 40), sh: p(56, 42), el: p(65, 52), ha: p(74, 62), hip: p(36, 54), kn: p(38, 72), ft: p(36, 91)),
                          b: Pose(head: p(62, 56), sh: p(54, 53), el: p(64, 58), ha: p(74, 62), hip: p(30, 56), kn: p(36, 73), ft: p(36, 91)),
                          props: [.bench(CGRect(x: 64, y: 62, width: 30, height: 5))], ground: true, period: 4)
        f["forearm"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(62, 28), ha: p(74, 28), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91), el2: p(58, 36), ha2: p(73, 31)),
                          b: Pose(head: p(50, 17), sh: p(50, 27), el: p(62, 28), ha: p(74, 25), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91), el2: p(58, 36), ha2: p(72, 27)),
                          props: [], ground: true, period: 4)
        f["calf"] = Figure(a: Pose(head: p(67, 24), sh: p(62, 32), el: p(70, 34), ha: p(79, 30), hip: p(52, 54), kn: p(62, 72), ft: p(64, 91), kn2: p(42, 72), ft2: p(32, 91)),
                          b: Pose(head: p(69, 26), sh: p(64, 34), el: p(70, 34), ha: p(79, 30), hip: p(55, 56), kn: p(65, 73), ft: p(64, 91), kn2: p(42, 72), ft2: p(32, 91)),
                          props: [.plainWall(81)], ground: true, period: 4)
        f["child"] = Figure(a: Pose(head: p(26, 85), sh: p(35, 84), el: p(20, 88), ha: p(8, 90), hip: p(58, 77), kn: p(70, 91), ft: p(52, 91)),
                          b: Pose(head: p(26, 88), sh: p(35, 86), el: p(20, 88), ha: p(8, 90), hip: p(59, 80), kn: p(70, 91), ft: p(52, 91)),
                          props: [], ground: true, period: 4)
        f["floorPress"] = Figure(a: Pose(head: p(18, 85), sh: p(27, 87), el: p(31, 90), ha: p(31, 77), hip: p(52, 87), kn: p(64, 72), ft: p(72, 91)),
                                 b: Pose(head: p(18, 85), sh: p(27, 87), el: p(28, 76), ha: p(28, 64), hip: p(52, 87), kn: p(64, 72), ft: p(72, 91)),
                                 props: [.dumbbell], ground: true, period: 2.8)
        f["standingPress"] = Figure(a: Pose(head: p(50, 17), sh: p(50, 27), el: p(56, 35), ha: p(56, 25), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91)),
                                    b: Pose(head: p(50, 17), sh: p(50, 27), el: p(52, 15), ha: p(53, 3), hip: p(50, 53), kn: p(50, 72), ft: p(50, 91)),
                                    props: [.dumbbell], ground: true, period: 2.8)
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
        func weight(at h: CGPoint) -> Path {
            Path(roundedRect: R(CGRect(x: h.x - 5, y: h.y - 2.2, width: 10, height: 4.4)), cornerRadius: 1.2 * k)
        }

        let ink = GraphicsContext.Shading.color(.primary)
        let soft = GraphicsContext.Shading.color(.secondary)
        let faint = GraphicsContext.Shading.color(Color(.systemGray3))
        let accent = GraphicsContext.Shading.color(.coral)
        let limb = StrokeStyle(lineWidth: 3.6 * k, lineCap: .round, lineJoin: .round)
        let thin = StrokeStyle(lineWidth: 1.6 * k, lineCap: .round)
        var weights: [CGPoint] = []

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
            case .plainWall(let x):
                c.stroke(line([p(x, 0), p(x, 92)]), with: faint, style: StrokeStyle(lineWidth: 3 * k))
            case .cable(let a):
                c.stroke(line([a, q.ha]), with: soft, style: StrokeStyle(lineWidth: 1.2 * k, dash: [2 * k, 2 * k]))
                c.fill(dot(a, 2), with: soft)
            case .dumbbell:
                weights += [q.ha, q.ha2]
            case .dumbbellNear:
                weights.append(q.ha)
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

        for h in weights { c.fill(weight(at: h), with: accent) }
    }
}
