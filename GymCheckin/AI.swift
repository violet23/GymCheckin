import Foundation
import Security

// MARK: - API key in the Keychain (never in the code or the repo)

enum Keychain {
    private static let service = "gymcheckin.anthropic"
    private static let account = "api-key"

    static func read() -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true,
                                kSecMatchLimit as String: kSecMatchLimitOne]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ value: String) {
        delete()
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                                kSecValueData as String: Data(trimmed.utf8)]
        SecItemAdd(q as CFDictionary, nil)
    }

    static func delete() {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
    }
}

// MARK: - Claude Messages API

enum AIModel: String, CaseIterable, Identifiable {
    case haiku = "claude-haiku-5-5"
    case sonnet = "claude-sonnet-5-5"
    var id: String { rawValue }
    var title: String { self == .haiku ? "Haiku 5.5（快、便宜）" : "Sonnet 5.5（更细致）" }

    static var current: AIModel {
        get { AIModel(rawValue: UserDefaults.standard.string(forKey: "ai-model") ?? "") ?? .haiku }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "ai-model") }
    }
}

struct ChatTurn: Codable {
    let role: String      // "user" or "assistant"
    let content: String
}

enum AIError: LocalizedError {
    case noKey, http(Int, String), empty
    var errorDescription: String? {
        switch self {
        case .noKey: return "还没有填 API key。点右上角的齿轮去设置。"
        case .http(let code, let msg): return "请求失败（\(code)）：\(msg)"
        case .empty: return "AI 没有返回内容，再试一次。"
        }
    }
}

enum Claude {
    private static func request(system: String, turns: [ChatTurn], maxTokens: Int, images: [Data], stream: Bool) throws -> URLRequest {
        guard let key = Keychain.read(), !key.isEmpty else { throw AIError.noKey }
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 120
        req.setValue(key, forHTTPHeaderField: "x-api-key")
        req.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        req.setValue("application/json", forHTTPHeaderField: "content-type")
        var body: [String: Any] = [
            "model": AIModel.current.rawValue,
            "max_tokens": maxTokens,
            "system": system,
            "stream": stream,
            "messages": turns.enumerated().map { pair -> [String: Any] in
                let n = pair.offset, t = pair.element
                // photos go with the last user message, before its text
                guard n == turns.count - 1, t.role == "user", !images.isEmpty else {
                    return ["role": t.role, "content": t.content]
                }
                var blocks: [[String: Any]] = images.map {
                    ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg",
                                                  "data": $0.base64EncodedString()]]
                }
                blocks.append(["type": "text", "text": t.content])
                return ["role": t.role, "content": blocks]
            }
        ]
        // Haiku thinks by default, which is slow for these short coaching tasks; answer directly instead.
        if AIModel.current == .haiku { body["thinking"] = ["type": "disabled"] }
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        return req
    }

    static func send(system: String, turns: [ChatTurn], maxTokens: Int = 4096, images: [Data] = []) async throws -> String {
        let req = try request(system: system, turns: turns, maxTokens: maxTokens, images: images, stream: false)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard code == 200 else {
            let msg = ((json?["error"] as? [String: Any])?["message"] as? String) ?? String(decoding: data, as: UTF8.self)
            throw AIError.http(code, msg)
        }
        let blocks = json?["content"] as? [[String: Any]] ?? []
        var text = ""
        for block in blocks where (block["type"] as? String) == "text" {
            text += (block["text"] as? String) ?? ""
        }
        guard !text.isEmpty else {
            // Thinking counts toward max_tokens, so a reply can end before any text.
            if (json?["stop_reason"] as? String) == "max_tokens" { throw AIError.http(200, "回答被截断了，再试一次。") }
            throw AIError.empty
        }
        return text
    }

    /// Streams the reply, calling `onText` with everything received so far, and returns the full text.
    static func stream(system: String, turns: [ChatTurn], maxTokens: Int = 4096,
                       onText: @escaping @MainActor (String) -> Void) async throws -> String {
        let req = try request(system: system, turns: turns, maxTokens: maxTokens, images: [], stream: true)
        let (bytes, resp) = try await URLSession.shared.bytes(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code != 200 {
            var raw = ""
            for try await line in bytes.lines { raw += line }
            let json = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any]
            throw AIError.http(code, ((json?["error"] as? [String: Any])?["message"] as? String) ?? raw)
        }
        var text = ""
        for try await line in bytes.lines {
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            guard let event = (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [String: Any] else { continue }
            switch event["type"] as? String {
            case "content_block_delta":
                if let delta = event["delta"] as? [String: Any], (delta["type"] as? String) == "text_delta",
                   let piece = delta["text"] as? String {
                    text += piece
                    let snapshot = text
                    await onText(snapshot)
                }
            case "error":
                let msg = ((event["error"] as? [String: Any])?["message"] as? String) ?? "出错了"
                throw AIError.http(0, msg)
            default:
                break
            }
        }
        guard !text.isEmpty else { throw AIError.empty }
        return text
    }

    /// Pulls the first {...} object out of a reply and decodes it.
    static func decodeJSON<T: Decodable>(_ type: T.Type, from text: String) -> T? {
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b else { return nil }
        return try? JSONDecoder().decode(T.self, from: Data(text[a...b].utf8))
    }
}

