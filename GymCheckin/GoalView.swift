import SwiftUI
import Charts

// MARK: - What the plan is for, how far along it is, and when it should be done

struct GoalView: View {
    @EnvironmentObject var store: Store
    @State private var editGoal = false

    private var g: Goal { store.s.goal }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    heroCard
                    etaCard
                    chartCard
                }
                .padding(16)
                .padding(.bottom, 120)
            }
            .navigationTitle("目标")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("修改目标") { editGoal = true } }
            }
            .sheet(isPresented: $editGoal) { GoalEditSheet().environmentObject(store) }
        }
    }

    private func kg(_ v: Double) -> String { String(format: "%.1f", v) }

    private var dayNumber: Int {
        let days = Calendar.current.dateComponents([.day], from: Store.date(g.startDate),
                                                   to: Store.date(Store.today)).day ?? 0
        return max(days + 1, 1)
    }

    /// Goal, where you are, progress and the daily food target, all in one place.
    private var heroCard: some View {
        let total = g.startWeight - g.targetWeight
        let now = store.currentWeight
        let done = now.map { g.startWeight - $0 } ?? 0
        let fraction = total > 0 ? min(max(done / total, 0), 1) : 0
        return Card {
            HStack(alignment: .firstTextBaseline) {
                Text(g.kind).font(.system(size: 30, weight: .heavy, design: .rounded))
                Spacer()
                Text("第 \(dayNumber) 天").font(.subheadline).foregroundColor(.secondary)
            }
            HStack {
                stat("开始", kg(g.startWeight))
                stat("现在", now.map(kg) ?? "—", highlight: true)
                stat("目标", kg(g.targetWeight))
            }
            ProgressView(value: fraction).tint(.coral)
            Text(now == nil ? "记一次体重就能看到进度"
                 : (done >= 0 ? "已减 \(kg(done)) kg · 还差 \(kg(max(total - done, 0))) kg · \(Int(fraction * 100))%"
                              : "比开始重了 \(kg(-done)) kg"))
                .font(.footnote).foregroundColor(.secondary)
            Divider()
            HStack {
                Text("每天吃").font(.subheadline).foregroundColor(.secondary)
                Spacer()
                Text("约 \(store.kcalTarget) kcal · 蛋白质 \(g.proteinTarget) g").font(.subheadline.weight(.semibold))
            }
        }
    }

    private func stat(_ label: String, _ value: String, highlight: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.caption).foregroundColor(.secondary)
            Text(value).font(.system(size: highlight ? 26 : 20, weight: .bold, design: .rounded))
                .foregroundColor(highlight ? .coral : .primary)
            Text("kg").font(.caption2).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var chartCard: some View {
        let points = store.weighIns
        if points.count >= 2 {
            let lo = min(points.map { $0.kg }.min() ?? g.targetWeight, g.targetWeight) - 0.5
            let hi = max(points.map { $0.kg }.max() ?? g.startWeight, g.startWeight) + 0.5
            Card {
                Chart {
                    ForEach(points) { pt in
                        LineMark(x: .value("日期", Store.date(pt.key)), y: .value("体重", pt.kg))
                            .foregroundStyle(Color.coral)
                        PointMark(x: .value("日期", Store.date(pt.key)), y: .value("体重", pt.kg))
                            .foregroundStyle(Color.coral)
                    }
                    RuleMark(y: .value("目标", g.targetWeight))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(Color.secondary)
                }
                .chartYScale(domain: lo...hi)
                .frame(height: 170)
            }
        }
    }

    private var etaCard: some View {
        Card {
            if !g.eta.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text("预计").font(.subheadline).foregroundColor(.secondary)
                    Text(Store.fullDate(g.eta)).font(.system(size: 24, weight: .bold, design: .rounded))
                    Text("达成").font(.subheadline).foregroundColor(.secondary)
                }
                if !g.etaReason.isEmpty { Text(g.etaReason).font(.footnote) }
            } else {
                Text("预计完成日期：做完今天的总评后出现").font(.subheadline).foregroundColor(.secondary)
            }
            if let line = trendLine {
                Text(line).font(.caption).foregroundColor(.secondary)
            }
        }
    }

    private var trendLine: String? {
        guard let rate = store.weeklyTrend else { return nil }
        let r = String(format: "%+.2f", rate)
        if let finish = store.trendFinish { return "按最近趋势（每周 \(r) kg）：\(Store.fullDate(finish))" }
        return "按最近趋势（每周 \(r) kg）：照这样达不到目标"
    }


}

// MARK: - Editing

struct GoalEditSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var kind = "减脂"
    @State private var start = ""
    @State private var target = ""
    @State private var startDate = Date()
    @State private var kcal = ""
    @State private var protein = "100"

    private let kinds = ["减脂", "减重", "增肌", "保持体重"]

    var body: some View {
        NavigationStack {
            Form {
                Picker("目标", selection: $kind) {
                    ForEach(kinds, id: \.self) { Text($0).tag($0) }
                }
                HStack {
                    Text("开始体重")
                    Spacer()
                    TextField("67.0", text: $start).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    Text("kg").foregroundColor(.secondary)
                }
                HStack {
                    Text("目标体重")
                    Spacer()
                    TextField("60.0", text: $target).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    Text("kg").foregroundColor(.secondary)
                }
                DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                Section {
                    HStack {
                        Text("热量目标"); Spacer()
                        TextField("自动", text: $kcal).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        Text("kcal").foregroundColor(.secondary)
                    }
                    HStack {
                        Text("蛋白质目标"); Spacer()
                        TextField("100", text: $protein).keyboardType(.numberPad).multilineTextAlignment(.trailing)
                        Text("g").foregroundColor(.secondary)
                    }
                } header: { Text("每日饮食目标") } footer: { Text("热量目标留空就自动计算。") }
            }
            .navigationTitle("修改目标")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("保存") { save() } }
            }
            .onAppear {
                let g = store.s.goal
                kind = g.kind
                start = String(format: "%.1f", g.startWeight)
                target = String(format: "%.1f", g.targetWeight)
                startDate = Store.date(g.startDate)
                kcal = g.kcalOverride.map(String.init) ?? ""
                protein = String(g.proteinTarget)
            }
        }
    }

    private func save() {
        var g = store.s.goal
        g.kind = kind
        if let v = Double(start.replacingOccurrences(of: ",", with: ".")) { g.startWeight = v }
        if let v = Double(target.replacingOccurrences(of: ",", with: ".")) { g.targetWeight = v }
        g.startDate = Store.key(startDate)
        g.kcalOverride = Int(kcal)
        if let p = Int(protein) { g.proteinTarget = p }
        store.s.goal = g
        dismiss()
    }
}

struct MemoryEditSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .padding(12)
                .navigationTitle("教练对你的了解")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") { store.s.memory = text; dismiss() }
                    }
                }
                .onAppear { text = store.s.memory }
        }
    }
}
