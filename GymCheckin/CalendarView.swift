import SwiftUI

struct DayKey: Identifiable {
    let id: String
}

// MARK: - Month calendar: what each day is for (training / tennis / climbing / rest)

struct CalendarView: View {
    @EnvironmentObject var store: Store
    @State private var month = CalendarView.startOfMonth(Date())
    @State private var selected: DayKey?
    @State private var showSchedule = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    private let weekdays = ["一", "二", "三", "四", "五", "六", "日"]

    static func startOfMonth(_ d: Date) -> Date {
        Calendar.current.date(from: Calendar.current.dateComponents([.year, .month], from: d)) ?? d
    }

    /// Day keys for the grid, Monday first; nil fills the blanks before the 1st.
    private var cells: [String?] {
        let cal = Calendar.current
        let weekday = cal.component(.weekday, from: month)            // 1 = Sunday
        let lead = (weekday + 5) % 7                                    // blanks before the 1st, Monday first
        let count = cal.range(of: .day, in: .month, for: month)?.count ?? 30
        var out: [String?] = Array(repeating: nil, count: lead)
        for d in 0..<count {
            out.append(Store.key(cal.date(byAdding: .day, value: d, to: month)!))
        }
        return out
    }

    private var monthTitle: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f.string(from: month)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                        Spacer()
                        Text(monthTitle).font(.title3.weight(.bold))
                        Spacer()
                        Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    }
                    LazyVGrid(columns: columns, spacing: 4) {
                        ForEach(weekdays, id: \.self) { w in
                            Text(w).font(.caption).foregroundColor(.secondary).frame(maxWidth: .infinity)
                        }
                        ForEach(cells.indices, id: \.self) { n in
                            if let k = cells[n], k < store.s.goal.startDate {
                                // before the plan started: just the date, nothing to show
                                Text("\(Calendar.current.component(.day, from: Store.date(k)))")
                                    .font(.system(size: 15, weight: .medium, design: .rounded))
                                    .foregroundColor(Color(.systemGray3))
                                    .frame(maxWidth: .infinity, minHeight: 58, alignment: .top)
                                    .padding(.top, 2)
                            } else if let k = cells[n] {
                                DayCell(key: k).onTapGesture { selected = DayKey(id: k) }
                            } else {
                                Color.clear.frame(height: 58)
                            }
                        }
                    }
                    legend
                    Button { showSchedule = true } label: {
                        Label("调整计划", systemImage: "sparkles")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .foregroundColor(.white)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.coral))
                    }
                    .buttonStyle(.plain)
                    Text("比如“这周四网球取消了”“周六要出门”“最近太累，多休息一天”。教练会直接改日历，并在训练页告诉你改了什么。点某一天也可以手动改。")
                        .font(.footnote).foregroundColor(.secondary)
                }
                .padding(16)
                .padding(.bottom, 120)
            }
            .navigationTitle("日历")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selected) { d in DayDetailSheet(key: d.id).environmentObject(store) }
            .sheet(isPresented: $showSchedule) { AdjustSheet().environmentObject(store) }
            .onAppear { store.fillSchedule() }
        }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            ForEach(DayKind.allCases) { k in
                HStack(spacing: 4) {
                    Circle().fill(k.color).frame(width: 9, height: 9)
                    Text(k.title).font(.caption)
                }
            }
        }
    }

    private func shift(_ n: Int) {
        if let m = Calendar.current.date(byAdding: .month, value: n, to: month) { month = m }
    }
}

struct DayCell: View {
    let key: String
    @EnvironmentObject var store: Store