// MARK: - What the AI may send back

/// A move proposed by the AI; every field is optional so a partial answer still decodes.
struct AIExercise: Codable {
    var cn: String?
    var en: String?
    var eq: String?
    var sets: Int?
    var reps: String?
    var rest: Int?
    var weight: String?
    var tip: String?
    var query: String?
    var seconds: Int?

    func toExercise(id: String) -> Exercise {
        let w = weight ?? "自重"
        return Exercise(id: id, cn: cn ?? "替代动作", en: en ?? "", eq: eq ?? "—",
                        sets: max(1, sets ?? 3), reps: reps ?? "10", rest: rest ?? 60, weight: w,
                        load: w.contains("lb") || w.contains("档"), core: true,
                        tip: tip ?? "", query: query ?? en ?? "", seconds: seconds)
    }
}

/// Reply to a question about one exercise. `replacement` is set when the AI proposes a swap.
struct AskReply: Codable {
    var reply: String
    var replacement: AIExercise?
}

/// Reply to "调整计划".
struct PlanReply: Codable {
    var reply: String
    var days: [AIDayTweakOn]?
    var schedule: [AIDayChange]?
}

struct AIDayTweakOn: Codable {
    var date: String
    var remove: [String]?
    var sets: [String: Int]?
    var add: [AIExercise]?
}

/// One calendar day the coach wants to change.
struct AIDayChange: Codable {
    var date: String            // yyyy-MM-dd
    var kind: String?           // strength / tennis / climb / easy / rest
    var workout: String?        // A / B / C on strength days
    var time: String?
    var note: String?
}

struct AIDayTweak: Codable {
    var remove: [String]?
    var sets: [String: Int]?
    var add: [AIExercise]?
}

/// End-of-day review.
struct ReviewReply: Codable {
    var review: String?
    var planChanged: Bool?
    var changeSummary: String?
    var schedule: [AIDayChange]?
    var tomorrow: AIDayTweak?
    var memory: String?
    var memoryAdd: [String]?
    var memoryDrop: [String]?
    var eta: AIEta?
}

struct AIEta: Codable {
    var date: String?
    var reason: String?
}

/// Reply to a schedule request from the calendar ("周四网球取消了").
struct ScheduleReply: Codable {
    var reply: String
    var schedule: [AIDayChange]?
}

struct FoodEstimate: Codable {
    var kcal: Int?
    var protein: Int?
    var note: String?
    var desc: String?
}

// MARK: - Prompts

enum Coach {
    /// The app's single store, so every prompt can include the goal and what the coach has learned.
    static weak var store: Store?

