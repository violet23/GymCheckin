import SwiftUI

// MARK: - Settings: API key and model

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var keyInput = ""
    @State private var hasKey = Keychain.read() != nil
    @State private var model = AIModel.current
    @State private var testing = false
    @State private var testResult: String?
    @State private var saveMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("粘贴 sk-ant- 开头的 key", text: $keyInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        if keyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            saveMessage = "先把 key 粘贴到上面的输入框里。"
                            return
                        }
                        Keychain.save(keyInput)
                        keyInput = ""
                        hasKey = Keychain.read() != nil
                        saveMessage = hasKey ? "✓ key 已保存，可以点下面的「测试连接」" : "保存失败，再试一次。"
                    } label: {
                        Text("保存 key")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundColor(.white)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.coral))
                    }
                    .buttonStyle(.plain)
                    if let m = saveMessage { Text(m).font(.footnote) }
                    if hasKey {
                        Button("删除已保存的 key", role: .destructive) {
                            Keychain.delete()
                            hasKey = false
                        }
                    }
                } header: {
                    Text("Claude API key")
                } footer: {
                    Text(hasKey ? "已保存在这台手机的钥匙串里。" : "还没有保存 key。")
                        + Text("key 只存在手机上，不在代码里，也不会进 GitHub。")
                }

                Section("模型") {
                    Picker("模型", selection: $model) {
                        ForEach(AIModel.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .onChange(of: model) { _, new in AIModel.current = new }
                }

                Section {
                    Button(testing ? "测试中…" : "测试连接") { test() }
                        .disabled(!hasKey || testing)
                    if let r = testResult {
                        Text(r).font(.footnote)
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }

    private func test() {
        testing = true
        testResult = nil
        Task {
            do {
                let r = try await Claude.send(system: "只回复四个字：连接成功",
                                              turns: [ChatTurn(role: "user", content: "测试")], maxTokens: 1024)
                testResult = "✓ " + r
            } catch {
                testResult = error.localizedDescription
            }
            testing = false
        }
    }
}

// MARK: - Ask the coach about one exercise (swap, form, pain, weight)

struct AskSheet: View {
    let e: Exercise
    let day: String
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var turns: [ChatTurn] = []
    @State private var input = ""
    @State private var busy = false
    @State private var error: String?
    @State private var proposal: AIExercise?
    @FocusState private var inputFocused: Bool

    private let quick = [
        "凳子被占了，帮我换一个等效的动作",
        "我感觉不到目标肌肉在发力，哪里不对？",
        "做完某个地方有点疼，正常吗？",
        "这个重量偏轻还是偏重？下一组怎么调？"
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(Coach.describe(e)).font(.footnote).foregroundColor(.secondary)
                            if turns.isEmpty {
                                Text("说说你的情况，比如哪个器械被占、哪里发力不对、哪里不舒服。")
                                    .font(.subheadline)
                                ForEach(quick, id: \.self) { q in
                                    Button { input = q; inputFocused = true } label: {
                                        Text(q).font(.subheadline)
                                            .padding(.horizontal, 12).padding(.vertical, 8)
                                            .background(Capsule().fill(Color(.secondarySystemBackground)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            ForEach(turns.indices, id: \.self) { n in
                                Bubble(text: display(turns[n]), mine: turns[n].role == "user")
                            }
                            if let p = proposal { proposalCard(p) }
                            if busy { ProgressView("教练在想…").padding(.vertical, 6) }
                            if let error { Text(error).font(.footnote).foregroundColor(.red) }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(16)
                    }
                    .onChange(of: turns.count) { _, _ in withAnimation { proxy.scrollTo("bottom") } }
                    .onChange(of: busy) { _, _ in withAnimation { proxy.scrollTo("bottom") } }
                }
                Divider()
                HStack(spacing: 8) {
                    TextField("描述你的情况…", text: $input, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($inputFocused)
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemBackground)))
                    Button { send() } label: {
                        Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
                    }
                    .disabled(busy || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(12)
            }
            .navigationTitle("问教练 · \(e.cn)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }
    }

    private func display(_ t: ChatTurn) -> String {
        t.role == "assistant" ? (Claude.decodeJSON(AskReply.self, from: t.content)?.reply ?? t.content) : t.content
    }

    private func proposalCard(_ p: AIExercise) -> some View {
        let ex = p.toExercise(id: "preview")
        return VStack(alignment: .leading, spacing: 6) {
            Text("建议替换为").font(.caption).foregroundColor(.secondary)
            Text(ex.cn).font(.headline)
            if !ex.en.isEmpty { Text(ex.en).font(.subheadline).foregroundColor(.secondary) }
            Text(ex.metaLine).font(.footnote)
            if !ex.tip.isEmpty { Text(ex.tip).font(.footnote).foregroundColor(.secondary) }
            Button { applySwap(p) } label: {
                Text("今天用这个替换「\(e.cn)」")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundColor(.white)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.coral))
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.coral.opacity(0.12)))
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        input = ""
        error = nil
        proposal = nil
        turns.append(ChatTurn(role: "user", content: text))
        busy = true
        let system = Coach.askSystem(exercise: e, entries: store.entries(day, e),
                                     workout: store.workoutName(day))
        let history = turns
        Task {
            do {
                let reply = try await Claude.send(system: system, turns: history)
                turns.append(ChatTurn(role: "assistant", content: reply))
                proposal = Claude.decodeJSON(AskReply.self, from: reply)?.replacement
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }

    private func applySwap(_ p: AIExercise) {
        let stamp = Int(Date().timeIntervalSince1970)
        store.update(day) { l in
            if let idx = l.adjust.added.firstIndex(where: { $0.id == e.id }) {
                l.adjust.added[idx] = p.toExercise(id: "add-\(stamp)")
            } else {
                let original = l.swaps.first(where: { $0.value.id == e.id })?.key ?? e.id
                l.swaps[original] = p.toExercise(id: "swap-\(original)-\(stamp)")
            }
        }
        dismiss()
    }
}

struct Bubble: View {
    let text: String
    let mine: Bool

    var body: some View {
        HStack {
            if mine { Spacer(minLength: 40) }
            Text(text)
                .font(.subheadline)
                .padding(12)
                .foregroundColor(mine ? .white : .primary)
                .background(RoundedRectangle(cornerRadius: 16)
                    .fill(mine ? Color.coral : Color(.secondarySystemBackground)))
                .textSelection(.enabled)
            if !mine { Spacer(minLength: 40) }
        }
    }
}

// MARK: - Adjust today's plan (tennis, short on time, tired…)

struct AdjustSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var busy = false
    @State private var error: String?
    @State private var reply: String?
    @State private var details: [String] = []

    private let quick = ["刚打完 60 分钟网球", "今晚要加班，只有 20 分钟", "这周四网球取消了", "这几天很累，想多休息一天"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("用自己的话说说情况，哪天都行。教练会判断是哪一天、该怎么改，直接改好再告诉你。")
                        .font(.subheadline).foregroundColor(.secondary)
                    TextField("例如：明晚要聚餐，周六想去攀岩", text: $input, axis: .vertical)
                        .lineLimit(2...5)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemBackground)))
                    FlowChips(items: quick) { input = $0 }
                    Button { ask() } label: {
                        Text(busy ? "教练在改…" : "让教练调整")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .foregroundColor(.white)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.coral))
                    }
                    .buttonStyle(.plain)
                    .disabled(busy || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if let error { Text(error).font(.footnote).foregroundColor(.red) }
                    if let reply {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(reply).font(.subheadline)
                            if details.isEmpty {
                                Text("计划没有变动。").font(.footnote).foregroundColor(.secondary)
                            } else {
                                ForEach(details, id: \.self) { Text("· " + $0).font(.footnote.weight(.semibold)) }
                                Text("不满意就再说一句，或者在那天的卡片上点「撤销这些调整」。")
                                    .font(.caption).foregroundColor(.secondary)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.coral.opacity(0.12)))
                    }
                }
                .padding(16)
            }
            .navigationTitle("调整计划")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }

    private func ask() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        busy = true
        error = nil
        reply = nil
        details = []
        let system = Coach.planSystem(store)
        Task {
            do {
                let raw = try await Claude.send(system: system, turns: [ChatTurn(role: "user", content: text)])
                if let r = Claude.decodeJSON(PlanReply.self, from: raw) {
                    var done = store.applySchedule(r.schedule ?? [], reason: r.reply)
                    for d in r.days ?? [] where d.date == Store.today || d.date == Store.tomorrow {
                        done += store.applyDayAdjust(d.date, remove: d.remove ?? [], sets: d.sets ?? [:],
                                                     add: d.add ?? [], note: r.reply)
                    }
                    if !done.isEmpty { store.announce(r.reply, details: done) }
                    reply = r.reply
                    details = done
                    input = ""
                } else {
                    error = "没看懂教练的回复，再试一次：\n" + raw
                }
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }
}

/// Quick-pick chips that wrap onto several lines.
struct FlowChips: View {
    let items: [String]
    let pick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(items, id: \.self) { item in
                Button { pick(item) } label: {
                    Text(item).font(.subheadline)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Capsule().fill(Color(.secondarySystemBackground)))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
