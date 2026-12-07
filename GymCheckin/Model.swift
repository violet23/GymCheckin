import Foundation

struct Exercise: Codable {
    var id: String
    var cn: String
    var en: String
    var eq: String
    var sets: Int
    var reps: String
    var rest: Int
    var weight: String
    var load = false   // shows a weight field
    var core = false   // kept in the minimum version
    var tip: String
    var query = ""
    var seconds: Int? = nil     // suggested time for one timed set; nil = counted in reps

    var demoURL: URL? {
        guard !query.isEmpty,
              let q = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "https://www.youtube.com/results?search_query=" + q)
    }

    /// Seconds for one timed set (holds, walks, stretches); nil when the move is counted in reps.
    var timerSeconds: Int? {
        if let s = seconds, s > 0 { return s }
        if let s = Plan.timed[id] { return s }
        return isCircuit ? nil : Exercise.parseSeconds(reps)
    }

    /// "25 分钟" → 1500, "30–45 秒" → 30, "约 1 小时" → 3600; nil when the text is a rep count.
    static func parseSeconds(_ text: String) -> Int? {
        let units: [(String, Int)] = [("小时", 3600), ("分钟", 60), ("秒", 1)]
        for (unit, mult) in units {
            guard let r = text.range(of: unit) else { continue }
            let before = text[..<r.lowerBound]
            let digits = before.split(whereSeparator: { !$0.isNumber }).first
            if let d = digits, let n = Int(d) { return n * mult }
        }
        return nil
    }

    /// A circuit: each set is one round of several moves, so it is ticked per round, not logged in reps.
    var isCircuit: Bool { id == "circuit" || id.hasSuffix("|circuit") }

    var metaLine: String {
        var parts = [isCircuit ? "\(sets) 轮" : (sets > 1 ? "\(sets) × " : "") + reps]
        if rest > 0 { parts.append(isCircuit ? "每轮歇 \(rest) 秒" : "休息 \(rest) 秒") }
        if !weight.isEmpty && weight != "—" { parts.append(weight) }
        if !eq.isEmpty && eq != "—" { parts.append(eq) }
        return parts.joined(separator: "  ·  ")
    }
}

struct Workout {
    let name: String
    let sub: String
    let items: [String]
}

enum Plan {
    static let days = ["A", "C", "B", "E", "A", "B", "R", "K"]

    static let pre = ["运动服、袜子、鞋放在床边", "耳机充好电，歌单选好", "水杯、门卡放在门口", "选好固定角落（背对门）"]
    static let preClimb = ["鞋、粉袋、水准备好", "今天只爬以前能轻松完成的线", "爬 30–40 分钟，感觉还行就走"]

    static func workout(for day: Int) -> Workout { workouts[days[day]]! }

    /// Default timer length per timed set, in seconds.
    static let timed: [String: Int] = [
        "cardio5": 300, "plank": 40, "side": 25, "tennis": 3600,
        "incline25": 1500, "incline30": 1800, "incline20": 1200,
        "stretchA": 30, "stretchB": 30, "stretchF": 30, "stretch10": 600, "stretch15": 900,
        "climb": 2100
    ]

    static func short(_ day: Int) -> String {
        switch days[day] {
        case "E": return "轻松"
        case "R": return "恢复"
        case "K": return "攀岩"
        default: return days[day]
        }
    }

    static let workouts: [String: Workout] = [
        "A": Workout(name: "训练 A", sub: "下肢 + 推 · 45 分钟",
                     items: ["cardio5", "warmA", "goblet", "bench", "lunge", "press", "plank", "stretchA"]),
        "B": Workout(name: "训练 B", sub: "后链 + 拉 · 45 分钟",
                     items: ["cardio5", "warmB", "rdl", "hip", "pulldown", "row", "face", "bug", "stretchB"]),
        "C": Workout(name: "训练 C", sub: "坡度走 + 全身循环 · 45 分钟",
                     items: ["incline25", "circuit", "side", "stretchF"]),
        "E": Workout(name: "轻松日", sub: "坡度走 + 拉伸，或打网球", items: ["incline30", "stretch10"]),
        "R": Workout(name: "恢复日", sub: "轻松走 + 拉伸 · 35 分钟", items: ["incline20", "stretch15"]),
        "K": Workout(name: "回攀岩馆", sub: "接上断档，不是测试", items: ["climb"])
    ]