    static let startingMemory = """
    【身体】
    - 有力量训练基础，动作大概会
    - 攀岩后小臂、全身偏紧
    【习惯】
    - 一停练就难重新开始
    - 怕健身房有人看到
    - 工作忙，多在晚上练
    【有效的方法】
    - 低门槛、不连续断档
    """

    static var profile: String {
        var text = """
        你是用户的私人健身教练，用简体中文回答，简短（一般不超过 150 字）。
        风格：犀利、直接、只说实话。吃多了就说吃多了，偷懒了就说偷懒了，练得好就具体说好在哪，
        并且说清楚可能的后果（例如“照这样下去，完成日期会推后大约两周”）。
        不骂人、不羞辱、不评论身材长相；不说空话、套话和不痛不痒的鼓励，每句话都要有信息量。
        公寓健身房器械：哑铃（磅，常见 5 lb 一档）、可调节凳、龙门架/绳索、高位下拉、跑步机、椭圆机、单车、垫子。
        重量一律用 lb，跑步机速度用 mph。
        不确定的事情直说不确定；出现疼痛（不是肌肉酸）时让用户停下，必要时看医生。
        """
        if let st = store {
            let g = st.s.goal
            let now = st.currentWeight.map { String(format: "%.1f kg", $0) } ?? "还没记录"
            text += """

            用户：\(st.s.profile.sex)，\(st.s.profile.age) 岁，\(Int(st.s.profile.heightCm)) cm，日常活动：\(st.s.profile.activity)。\(st.s.profile.background.isEmpty ? "" : "运动背景/身体情况：" + st.s.profile.background)
            目标：\(g.kind)，从 \(String(format: "%.1f", g.startWeight)) kg 到 \(String(format: "%.1f", g.targetWeight)) kg，\(g.startDate) 开始。当前体重：\(now)。
            每日饮食目标：约 \(st.kcalTarget) kcal，蛋白质约 \(g.proteinTarget) g（按基础代谢 × 活动量再减约 400 kcal 算出）。
            \(st.weeklyTrend.map { String(format: "最近体重趋势：每周 %+.2f kg。", $0) } ?? "体重数据还不够算趋势。")
            你目前对用户的了解（请在回答时用上）：
            \(st.s.memory)
            """
        }
        return text
    }

    static func describe(_ e: Exercise) -> String {
        "\(e.cn)（\(e.en)），\(e.sets) 组 × \(e.reps)，休息 \(e.rest) 秒，重量 \(e.weight)，器械：\(e.eq)"
    }

    static func describeSets(_ entries: [SetEntry]) -> String {
        let done = entries.enumerated().filter { $0.element.done }
        guard !done.isEmpty else { return "还没有完成任何一组。" }
        return done.map { "第 \($0.offset + 1) 组：\($0.element.weight.isEmpty ? "—" : $0.element.weight) × \($0.element.reps.isEmpty ? "—" : $0.element.reps)" }
            .joined(separator: "；")
    }

    static func askSystem(exercise e: Exercise, entries: [SetEntry], workout: String) -> String {
        profile + """

        今天的训练：\(workout)。
        用户正在问这个动作：\(describe(e))。
        已记录：\(describeSets(entries))

        只输出一个 JSON 对象，不要输出其他文字：
        {"reply": "给用户看的回答", "replacement": null}
        如果用户需要换动作（例如器械被占、做不了、太难或太简单），把 replacement 填成一个效果相当、
        用剩下的器械能做的动作：
        {"cn": "中文名", "en": "英文名", "eq": "器械", "sets": 3, "reps": "10–12", "rest": 60,
         "weight": "每只 15–20 lb 或 自重", "tip": "一句动作要点", "query": "英文搜索词，用于找教学视频",
         "seconds": 按时间做的动作（平板支撑、走路、拉伸、网球等）填每组建议秒数，按次数做的填 null}
        不需要换动作时 replacement 为 null。
        """
    }

