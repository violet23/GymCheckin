import SwiftUI
import UIKit

/// Which text field has the keyboard. One value per field, so focus never jumps between fields.
enum FocusField: Hashable {
    case weight, feeling, food
    case set(String)
}

struct ContentView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("训练", systemImage: "figure.strengthtraining.traditional") }
            CalendarView()
                .tabItem { Label("日历", systemImage: "calendar") }
            GoalView()
                .tabItem { Label("目标", systemImage: "target") }
            ProfileView()
                .tabItem { Label("我的", systemImage: "person.crop.circle") }
        }
        .overlay(alignment: .bottom) { RestBar().padding(.bottom, 52) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            store.fillSchedule()
        }
    }
}

/// Today and tomorrow in detail; everything further out lives on the calendar.
struct TodayView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var timer: RestTimer
    @FocusState private var focus: FocusField?
    @State private var showTomorrow = false
    @State private var showSettings = false
    @State private var showAdjust = false
    @State private var showReview = false
    @State private var showAddMove = false
    @State private var confirmReset = false

    private var key: String { showTomorrow ? Store.tomorrow : Store.today }
    private var plan: DayPlan { store.plan(key) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Color.clear.frame(height: 0).id("top")
                    changeBanner
                    header
                    adjustButton
                    adjustBanner
                    if plan.kind == .rest && store.visible(key).isEmpty {
                        restCard
                    } else {
                        section(store.log(key).minMode ? "动作（最低版本）" : "动作")
                        ForEach(store.visible(key), id: \.id) { e in
                            ExerciseCard(e: e, day: key, focus: $focus)
                        }
                    }
                    Button { showAddMove = true } label: {
                        Label("加一个动作", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundColor(.coral)
                            .overlay(RoundedRectangle(cornerRadius: 14)
                                .stroke(Color.coral, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    }
                    .buttonStyle(.plain)
                    if !showTomorrow {
                        section("今天的记录")
                        recordCard
                        FoodSection(day: key, focus: $focus)
                        finishArea
                    }
                    resetButton
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 150)
            }
            .scrollDismissesKeyboard(.interactively)
            // the day switch stays at the top while scrolling
            .safeAreaInset(edge: .top, spacing: 0) {
                Picker("哪天", selection: $showTomorrow) {
                    Text("今天 · " + Store.label(Store.today)).tag(false)
                    Text("明天 · " + Store.label(Store.tomorrow)).tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .onChange(of: showTomorrow) { _, _ in
                withAnimation { proxy.scrollTo("top", anchor: .top) }
            }
            }
            .navigationTitle("GymCheckin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("设置")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { focus = nil }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsSheet() }
            .sheet(isPresented: $showAdjust) { AdjustSheet().environmentObject(store) }
            .sheet(isPresented: $showReview) { ReviewSheet().environmentObject(store) }
            .sheet(isPresented: $showAddMove) { AddMoveSheet(day: key).environmentObject(store) }
            .confirmationDialog("清空所有记录和日历调整，从今天重新开始？", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("清空", role: .destructive) { timer.stop(); store.reset() }
                Button("取消", role: .cancel) {}
            }
        }
    }

    // MARK: top

    @ViewBuilder private var changeBanner: some View {
        if let c = store.s.change, !c.seen {
            VStack(alignment: .leading, spacing: 8) {
                Label("教练调整了你的计划" + (c.time.isEmpty ? "" : "（\(c.time)）"), systemImage: "sparkles")
                    .font(.subheadline.weight(.semibold))
                ForEach(c.details, id: \.self) { Text("· " + $0).font(.footnote.weight(.semibold)) }
                if !c.summary.isEmpty { Text(c.summary).font(.footnote) }
                Text("不满意就点「调整计划」跟教练说，或者去日历改。")
                    .font(.caption).foregroundColor(.secondary)
                Button("知道了") { store.s.change?.seen = true }.font(.footnote.weight(.semibold))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.coral.opacity(0.14)))
        }
    }

    private var header: some View {
        let p = store.progress(key)
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(plan.title + (plan.time.isEmpty ? "" : " · \(plan.time)"))
                    .font(.system(size: 36, weight: .heavy, design: .rounded))
                if plan.kind == .strength, let w = plan.workout, let t = Plan.workouts[w] {
                    Text(t.sub).font(.subheadline).foregroundColor(.secondary)
                } else if !plan.note.isEmpty {
                    Text(plan.note).font(.subheadline).foregroundColor(.secondary)
                }
                if !plan.aiNote.isEmpty {
                    Label(plan.aiNote, systemImage: "sparkles").font(.caption).foregroundColor(.coral)
                }
                if let start = store.log(key).startedAt {
                    WorkoutClock(start: start, last: store.log(key).lastAt, finished: store.isDone(key))
                }
            }
            Spacer()
            if store.units(key) > 0 {
                ZStack {
                    Circle().stroke(Color(.systemGray5), lineWidth: 7)
                    Circle().trim(from: 0, to: p)
                        .stroke(Color.coral, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(Int(p * 100))%").font(.system(size: 17, weight: .bold, design: .rounded))
                }
                .frame(width: 72, height: 72)
                .animation(.easeOut, value: p)
            }
        }
        .padding(.top, 6)
    }

    private var minToggle: some View {
        let on = store.log(key).minMode
        return Button { store.update(key) { $0.minMode.toggle() } } label: {
            Text(on ? "最低版本：已开启" : "太忙？只做最低版本")
                .font(.subheadline)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundColor(on ? .white : .primary)
                .background(Capsule().fill(on ? Color.coral : Color(.secondarySystemBackground)))
        }
        .buttonStyle(.plain)
    }

    private var adjustButton: some View {
        Button { showAdjust = true } label: {
            Label("调整计划", systemImage: "sparkles")
                .font(.subheadline)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .foregroundColor(.primary)
                .background(Capsule().fill(Color(.secondarySystemBackground)))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var adjustBanner: some View {
        let note = store.log(key).adjust.note
        if !note.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("这天的动作已调整", systemImage: "sparkles").font(.subheadline.weight(.semibold))
                Text(note).font(.footnote)
                Button("撤销这些调整") { store.update(key) { $0.adjust = DayAdjust() } }
                    .font(.footnote.weight(.semibold))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color(.secondarySystemBackground)))
        }
    }

    private var restCard: some View {
        Card {
            Text("休息日").font(.headline)
            Text("散步 20–30 分钟，早点睡。想动一动的话，点上面的「调整计划」告诉教练。")
                .font(.subheadline).foregroundColor(.secondary)
        }
    }

    private func section(_ t: String) -> some View {
        Text(t).font(.subheadline.weight(.semibold)).foregroundColor(.secondary).padding(.top, 10)
    }

    // MARK: today's record

    private var recordCard: some View {
        Card {
            HStack(spacing: 8) {
                Text("体重")
                Spacer()
                DatePicker("称重时间", selection: weighTime, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                TextField("66.8", text: weightBinding)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                    .focused($focus, equals: .weight)
                Text("kg").foregroundColor(.secondary)
            }
            .frame(minHeight: 44)
            Divider()
            FeelingEditor(day: key, focus: $focus)
                .padding(.vertical, 6)
        }
    }

    @ViewBuilder private var finishArea: some View {
        let l = store.log(key)
        if !l.review.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("今天的总评", systemImage: "sparkles").font(.headline)
                ReviewText(text: l.review)
                Button { showReview = true } label: {
                    Label("重新生成总评", systemImage: "arrow.clockwise")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .foregroundColor(.white)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.coral))
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.coral.opacity(0.12)))
            .padding(.top, 10)
        } else {
            if !store.isDone(key) && store.units(key) > 0 {
                Button { store.update(key) { $0.done = true } } label: {
                    Text("训练到这里，记为完成")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundColor(.primary)
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(.systemGray4), lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .padding(.top, 10)
            }
            Button { showReview = true } label: {
                Label("结束今天 · 生成总评", systemImage: "sparkles")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundColor(Color(.systemBackground))
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.primary))
            }
            .buttonStyle(.plain)
            .padding(.top, 6)
            Text("教练会看今天的训练、体重、饮食和感受，需要的话直接调整后面的计划。")
                .font(.footnote).foregroundColor(.secondary)
        }
    }

    private var resetButton: some View {
        Button { confirmReset = true } label: {
            Text("清空记录，重新开始")
                .font(.footnote)
                .frame(maxWidth: .infinity, minHeight: 40)
                .foregroundColor(.secondary)
        }
        .buttonStyle(.plain)
        .padding(.top, 20)
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()

    /// When the weight was taken; defaults to now until set.
    private var weighTime: Binding<Date> {
        let day = key
        return Binding(get: {
            let t = store.log(day).kgTime
            guard let time = TodayView.timeFormatter.date(from: t) else { return Date() }
            let c = Calendar.current.dateComponents([.hour, .minute], from: time)
            return Calendar.current.date(bySettingHour: c.hour ?? 0, minute: c.minute ?? 0, second: 0, of: Date()) ?? Date()
        }, set: { d in
            store.update(day) { $0.kgTime = TodayView.timeFormatter.string(from: d) }
        })
    }

    private var weightBinding: Binding<String> {
        let day = key
        return Binding(get: { store.log(day).kg }, set: { v in
            store.update(day) { l in
                l.kg = v
                if l.kgTime.isEmpty && !v.isEmpty { l.kgTime = TodayView.timeFormatter.string(from: Date()) }
            }
        })
    }

    private func bind(_ kp: WritableKeyPath<DayLog, String>) -> Binding<String> {
        let day = key
        return Binding(get: { store.log(day)[keyPath: kp] },
                       set: { v in store.update(day) { $0[keyPath: kp] = v } })
    }
}

