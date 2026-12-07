import SwiftUI
import UIKit

// MARK: - Add a move by hand: from the library, or your own

struct AddMoveSheet: View {
    let day: String
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var mode = 0                 // 0 = library, 1 = custom
    @State private var search = ""
    @State private var added: [String] = []

    // custom move
    @State private var name = ""
    @State private var timed = false
    @State private var sets = 3
    @State private var reps = "10"
    @State private var minutes = 10
    @State private var weight = ""
    @State private var rest = 60

    /// Library moves grouped for browsing.
    private var groups: [(String, [Exercise])] {
        let all = Plan.ex.values.filter {
            search.isEmpty || $0.cn.contains(search) || $0.en.lowercased().contains(search.lowercased())
        }
        func pick(_ ids: [String]) -> [Exercise] { ids.compactMap { id in all.first { $0.id == id } } }
        return [
            ("力量", pick(["goblet", "bench", "lunge", "press", "rdl", "hip", "pulldown", "row", "face"])),
            ("核心", pick(["plank", "side", "bug"])),
            ("有氧", pick(["cardio5", "incline20", "incline25", "incline30", "circuit", "tennis", "climb"])),
            ("热身和拉伸", pick(["warmA", "warmB", "stretchA", "stretchB", "stretchF", "stretch10", "stretch15"]))
        ].filter { !$0.1.isEmpty }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("方式", selection: $mode) {
                    Text("从动作库选").tag(0)
                    Text("自己写一个").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(16)
                if mode == 0 { library } else { custom }
            }
            .navigationTitle("加动作 · " + Store.label(day))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
    }

    private var library: some View {
        List {
            ForEach(groups.indices, id: \.self) { i in
                Section(groups[i].0) {
                    ForEach(groups[i].1, id: \.id) { e in
                        Button { addFromLibrary(e) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.cn).foregroundColor(.primary)
                                    Text(e.metaLine).font(.caption).foregroundColor(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: added.contains(e.id) ? "checkmark.circle.fill" : "plus.circle")
                                    .foregroundColor(.coral)
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $search, prompt: "搜动作，比如 深蹲 / plank")
    }

    private var custom: some View {
        Form {
            Section {
                TextField("动作名称，例如：哑铃侧平举", text: $name)
                Picker("怎么算", selection: $timed) {
                    Text("按次数").tag(false)
                    Text("按时间").tag(true)
                }
                .pickerStyle(.segmented)
                Stepper("组数：\(sets)", value: $sets, in: 1...10)
                if timed {
                    Stepper("每组时长：\(minutes) 分钟", value: $minutes, in: 1...180)
                } else {
                    HStack {
                        Text("每组次数")
                        Spacer()
                        TextField("10", text: $reps).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation)
                    }
                    HStack {
                        Text("重量")
                        Spacer()
                        TextField("例如 每只 10 lb，或留空", text: $weight).multilineTextAlignment(.trailing)
                    }
                    Stepper("组间休息：\(rest) 秒", value: $rest, in: 0...240, step: 15)
                }
            }
            Section {
                Button { addCustom() } label: {
                    Text("加到这天")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundColor(.white)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.coral))
                }
                .buttonStyle(.plain)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
            }
        }
    }

    private func addFromLibrary(_ base: Exercise) {
        var e = base
        e.id = "add-\(Int(Date().timeIntervalSince1970))-\(added.count)|\(base.id)"
        e.seconds = base.timerSeconds
        store.addExercise(day, e)
        added.append(base.id)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func addCustom() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        let w = weight.trimmingCharacters(in: .whitespaces)
        let e = Exercise(id: "add-\(Int(Date().timeIntervalSince1970))-custom", cn: n, en: "", eq: "—",
                         sets: sets, reps: timed ? "\(minutes) 分钟" : (reps.isEmpty ? "10" : reps),
                         rest: timed ? 0 : rest, weight: timed ? "—" : (w.isEmpty ? "自重" : w),
                         load: !timed && (w.contains("lb") || w.contains("磅") || w.contains("档")),
                         core: true, tip: "", query: n, seconds: timed ? minutes * 60 : nil)
        store.addExercise(day, e)
        dismiss()
    }
}