    /// Last 7 days and next 10 days, in a compact form the coach can reason over.
    static func history(_ store: Store) -> String {
        var lines: [String] = ["最近 7 天："]
        for n in stride(from: -6, through: 0, by: 1) {
            let k = Store.key(daysFromToday: n)
            let l = store.log(k)
            let p = store.plan(k)
            var parts = ["\(k) \(p.title)"]
            if p.kind != .rest { parts.append("完成 \(Int(store.progress(k) * 100))%") }
            if !l.kg.isEmpty { parts.append("体重 \(l.kg) kg") }
            if !l.food.isEmpty { parts.append("饮食约 \(l.kcal) kcal、蛋白质 \(l.proteinGrams) g") }
            if !l.feeling.isEmpty { parts.append("感受：\(l.feeling)") }
            lines.append("- " + parts.joined(separator: "，"))
        }
        lines.append("接下来 10 天的安排：")
        for n in 1...10 {
            let k = Store.key(daysFromToday: n)
            let p = store.plan(k)
            lines.append("- \(k)（\(Store.label(k))）\(p.title)\(p.time.isEmpty ? "" : " \(p.time)")\(p.note.isEmpty ? "" : "，\(p.note)")")
        }
        return lines.joined(separator: "\n")
    }

    static func today(_ store: Store) -> String {
        let k = Store.today
        let l = store.log(k)
        var lines = ["今天（\(k)）：\(store.workoutName(k))"]
        if let start = l.startedAt {
            let f = DateFormatter()
            f.dateFormat = "HH:mm"
            let end = l.lastAt ?? start
            let minutes = Int(end.timeIntervalSince(start) / 60)
            lines.append("训练时间：\(f.string(from: start)) 开始，最后一次记录 \(f.string(from: end))，约 \(minutes) 分钟（从第一次打勾或填数字算起）")
        }
        for e in store.visible(k) {
            var line = "- \(e.cn)（计划 \(e.sets) 组 × \(e.reps)，建议重量 \(e.weight)）：\(describeSets(store.entries(k, e)))"
            if let last = store.lastSession(e.id, before: k) {
                line += "｜上次 \(last.key)：\(describeSets(last.sets))"
            }
            lines.append(line)
        }
        lines.append("饮食：" + (l.food.isEmpty ? "没有记录" : l.food.map { "\($0.text)（约 \($0.kcal ?? 0) kcal，蛋白质 \($0.protein ?? 0) g）" }.joined(separator: "；")))
        lines.append("体重：\(l.kg.isEmpty ? "没填" : l.kg + " kg" + (l.kgTime.isEmpty ? "" : "（\(l.kgTime) 称）"))；感受：\(l.feeling.isEmpty ? "没填" : l.feeling)")
        return lines.joined(separator: "\n")
    }

    static let scheduleRules = """
    排课规则：
    - 每周大约 3–4 次力量（训练 A/B/C 轮换），网球目前是周二、周四早上 8:30，攀岩在周五晚上或周末、时间不固定。
    - 力量日之间尽量隔开；连续两天高强度后安排休息或轻松走；每周至少 1 天完全休息。
    - 用户很累、睡不好、某处疼痛、体重连续上升或饮食超标时，可以把某天换成休息或轻松走，或增加一次轻松走。
    - kind 只能是 strength / tennis / climb / easy / rest；strength 要给 workout（A、B 或 C）。
    """

    static let reviewMarker = "===计划数据==="