// MARK: - pieces

struct Card<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color(.secondarySystemBackground)))
    }
}

struct CheckRow: View {
    let text: String
    let on: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7).fill(on ? Color.green : Color.clear)
                    RoundedRectangle(cornerRadius: 7).stroke(on ? Color.green : Color(.systemGray3), lineWidth: 2)
                    if on {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundColor(.white)
                    }
                }
                .frame(width: 26, height: 26)
                Text(text).strikethrough(on).foregroundColor(on ? .secondary : .primary)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ExerciseCard: View {
    let e: Exercise
    let day: String
    var focus: FocusState<FocusField?>.Binding
    @EnvironmentObject var store: Store
    @EnvironmentObject var timer: RestTimer
    @State private var showAsk = false
    @State private var confirmRemove = false

    private var swappedFrom: String? {
        store.log(day).swaps.first(where: { $0.value.id == e.id })?.key
    }

    var body: some View {
        let fin = (0..<e.sets).allSatisfy { store.isSet(day, e, $0) }
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.cn).font(.headline)
                    Text(e.en).font(.subheadline).foregroundColor(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 12) {
                        if let url = e.demoURL {
                            Link("演示 ›", destination: url).font(.subheadline.weight(.semibold))
                        }
                        Button { confirmRemove = true } label: {
                            Image(systemName: "minus.circle").font(.system(size: 20)).foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("去掉这个动作")
                    }
                    Button { showAsk = true } label: {
                        Label("问教练", systemImage: "sparkles").font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.coral)
                }
            }
            if let orig = swappedFrom {
                HStack(spacing: 8) {
                    Text("今天替换了「\(Plan.ex[orig]?.cn ?? "原动作")」").font(.caption).foregroundColor(.secondary)
                    Button("换回") { store.update(day) { $0.swaps[orig] = nil } }.font(.caption.weight(.semibold))
                }
            }

            let figs = Figures.figures(for: e)
            if figs.count > 1 {
                // several moves (warm-ups, circuits, stretches): text first, then one figure per move
                Text(e.metaLine).font(.footnote)
                Text(e.tip).font(.footnote).foregroundColor(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(figs.indices, id: \.self) { n in
                            VStack(spacing: 4) {
                                FigureView(figure: figs[n].figure)
                                    .frame(width: 84, height: 84)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemBackground)))
                                Text(figs[n].label).font(.caption2).foregroundColor(.secondary).multilineTextAlignment(.center)
                            }
                        }
                    }
                }
                // how to do each move, in the same order as the figures
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(figs.indices, id: \.self) { n in
                        if !figs[n].how.isEmpty {
                            (Text(figs[n].label.components(separatedBy: "\n").first ?? "").font(.caption.weight(.semibold))
                             + Text("：" + figs[n].how).font(.caption))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    if let fig = figs.first?.figure {
                        FigureView(figure: fig)
                            .frame(width: 96, height: 96)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemBackground)))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(e.metaLine).font(.footnote)
                        Text(e.tip).font(.footnote).foregroundColor(.secondary)
                    }
                }
            }

            if e.sets > 1 || e.load {
                VStack(spacing: 8) {
                    ForEach(0..<e.sets, id: \.self) { n in
                        SetRow(e: e, day: day, n: n, focus: focus)
                    }
                }
            } else {
                singleSetControls
            }
            let times = store.log(day).timings[e.id] ?? []
            if !times.isEmpty {
                Label("计时记录：" + times.map(Store.clock).joined(separator: "、"), systemImage: "stopwatch")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(.secondary)
            }
        }
        .opacity(fin ? 0.6 : 1)
        .sheet(isPresented: $showAsk) { AskSheet(e: e, day: day).environmentObject(store) }
        .confirmationDialog("这天不做「\(e.cn)」？", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("去掉", role: .destructive) { store.removeExercise(day, e) }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只影响这一天。想加回来，点「撤销这些调整」或者「加一个动作」。")
        }
    }

    private var singleSetControls: some View {
        let on = store.isSet(day, e, 0)
        return HStack(spacing: 10) {
            Button { tap() } label: {
                Text(on ? "已完成 ✓" : "完成")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 18)
                    .frame(height: 48)
                    .foregroundColor(on ? .white : .primary)
                    .background(Capsule().fill(on ? Color.coral : Color(.systemBackground)))
                    .overlay(Capsule().stroke(on ? Color.coral : Color(.systemGray4), lineWidth: 2))
            }
            .buttonStyle(.plain)
            if let sec = e.timerSeconds {
                TimerButton(seconds: sec) {
                    timer.start(sec, e.cn, kind: .task, target: .init(day: day, exerciseID: e.id, set: 0))
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func tap() {
        store.toggleSet(day, e, 0)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
}

/// One row per set: tick, the weight used and the reps done (or a timer for timed holds).
struct SetRow: View {
    let e: Exercise
    let day: String
    let n: Int
    var focus: FocusState<FocusField?>.Binding
    @EnvironmentObject var store: Store
    @EnvironmentObject var timer: RestTimer

    var body: some View {
        let entry = store.entries(day, e)[n]
        HStack(spacing: 8) {
            Button { tap() } label: {
                Text(entry.done ? "✓" : "\(n + 1)")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .frame(width: 44, height: 44)
                    .foregroundColor(entry.done ? .white : .primary)
                    .background(Circle().fill(entry.done ? Color.coral : Color(.systemBackground)))
                    .overlay(Circle().stroke(entry.done ? Color.coral : Color(.systemGray4), lineWidth: 2))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(e.cn) 第 \(n + 1) 组")

            if e.isCircuit {
                Text("第 \(n + 1) 轮").font(.subheadline)
                    .foregroundColor(entry.done ? .secondary : .primary)
                Spacer(minLength: 4)
                Text("哑铃").font(.footnote).foregroundColor(.secondary)
                field(text: entry.weight, placeholder: store.s.weights[e.id] ?? "重量", width: 64, tag: "w") { v in
                    store.setEntry(day, e, n) { $0.weight = v }
                    if !v.isEmpty { store.s.weights[e.id] = v }
                }
                Text("lb").font(.footnote).foregroundColor(.secondary)
            } else if e.load {
                field(text: entry.weight, placeholder: store.s.weights[e.id] ?? "重量", width: 64, tag: "w") { v in
                    store.setEntry(day, e, n) { $0.weight = v }
                    if !v.isEmpty { store.s.weights[e.id] = v }
                }
                Text(e.weight.contains("档") ? "档" : "lb").font(.footnote).foregroundColor(.secondary)
                Text("×").foregroundColor(.secondary)
                field(text: entry.reps, placeholder: Store.defaultReps(e.reps).isEmpty ? "次" : Store.defaultReps(e.reps), width: 52, tag: "r") { v in
                    store.setEntry(day, e, n) { $0.reps = v }
                }
                Text("次").font(.footnote).foregroundColor(.secondary)
            } else if let sec = e.timerSeconds {
                TimerButton(seconds: sec) {
                    timer.start(sec, e.cn, kind: .task, target: .init(day: day, exerciseID: e.id, set: n))
                }
            } else {
                field(text: entry.reps, placeholder: Store.defaultReps(e.reps).isEmpty ? "次" : Store.defaultReps(e.reps), width: 52, tag: "r") { v in
                    store.setEntry(day, e, n) { $0.reps = v }
                }
                Text("次").font(.footnote).foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
    }

    private func field(text: String, placeholder: String, width: CGFloat, tag: String,
                       set: @escaping (String) -> Void) -> some View {
        TextField(placeholder, text: Binding(get: { text }, set: set))
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.center)
            .frame(width: width, height: 40)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(.systemBackground)))
            .focused(focus, equals: .set("\(e.id)-\(n)-\(tag)"))
    }

    private func tap() {
        let on = store.toggleSet(day, e, n)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if on && e.rest > 0 && n < e.sets - 1 && e.timerSeconds == nil {
            timer.start(e.rest, e.cn)
        }
    }
}

struct TimerButton: View {
    let seconds: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("开始 " + TimerButton.format(seconds), systemImage: "timer")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(height: 40)
                .foregroundColor(.coral)
                .overlay(Capsule().stroke(Color.coral, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    static func format(_ s: Int) -> String {
        s >= 60 ? "\(s / 60) 分钟" : "\(s) 秒"
    }
}

struct RestBar: View {
    @EnvironmentObject var timer: RestTimer
    @EnvironmentObject var store: Store

    var body: some View {
        if let end = timer.end {
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                let left = Int(ceil(end.timeIntervalSince(ctx.date)))
                let isTask = timer.kind == .task
                if left > -20 || isTask {
                    HStack(spacing: 12) {
                        // counts down from the suggested time, then keeps counting up past it
                        Text(left > 0 ? Store.clock(left) : (isTask ? "+" + Store.clock(-left) : "开始"))
                            .font(.system(size: 30, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(left > 0 ? "\(timer.label) · \(isTask ? "计时中" : "组间休息")"
                                      : (isTask ? "\(timer.label) · 建议时间到了" : "休息结束，做下一组"))
                            .font(.footnote).opacity(0.85)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        Button(isTask ? "停止" : "跳过") { isTask ? stopTask() : timer.stop() }
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 16)
                            .frame(height: 44)
                            .overlay(Capsule().stroke(Color.white.opacity(0.7), lineWidth: 1.5))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 20)
                        .fill(left > 0 ? Color.black.opacity(0.88) : Color.coral))
                    .padding(.horizontal, 12).padding(.bottom, 8)
                }
            }
        }
    }

    /// Stops a timed move and keeps how long it actually took as a note on that exercise.
    private func stopTask() {
        if let t = timer.target, let start = timer.started {
            store.addTiming(t.day, t.exerciseID, seconds: Int(Date().timeIntervalSince(start)))
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
        timer.stop()
    }
}

/// Today's feeling: typed into a draft and written to the log only when saved.
struct FeelingEditor: View {
    let day: String
    var focus: FocusState<FocusField?>.Binding
    @EnvironmentObject var store: Store
    @State private var draft = ""

    private var saved: String { store.log(day).feeling }
    private var dirty: Bool { draft != saved }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("今天的感受")
            TextField("比如：腿有点酸，推举最后两下很吃力，睡得不好", text: $draft, axis: .vertical)
                .lineLimit(2...6)
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color(.systemBackground)))
                .focused(focus, equals: .feeling)
            HStack {
                if dirty {
                    Text("还没保存").font(.caption).foregroundColor(.coral)
                } else if !saved.isEmpty {
                    Text("✓ 已保存").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button {
                    store.update(day) { $0.feeling = draft.trimmingCharacters(in: .whitespacesAndNewlines) }
                    draft = store.log(day).feeling
                    focus.wrappedValue = nil
                } label: {
                    Text("保存")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .frame(height: 36)
                        .foregroundColor(.white)
                        .background(Capsule().fill(dirty ? Color.coral : Color(.systemGray3)))
                }
                .buttonStyle(.plain)
                .disabled(!dirty)
            }
        }
        .onAppear { draft = saved }
        .onChange(of: day) { _, _ in draft = saved }
    }
}

/// Shows a review with its 【heading】 lines set apart, and the score line large.
struct ReviewText: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(text.components(separatedBy: "\n").enumerated()), id: \.offset) { item in
                let line = item.element.trimmingCharacters(in: .whitespaces)
                if line.isEmpty {
                    EmptyView()
                } else if line.hasPrefix("今日评分") {
                    Text(line).font(.title3.weight(.bold))
                } else if line.contains("【") && line.contains("】") && line.count <= 16 {
                    Text(line).font(.headline).padding(.top, 6)
                } else {
                    Text(line).font(.subheadline)
                }
            }
        }
        .textSelection(.enabled)
    }
}

/// "21:05 开始 · 已经练了 35 分钟", or the start and end once the day is done.
struct WorkoutClock: View {
    let start: Date
    let last: Date?
    let finished: Bool

    private static let f: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            let end = finished ? (last ?? start) : ctx.date
            let minutes = max(0, Int(end.timeIntervalSince(start) / 60))
            Label(finished
                  ? "\(WorkoutClock.f.string(from: start))–\(WorkoutClock.f.string(from: last ?? start))，共 \(minutes) 分钟"
                  : "\(WorkoutClock.f.string(from: start)) 开始 · 已经练了 \(minutes) 分钟",
                  systemImage: "stopwatch")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)
        }
    }
}
