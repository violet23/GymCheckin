import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var timer: RestTimer
    @FocusState private var focused: Bool
    @State private var confirmReset = false

    private var i: Int { store.s.cur }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        header.id("top")
                        dayStrip(proxy)
                        minToggle
                        section("出门前确认")
                        preCard
                        if Plan.days[i] != "K" { someoneCard }
                        section(store.log(i).minMode ? "今天的动作（最低版本）" : "今天的动作")
                        ForEach(store.visible(i), id: \.id) { e in
                            ExerciseCard(e: e, day: i, focused: $focused)
                        }
                        section("今天的记录")
                        logCard
                        finishArea
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 110)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("晨练打卡")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { focused = false }
                }
            }
            .overlay(alignment: .bottom) { RestBar() }
            .confirmationDialog("清空所有打卡记录，从第 1 天重新开始？体重和重量记录也会清空。",
                                isPresented: $confirmReset, titleVisibility: .visible) {
                Button("清空", role: .destructive) { timer.stop(); store.reset() }
                Button("取消", role: .cancel) {}
            }
        }
    }

    // MARK: header

    private var header: some View {
        let w = Plan.workout(for: i)
        let u = store.units(i), d = store.doneUnits(i)
        let p = store.isDone(i) ? 1.0 : (u > 0 ? Double(d) / Double(u) : 0)
        return HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 4) {
                Text("第 \(i + 1) 天").font(.system(size: 44, weight: .heavy, design: .rounded))
                (Text(w.name).font(.headline) + Text(" · \(w.sub)").font(.subheadline).foregroundColor(.secondary))
            }
            Spacer()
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
        .padding(.top, 8)
    }

    private func dayStrip(_ proxy: ScrollViewProxy) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(0..<Plan.days.count, id: \.self) { k in
                    let cur = k == i
                    let done = store.isDone(k)
                    Button {
                        store.s.cur = k
                        withAnimation { proxy.scrollTo("top", anchor: .top) }
                    } label: {
                        VStack(spacing: 2) {
                            Text(done ? "✓" : "\(k + 1)").font(.system(size: 22, weight: .bold, design: .rounded))
                            Text(Plan.short(k)).font(.caption2)
                        }
                        .frame(width: 58, height: 58)
                        .foregroundColor(cur ? Color(.systemBackground) : .primary)
                        .background(RoundedRectangle(cornerRadius: 14)
                            .fill(cur ? Color.primary : (done ? Color.coral.opacity(0.18) : Color.clear)))
                        .overlay(RoundedRectangle(cornerRadius: 14)
                            .stroke(Color(.systemGray4), lineWidth: (cur || done) ? 0 : 1.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder private var minToggle: some View {
        if ["A", "B", "C"].contains(Plan.days[i]) {
            let on = store.log(i).minMode
            Button { store.update(i) { $0.minMode.toggle() } } label: {
                Text(on ? "最低版本：已开启" : "今天太忙？只做最低版本")
                    .font(.subheadline)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .foregroundColor(on ? .white : .primary)
                    .background(Capsule().fill(on ? Color.coral : Color(.secondarySystemBackground)))
            }
            .buttonStyle(.plain)
        }
    }

    private func section(_ t: String) -> some View {
        Text(t).font(.subheadline.weight(.semibold)).foregroundColor(.secondary).padding(.top, 10)
    }

    // MARK: cards

    private var preCard: some View {
        let pre = Plan.days[i] == "K" ? Plan.preClimb : Plan.pre
        return Card {
            ForEach(pre.indices, id: \.self) { k in
                let on = store.log(i).pre[String(k)] ?? false
                CheckRow(text: pre[k], on: on) { store.update(i) { $0.pre[String(k)] = !on } }
                if k < pre.count - 1 { Divider() }
            }
        }
    }

    private var someoneCard: some View {
        DisclosureGroup {
            Text("继续做完这一组 → 照常看计时休息 → 做下一组。不用看对方，不用调整动作。要用旁边的器械，点个头就行。")
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 6)
        } label: {
            Text("有人进来时怎么做").font(.headline).foregroundColor(.primary)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.coral.opacity(0.14)))
    }

    private var logCard: some View {
        Card {
            HStack {
                Text("早上体重（kg）")
                Spacer()
                TextField("例如 66.8", text: bind(\.kg))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 120)
                    .focused($focused)
            }
            .frame(minHeight: 44)
            Divider()
            CheckRow(text: "蛋白质够了（约 100 g，每餐一掌心）", on: store.log(i).protein) {
                store.update(i) { $0.protein.toggle() }
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                Text("今天的小胜利")
                TextField("有人进来，我做完了这组", text: bind(\.win)).focused($focused)
            }
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder private var finishArea: some View {
        if store.isDone(i) {
            Text(i < 7 ? "第 \(i + 1) 天完成。明天见。"
                       : "第一周完成了。从下周起：周一 A、周二 C、周三 B、周五攀岩、周末网球。")
                .font(.headline)
                .foregroundColor(.white)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 18).fill(Color.green))
                .padding(.top, 10)
        } else {
            Button { store.update(i) { $0.done = true } } label: {
                Text("今天就到这里，记为完成")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundColor(Color(.systemBackground))
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.primary))
            }
            .buttonStyle(.plain)
            .padding(.top, 14)
            Text("最低版本也算完成。原则只有一条：不连续错过两天。")
                .font(.footnote).foregroundColor(.secondary)
        }
        Button { confirmReset = true } label: {
            Text("清空记录，重新开始")
                .font(.subheadline)
                .frame(maxWidth: .infinity, minHeight: 46)
                .foregroundColor(.secondary)
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(.systemGray4), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .padding(.top, 14)
    }

    private func bind(_ kp: WritableKeyPath<DayLog, String>) -> Binding<String> {
        let day = i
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
    let day: Int
    var focused: FocusState<Bool>.Binding
    @EnvironmentObject var store: Store
    @EnvironmentObject var timer: RestTimer

    var body: some View {
        let fin = (0..<e.sets).allSatisfy { store.isSet(day, e, $0) }
        Card {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.cn).font(.headline)
                    Text(e.en).font(.subheadline).foregroundColor(.secondary)
                }
                Spacer()
                if let url = e.demoURL {
                    Link("演示 ›", destination: url).font(.subheadline.weight(.semibold))
                }
            }
            HStack(alignment: .top, spacing: 12) {
                if let fig = Figures.figure(for: e.id) {
                    FigureView(figure: fig)
                        .frame(width: 96, height: 96)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemBackground)))
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(e.metaLine).font(.footnote)
                    Text(e.tip).font(.footnote).foregroundColor(.secondary)
                }
            }
            HStack(spacing: 10) {
                if e.sets > 1 {
                    ForEach(0..<e.sets, id: \.self) { n in
                        let on = store.isSet(day, e, n)
                        Button { tap(n) } label: {
                            Text("\(n + 1)")
                                .font(.system(size: 20, weight: .bold, design: .rounded))
                                .frame(width: 48, height: 48)
                                .foregroundColor(on ? .white : .primary)
                                .background(Circle().fill(on ? Color.coral : Color(.systemBackground)))
                                .overlay(Circle().stroke(on ? Color.coral : Color(.systemGray4), lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(e.cn) 第 \(n + 1) 组")
                    }
                } else {
                    let on = store.isSet(day, e, 0)
                    Button { tap(0) } label: {
                        Text(on ? "已完成 ✓" : "完成")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 18)
                            .frame(height: 48)
                            .foregroundColor(on ? .white : .primary)
                            .background(Capsule().fill(on ? Color.coral : Color(.systemBackground)))
                            .overlay(Capsule().stroke(on ? Color.coral : Color(.systemGray4), lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
                if e.load {
                    HStack(spacing: 6) {
                        Text(e.weight.contains("档") ? "档位" : "lb").font(.footnote).foregroundColor(.secondary)
                        TextField("—", text: Binding(get: { store.s.weights[e.id] ?? "" },
                                                     set: { store.s.weights[e.id] = $0 }))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 64, height: 44)
                            .background(RoundedRectangle(cornerRadius: 12).fill(Color(.systemBackground)))
                            .focused(focused)
                    }
                }
            }
        }
        .opacity(fin ? 0.6 : 1)
    }

    private func tap(_ n: Int) {
        let on = store.toggleSet(day, e, n)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        if on && e.rest > 0 { timer.start(e.rest, e.cn) }
    }
}

struct RestBar: View {
    @EnvironmentObject var timer: RestTimer

    var body: some View {
        if let end = timer.end {
            TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
                let left = Int(ceil(end.timeIntervalSince(ctx.date)))
                if left > -20 {
                    HStack(spacing: 14) {
                        Text(left > 0 ? String(format: "%d:%02d", left / 60, left % 60) : "开始")
                            .font(.system(size: 38, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .frame(minWidth: 84, alignment: .leading)
                        Text(left > 0 ? "\(timer.label) · 组间休息" : "休息结束，做下一组")
                            .font(.footnote).opacity(0.85)
                        Spacer()
                        Button("跳过") { timer.stop() }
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
}