    static func reviewSystem(_ store: Store) -> String {
        profile + """

        现在是一天结束，请给用户做今天的总评，并判断后面的计划要不要改。

        \(history(store))

        \(today(store))

        \(scheduleRules)

        第一行写今日评分：「今日评分 ⭐⭐⭐☆☆」（1–5 颗实心星，按训练完成度、饮食和执行情况打分，
        不放水），后面跟一个最贴切的表情，例如 🔥 😤 🐢 😴 🫡。
        然后写 5 段，整篇正文不超过 320 字，每段单独一行小标题，标题前带固定表情：
        💪【今天的表现】
        🥗【体重和饮食】
        ⚠️【明天注意】
        📅【计划】
        🎯【目标进度】
        正文里可以适当用 1–2 个贴切的表情点缀（比如 🍚 🥩 😮‍💨 ✅），但不要每句都加；语气照样犀利直接。
        💪 这段 2–4 句，逐个点评主要力量动作（有氧和拉伸一句带过）：
        - 组数、次数有没有完成计划；没做完、次数明显不够、跳过动作，就直说偷懒了，以及会有什么后果。
        - 重量在不在建议区间；和上次比是进步、持平还是退步（给出具体数字）。
        - 每组都做到次数上限、看起来轻松，就让她下次加重量，给出具体磅数（哑铃一般加 5 lb）；
          完成得很吃力或后几组掉次数，就保持重量。
        - 练得好的地方要具体说好在哪，不要空泛夸奖。
        其他段每段 1–2 句。
        🥗 这段第一句必须明确下结论：今天「吃多了 / 吃少了 / 刚好」，写出今天约多少 kcal、目标多少、差多少，
        蛋白质够不够（目标约 \(store.s.goal.proteinTarget) g）；超出 150 kcal 以上就算吃多了，少于目标 300 kcal 以上就算吃少了
        （吃太少同样要指出：会掉肌肉、更容易暴食）。没记饮食就直说“没记饮食，没法判断，这是在给自己留后门”之类的话，并说后果。
        饮食记录不全（比如只记了一餐）时，按已记录的说，并指出可能漏记。
        体重会因水分和称重时间每天波动 0.5–1 kg，看趋势，不要因为一天的数字下结论；数据不够时直说。
        【目标进度】里给出预计完成日期：按目前的执行情况（体重趋势、训练完成度、饮食），
        如果比上次预计提前或推后，说明原因。上次预计：\(store.s.goal.eta.isEmpty ? "还没有" : store.s.goal.eta)。
        「对用户的了解」是长期记忆，只记稳定的特点，不记某一天发生的事：
        身体（力量水平、哪里容易累、恢复快慢）、习惯/性格（容易在哪偷懒、什么能让她坚持）、对她有效的方法。
        只有反复出现、或者她明确说过的才写；每条不超过 15 个字，像“下肢力量好，推类偏弱”这样。
        memoryAdd 写新的长期发现（大多数天应该是空数组），memoryDrop 写不再成立的旧要点原文。
        如果你认为需要改后面的计划，直接给出改动（用户已同意由你直接修改，事后告知）。
        📅【计划】这段必须和下面 JSON 里的改动完全一致：JSON 里有改动就逐条说改了哪天、改成什么；
        没有改动就写“计划不变”，并说明为什么不用改。上面给你的安排已经包含之前的改动，不要重复提已经生效的改动。

        输出格式（严格遵守）：
        先直接写总评正文（就是上面 5 段，纯文字，用户会边生成边看）；
        正文写完后另起一行，只写 \(reviewMarker)
        然后输出一个 JSON 对象，不要再写其他文字：
        {"planChanged": true 或 false,
         "changeSummary": "如果改了：一两句话说明改了什么、为什么",
         "schedule": [ {"date": "yyyy-MM-dd", "kind": "rest", "workout": null, "time": null, "note": "原因"} ],
         "tomorrow": {"remove": ["明天动作 id"], "sets": {"动作 id": 组数}, "add": []},
         "eta": {"date": "yyyy-MM-dd", "reason": "一两句话：为什么是这个日期，比上次提前/推后多少"},
         "memoryAdd": ["新发现，一条一句"],
         "memoryDrop": ["要删掉的旧要点原文"]}
        schedule 只列要改的日子（今天之后的 14 天内）。tomorrow 只在需要微调明天具体动作时填写，id 来自下面明天的动作列表：
        \(store.visible(Store.tomorrow).map { "id=\($0.id) \($0.cn) \($0.sets) 组" }.joined(separator: "；"))
        """
    }