    var body: some View {
        let p = store.plan(key)
        let isToday = key == Store.today
        let isPast = key < Store.today
        let done = isPast || isToday ? store.isDone(key) : false
        let day = Calendar.current.component(.day, from: Store.date(key))
        VStack(spacing: 3) {
            Text("\(day)")
                .font(.system(size: 15, weight: isToday ? .heavy : .medium, design: .rounded))
                .foregroundColor(isToday ? .coral : .primary)
            Text(p.kind == .strength ? (p.workout ?? "力量") : p.kind.title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(p.kind == .rest ? .secondary : .white)
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(Capsule().fill(p.kind.color))
            Image(systemName: done ? "checkmark" : (p.aiNote.isEmpty ? "circle.fill" : "sparkles"))
                .font(.system(size: 8, weight: .bold))
                .foregroundColor(done ? .green : (p.aiNote.isEmpty ? .clear : .coral))
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(RoundedRectangle(cornerRadius: 10)
            .stroke(isToday ? Color.coral : Color.clear, lineWidth: 2))
        .opacity(isPast && !isToday ? 0.55 : 1)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(Store.label(key))，\(p.title)\(done ? "，已完成" : "")")
    }
}

// MARK: - One day: past summary, or change what a future day is for

struct DayDetailSheet: View {
    let key: String
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let p = store.plan(key)
        let l = store.log(key)
        let isPast = key < Store.today
        NavigationStack {
            Form {
                Section {
                    LabeledContent("安排", value: p.title + (p.time.isEmpty ? "" : " · \(p.time)"))
                    if !p.note.isEmpty { Text(p.note).font(.footnote) }
                    if !p.aiNote.isEmpty {
                        Label(p.aiNote, systemImage: "sparkles").font(.footnote).foregroundColor(.coral)
                    }
                    if key == Store.today || key == Store.tomorrow {
                        Text("具体动作在「训练」页查看和调整。").font(.footnote).foregroundColor(.secondary)
                    }
                }

                if isPast || key == Store.today {
                    Section("记录") {
                        if store.units(key) > 0 {
                            LabeledContent("完成度", value: "\(Int(store.progress(key) * 100))%")
                        }
                        if !l.kg.isEmpty { LabeledContent("体重", value: "\(l.kg) kg") }
                        if !l.food.isEmpty {
                            LabeledContent("饮食", value: "约 \(l.kcal) kcal · 蛋白质 \(l.proteinGrams) g")
                        }
                        if !l.feeling.isEmpty { Text("感受：" + l.feeling).font(.footnote) }
                        if l.kg.isEmpty && l.food.isEmpty && l.feeling.isEmpty && store.units(key) == 0 {
                            Text("没有记录").foregroundColor(.secondary)
                        }
                    }
                    if !l.review.isEmpty {
                        Section("总评") { Text(l.review).font(.footnote).textSelection(.enabled) }
                    }
                }

                if !isPast {
                    Section {
                        Picker("这天做什么", selection: kindBinding) {
                            ForEach(DayKind.allCases) { Text($0.title).tag($0) }
                        }
                        if p.kind == .strength {
                            Picker("力量训练", selection: workoutBinding) {
                                Text("A · 下肢 + 推").tag("A")
                                Text("B · 后链 + 拉").tag("B")
                                Text("C · 坡度走 + 循环").tag("C")
                            }
                        }
                    } header: {
                        Text("手动修改")
                    } footer: {
                        Text("想让教练帮你安排，就回到日历点「调整计划」。")
                    }
                }
            }
            .navigationTitle(Store.label(key))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }

    private var kindBinding: Binding<DayKind> {
        Binding(get: { store.plan(key).kind }, set: { k in
            var p = store.plan(key)
            p.kind = k
            p.workout = k == .strength ? (p.workout ?? "A") : nil
            p.time = k == .tennis ? (p.time.isEmpty ? "8:30" : p.time) : ""
            p.aiNote = ""
            store.s.plans[key] = p
        })
    }

    private var workoutBinding: Binding<String> {
        Binding(get: { store.plan(key).workout ?? "A" }, set: { w in
            var p = store.plan(key)
            p.workout = w
            store.s.plans[key] = p
        })
    }
}

// MARK: - Tell the coach about a schedule change; it updates the calendar directly

struct ScheduleSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var busy = false
    @State private var error: String?
    @State private var reply: String?

    private let quick = ["这周四网球取消了", "这周六要出门一天", "最近太累了，多安排一天休息", "这周末想去攀岩"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("说说接下来的安排有什么变化，教练会直接改日历。")
                        .font(.subheadline).foregroundColor(.secondary)
                    TextField("例如：下周二网球改到周三早上", text: $input, axis: .vertical)
                        .lineLimit(2...5)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemBackground)))
                    FlowChips(items: quick) { input = $0 }
                    Button { ask() } label: {
                        Text(busy ? "教练在排…" : "让教练调整")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .foregroundColor(.white)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.coral))
                    }
                    .buttonStyle(.plain)
                    .disabled(busy || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if let error { Text(error).font(.footnote).foregroundColor(.red) }
                    if let reply {
                        Label(reply, systemImage: "sparkles")
                            .font(.subheadline)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.coral.opacity(0.14)))
                    }
                }
                .padding(16)
            }
            .navigationTitle("调整安排")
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
        let system = Coach.scheduleSystem(store)
        Task {
            do {
                let raw = try await Claude.send(system: system, turns: [ChatTurn(role: "user", content: text)])
                if let r = Claude.decodeJSON(ScheduleReply.self, from: raw) {
                    let details = store.applySchedule(r.schedule ?? [], reason: r.reply)
                    if !details.isEmpty { store.announce(r.reply, details: details) }
                    reply = details.isEmpty ? r.reply + "（日历没有变动）"
                                            : r.reply + "\n" + details.joined(separator: "\n")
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