    static let ex: [String: Exercise] = {
        let list: [Exercise] = [
            Exercise(id: "cardio5", cn: "椭圆机或单车", en: "Elliptical / Bike", eq: "有氧区", sets: 1, reps: "5 分钟", rest: 0, weight: "轻松档", tip: "微微出汗即可"),
            Exercise(id: "warmA", cn: "动态热身", en: "Dynamic Warm-up", eq: "垫子", sets: 1, reps: "深蹲 Bodyweight Squat 10 · 臀桥 Glute Bridge 10 · 手臂绕环 Arm Circles 10", rest: 0, weight: "自重", tip: "回到固定角落做", query: "bodyweight squat glute bridge warm up"),
            Exercise(id: "goblet", cn: "高脚杯深蹲", en: "Goblet Squat", eq: "1 个哑铃", sets: 3, reps: "10–12", rest: 90, weight: "15–30 lb", load: true, core: true, tip: "哑铃竖着捧在胸前，膝盖跟脚尖同方向，蹲到大腿接近水平", query: "dumbbell goblet squat form"),
            Exercise(id: "bench", cn: "哑铃平板卧推", en: "Dumbbell Bench Press", eq: "2 个哑铃 + 平凳", sets: 3, reps: "10–12", rest: 90, weight: "每只 15–25 lb", load: true, core: true, tip: "肩胛骨往后收紧贴凳，下放到胸两侧，手肘约 45°", query: "dumbbell bench press form"),
            Exercise(id: "lunge", cn: "哑铃后撤弓步", en: "Dumbbell Reverse Lunge", eq: "2 个哑铃", sets: 3, reps: "8 / 每腿", rest: 60, weight: "每只 8–15 lb", load: true, tip: "往后退一步，前腿膝盖不超脚尖太多，安静、对膝盖友好", query: "dumbbell reverse lunge form"),
            Exercise(id: "press", cn: "哑铃坐姿推举", en: "Seated Dumbbell Shoulder Press", eq: "2 个哑铃 + 凳子调到直立", sets: 3, reps: "10", rest: 60, weight: "每只 15 lb 起", load: true, tip: "收紧腹部，别弓腰，推到手臂伸直", query: "seated dumbbell shoulder press form"),
            Exercise(id: "plank", cn: "平板支撑", en: "Plank", eq: "垫子", sets: 2, reps: "30–45 秒", rest: 30, weight: "自重", tip: "臀部和肩膀一条线", query: "plank proper form"),
            Exercise(id: "stretchA", cn: "拉伸", en: "Quad · Glute · Chest Stretch", eq: "垫子", sets: 1, reps: "各 30 秒", rest: 0, weight: "—", tip: "每个 30 秒，慢慢呼吸。做完放回哑铃，擦凳子", query: "quad glute chest stretch after workout"),
            Exercise(id: "warmB", cn: "动态热身", en: "Dynamic Warm-up", eq: "垫子", sets: 1, reps: "臀桥 Glute Bridge 10 · 猫牛式 Cat-Cow 8 · 空手划船 Air Row 10", rest: 0, weight: "自重", tip: "回到固定角落做", query: "cat cow glute bridge warm up"),
            Exercise(id: "rdl", cn: "哑铃罗马尼亚硬拉", en: "Dumbbell Romanian Deadlift", eq: "2 个哑铃", sets: 3, reps: "10", rest: 90, weight: "每只 15–25 lb", load: true, core: true, tip: "膝盖微屈，屁股往后推，背挺直，哑铃贴着大腿滑到小腿中段", query: "dumbbell romanian deadlift form"),
            Exercise(id: "hip", cn: "哑铃臀推", en: "Dumbbell Hip Thrust", eq: "1 个哑铃 + 平凳", sets: 3, reps: "12", rest: 60, weight: "20–35 lb", load: true, tip: "上背靠凳边，哑铃压在髋部（垫块毛巾），顶端夹紧臀部停 1 秒", query: "dumbbell hip thrust bench form"),
            Exercise(id: "pulldown", cn: "高位下拉", en: "Lat Pulldown", eq: "高位下拉器", sets: 3, reps: "10–12", rest: 75, weight: "中等档位", load: true, core: true, tip: "先沉肩再拉，拉到下巴到锁骨之间，慢慢放回", query: "lat pulldown proper form"),
            Exercise(id: "row", cn: "绳索划船", en: "Cable Row", eq: "龙门架低位 + 拉手", sets: 3, reps: "10–12", rest: 60, weight: "中等档位", load: true, tip: "挺胸，手肘贴身往后拉，肩胛骨夹紧", query: "standing cable row form"),
            Exercise(id: "face", cn: "绳索面拉", en: "Cable Face Pull", eq: "龙门架调到眼睛高度 + 绳索", sets: 2, reps: "15", rest: 45, weight: "轻档位", load: true, tip: "拉向额头，手肘抬高，双手往两边分开", query: "cable face pull form"),
            Exercise(id: "bug", cn: "死虫", en: "Dead Bug", eq: "垫子", sets: 2, reps: "8 / 每侧", rest: 30, weight: "自重", tip: "下背始终贴地，动作慢", query: "dead bug exercise form"),
            Exercise(id: "stretchB", cn: "拉伸", en: "Hamstring · Lat · Forearm Stretch", eq: "垫子", sets: 1, reps: "各 30 秒", rest: 0, weight: "—", tip: "每个 30 秒。做完放回器械和拉手", query: "hamstring lat forearm stretch"),
            Exercise(id: "incline25", cn: "跑步机坡度走", en: "Incline Treadmill Walk", eq: "跑步机", sets: 1, reps: "25 分钟", rest: 0, weight: "坡度 8–12% · 2.8–3.4 mph", core: true, tip: "不扶扶手，说话会有点喘但能说完整句子", query: "incline treadmill walk form"),
            Exercise(id: "circuit", cn: "全身循环", en: "Full-body Circuit", eq: "凳子、龙门架、哑铃", sets: 3, reps: "登凳 10/腿 → 斜板俯卧撑 10 → 绳索伐木 10/侧 → 提箱走 30 秒/侧", rest: 60, weight: "哑铃 20–30 lb", load: true, tip: "按 ①→④ 做完算一轮，共 3 轮", query: "bench step up incline push up cable woodchop suitcase carry"),
            Exercise(id: "side", cn: "侧平板", en: "Side Plank", eq: "垫子", sets: 2, reps: "20–30 秒 / 每侧", rest: 20, weight: "自重", tip: "身体一条线", query: "side plank form"),
            Exercise(id: "stretchF", cn: "全身拉伸", en: "Full-body Stretch", eq: "垫子", sets: 1, reps: "各 30 秒", rest: 0, weight: "—", tip: "每个 30 秒，慢慢呼吸，不要弹震", query: "full body stretch after workout 5 minutes"),
            Exercise(id: "incline30", cn: "跑步机坡度走", en: "Incline Treadmill Walk", eq: "跑步机", sets: 1, reps: "30 分钟", rest: 0, weight: "坡度 8–12% · 2.8–3.4 mph", core: true, tip: "今天要打网球的话，用网球代替这一项", query: "incline treadmill walk form"),
            Exercise(id: "stretch10", cn: "全身拉伸", en: "Full-body Stretch", eq: "垫子", sets: 1, reps: "10 分钟", rest: 0, weight: "—", tip: "每个 30 秒到 1 分钟，慢慢呼吸，不要弹震", query: "full body stretch 10 minutes"),
            Exercise(id: "incline20", cn: "跑步机坡度走（轻）", en: "Easy Incline Walk", eq: "跑步机", sets: 1, reps: "20 分钟", rest: 0, weight: "坡度 6–8% · 2.8–3.2 mph", core: true, tip: "比平时轻，当作散步", query: "incline treadmill walk form"),
            Exercise(id: "stretch15", cn: "全身拉伸", en: "Full-body Stretch", eq: "垫子", sets: 1, reps: "15 分钟", rest: 0, weight: "—", tip: "重点放松小臂和肩，为明天攀岩做准备", query: "forearm shoulder stretch for climbers"),
            Exercise(id: "tennis", cn: "网球", en: "Tennis", eq: "网球场", sets: 1, reps: "约 1 小时", rest: 0, weight: "—", core: true, tip: "打之前活动一下肩和脚踝，打完做下面的拉伸"),
            Exercise(id: "climb", cn: "轻松攀岩", en: "Easy Climbing Session", eq: "攀岩馆", sets: 1, reps: "30–40 分钟", rest: 0, weight: "以前能轻松完成的线", core: true, tip: "注意力放在脚法和重心，不挑战，做完就走")
        ]
        return Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
    }()
}
