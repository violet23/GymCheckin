import SwiftUI

// MARK: - Personal profile: who you are, kept apart from the goal

struct ProfileView: View {
    @EnvironmentObject var store: Store
    @State private var editMemory = false
    @State private var refining = false
    @State private var refineError: String?

    private var p: Binding<Profile> { $store.s.profile }

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    Picker("性别", selection: p.sex) {
                        Text("女").tag("女")
                        Text("男").tag("男")
                    }
                    Stepper(value: p.birthYear, in: 1950...2012) {
                        LabeledContent("出生年份", value: "\(store.s.profile.birthYear) 年")
                    }
                    Stepper(value: p.birthMonth, in: 1...12) {
                        LabeledContent("出生月份", value: "\(store.s.profile.birthMonth) 月")
                    }
                    LabeledContent("年龄", value: "\(store.s.profile.age) 岁")
                    Stepper(value: p.heightCm, in: 130...210, step: 1) {
                        LabeledContent("身高", value: String(format: "%.0f cm", store.s.profile.heightCm))
                    }
                    Picker("日常活动（不算训练）", selection: p.activity) {
                        ForEach(["坐办公室为主", "偶尔走动", "走得很多"], id: \.self) { Text($0).tag($0) }
                    }
                }

                Section {
                    LabeledContent("当前体重", value: store.currentWeight.map { String(format: "%.1f kg", $0) } ?? "还没记录")
                    LabeledContent("基础代谢", value: "约 \(store.bmr) kcal")
                    LabeledContent("每天大约消耗", value: "约 \(store.dailyBurn) kcal")
                } header: {
                    Text("算出来的")
                } footer: {
                    Text("按 Mifflin–St Jeor 公式和你的日常活动估算，含每周 3–4 次训练。只是估算，按实际体重变化来校准。")
                }

                Section {
                    TextField("比如：做过一些力量训练；左膝偶尔不舒服；生理期前后容易累", text: p.background, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("运动背景和身体情况")
                } footer: {
                    Text("教练每次回答都会参考这里。")
                }

                Section {
                    Text(store.s.memory).font(.subheadline).textSelection(.enabled)
                    Button(refining ? "教练在精炼…" : "让教练精炼一下") { refine() }
                        .disabled(refining)
                    if let refineError { Text(refineError).font(.footnote).foregroundColor(.red) }
                    Button("自己修改") { editMemory = true }
                } header: {
                    Text("教练对你的了解")
                } footer: {
                    Text("每天总评后教练会更新：身体特点、容易偷懒的地方、什么能让你坚持。说得不对就改掉。")
                }
            }
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .sheet(isPresented: $editMemory) { MemoryEditSheet().environmentObject(store) }
        }
    }

    private func refine() {
        refining = true
        refineError = nil
        let current = store.s.memory
        Task {
            do {
                let out = try await Claude.send(system: Coach.memorySystem,
                                                turns: [ChatTurn(role: "user", content: current)], maxTokens: 1500)
                let text = out.trimmingCharacters(in: .whitespacesAndNewlines)
                if !text.isEmpty { store.s.memory = text }
            } catch {
                refineError = error.localizedDescription
            }
            refining = false
        }
    }
}