    static func scheduleSystem(_ store: Store) -> String {
        profile + """

        用户想调整日历上的安排。今天是 \(Store.today)（\(Store.label(Store.today))）。

        \(history(store))

        \(scheduleRules)

        只输出一个 JSON 对象，不要输出其他文字：
        {"reply": "一两句话说明改了什么", "schedule": [ {"date": "yyyy-MM-dd", "kind": "...", "workout": "A", "time": "8:30", "note": "原因"} ]}
        schedule 只列要改的日子，日期必须是今天或以后。
        """
    }

    static let memorySystem = """
    把下面这份「教练对用户的了解」精炼成长期记忆：
    - 只留稳定的特点，删掉某一天发生的具体事情、重复的内容和空话。
    - 分成三组，每组一行标题：【身体】【习惯】【有效的方法】，每组 1–4 条，每条以「- 」开头，不超过 15 个字。
    - 基本信息（身高、体重、年龄、目标）已经另外保存，不要写进来。
    只输出精炼后的文字，不要任何解释。
    """

    static let foodSystem = """
    你是营养估算助手。用户用一句中文描述吃了什么，或者发一张食物照片（可能附一句补充说明），
    请估算这一餐的总热量和蛋白质。照片里看不清份量时按盘子、餐具大小判断；
    份量没说清楚时按美国常见的一人份估算，宁可略偏高。
    只输出一个 JSON 对象，不要输出其他文字：
    {"kcal": 整数, "protein": 蛋白质克数（整数）, "note": "一句很短的说明，比如按哪种份量估的",
     "desc": "这餐是什么的简短中文描述，例如：照烧鸡腿饭（约一碗米饭）"}
    """

    /// One entry point for any change: today, tomorrow or later days, in the user's own words.
    static func planSystem(_ store: Store) -> String {
        func list(_ key: String) -> String {
            let items = store.visible(key)
            if items.isEmpty { return "（\(store.plan(key).title)，没有具体动作）" }
            return items.map { "  - id=\($0.id)：\(describe($0))" }.joined(separator: "\n")
        }
        let now = DateFormatter()
        now.dateFormat = "HH:mm"
        return profile + """

        现在是 \(Store.label(Store.today)) \(now.string(from: Date()))。
        今天（\(Store.today)）\(store.workoutName(Store.today))，动作：
        \(list(Store.today))
        明天（\(Store.tomorrow)）\(store.workoutName(Store.tomorrow))，动作：
        \(list(Store.tomorrow))

        \(history(store))

        \(scheduleRules)

        用户会用自己的话说情况，时间可能说得很模糊（“晚上要加班”“刚打完网球”“周四有事”“这几天很累”）。
        先判断说的是哪一天：没说日期、说“刚”“现在”“今晚”指今天；说“明天”指明天；说星期几就按日历推算。
        然后按减脂目标调整：
        - 力量训练的核心动作尽量保留，减脂期要保住肌肉；先删辅助动作，或者每个动作少一组。
        - 网球、攀岩等是有氧，可以顶替坡度走、开头的有氧热身。
        - 已经很累或下肢已经练过时，减少下肢组数，不额外加量；不要用加练“补偿”饮食。
        - 时间很紧时保留热身和 2–3 个核心动作。
        - 今天和明天可以改具体动作（days）；更远的日子只改类型（schedule）。
        - 新加的动作要按固定格式填全：按时间做的（走路、拉伸、网球、平板支撑等）一定要填 seconds，reps 写成“30 分钟”这样。

        只输出一个 JSON 对象，不要输出其他文字：
        {"reply": "用 2–3 句话说明改了哪天、改了什么、为什么",
         "days": [ {"date": "yyyy-MM-dd（只能是今天或明天）", "remove": ["动作 id"], "sets": {"动作 id": 新组数},
                    "add": [ {"cn","en","eq","sets","reps","rest","weight","tip","query","seconds"} ]} ],
         "schedule": [ {"date": "yyyy-MM-dd", "kind": "strength/tennis/climb/easy/rest", "workout": "A", "time": null, "note": "原因"} ]}
        不需要的字段给空数组。id 必须来自上面对应那天的列表。不用改就把 days 和 schedule 都给空数组，并在 reply 里说为什么。
        """
    }
}
