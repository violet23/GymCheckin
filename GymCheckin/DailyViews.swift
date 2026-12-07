import SwiftUI
import PhotosUI
import UIKit

// MARK: - Food log: one free-text box plus an optional photo; the coach estimates calories and protein

struct FoodSection: View {
    let day: String
    var focus: FocusState<FocusField?>.Binding
    @EnvironmentObject var store: Store
    @State private var text = ""
    @State private var pending: [Data] = []         // picked photos, already shrunk for upload
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var estimating: Set<UUID> = []
    @State private var failed: Set<UUID> = []
    @State private var photos: [UUID: [Data]] = [:] // uploads kept for retries this session

    static let maxPhotos = 4
    private var canAdd: Bool { !pending.isEmpty || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        let l = store.log(day)
        Card {
            HStack {
                Text("饮食").font(.headline)
                Spacer()
                if !l.food.isEmpty {
                    Text("约 \(l.kcal) kcal · 蛋白质 \(l.proteinGrams) g")
                        .font(.footnote.weight(.semibold))
                }
            }
            let target = store.kcalTarget
            let left = target - l.kcal
            Text("今天目标约 \(target) kcal、蛋白质 \(store.s.goal.proteinTarget) g" +
                 (l.food.isEmpty ? "" : (left >= 0 ? " · 还剩约 \(left) kcal" : " · 已超出约 \(-left) kcal")))
                .font(.caption)
                .foregroundColor(left < -150 ? .red : .secondary)
            ForEach(l.food) { f in
                HStack(alignment: .top, spacing: 8) {
                    if let t = f.thumb, let img = UIImage(data: t) {
                        Image(uiImage: img).resizable().scaledToFill()
                            .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(alignment: .bottomTrailing) {
                                if (f.photoCount ?? 1) > 1 {
                                    Text("\(f.photoCount ?? 1)").font(.caption2.weight(.bold)).foregroundColor(.white)
                                        .padding(.horizontal, 4).background(Capsule().fill(Color.black.opacity(0.6)))
                                        .padding(2)
                                }
                            }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.text).font(.subheadline)
                        if estimating.contains(f.id) {
                            Text("估算中…").font(.caption).foregroundColor(.secondary)
                        } else if let k = f.kcal {
                            Text("约 \(k) kcal · 蛋白质 \(f.protein ?? 0) g" + (f.note.isEmpty ? "" : " · \(f.note)"))
                                .font(.caption).foregroundColor(.secondary)
                        } else if failed.contains(f.id) {
                            Button("没估算出来，点这里重试") { estimate(f) }.font(.caption)
                        }
                    }
                    Spacer(minLength: 0)
                    Button {
                        store.update(day) { $0.food.removeAll { $0.id == f.id } }
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(Color(.systemGray3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("删除这条")
                }
                .padding(.vertical, 2)
            }
            Divider()
            if !pending.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(pending.indices, id: \.self) { n in
                            if let img = UIImage(data: pending[n]) {
                                Image(uiImage: img).resizable().scaledToFill()
                                    .frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(alignment: .topTrailing) {
                                        Button { pending.remove(at: n) } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(.white, Color.black.opacity(0.6))
                                        }
                                        .buttonStyle(.plain)
                                        .padding(2)
                                        .accessibilityLabel("去掉这张照片")
                                    }
                            }
                        }
                    }
                }
                Text("\(pending.count) 张照片，最多 \(FoodSection.maxPhotos) 张。可以再补一句，比如“吃了一半”")
                    .font(.caption).foregroundColor(.secondary)
            }
            HStack(spacing: 8) {
                PhotosPicker(selection: $pickerItems,
                             maxSelectionCount: max(FoodSection.maxPhotos - pending.count, 1),
                             matching: .images) {
                    Image(systemName: "photo").font(.system(size: 20)).frame(width: 36, height: 40)
                }
                .accessibilityLabel("从相册选照片")
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button { showCamera = true } label: {
                        Image(systemName: "camera").font(.system(size: 20)).frame(width: 36, height: 40)
                    }
                    .accessibilityLabel("拍照")
                }
                TextField("吃了什么，或者拍张照", text: $text, axis: .vertical)
                    .font(.subheadline)
                    .lineLimit(1...4)
                    .padding(.horizontal, 10).padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(.systemBackground)))
                    .focused(focus, equals: .food)
            }
            HStack {
                if canAdd {
                    Text("还没保存").font(.caption).foregroundColor(.coral)
                }
                Spacer()
                Button { add() } label: {
                    Text("保存")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .frame(height: 36)
                        .foregroundColor(.white)
                        .background(Capsule().fill(canAdd ? Color.coral : Color(.systemGray3)))
                }
                .buttonStyle(.plain)
                .disabled(!canAdd)
            }
        }
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                for item in items where pending.count < FoodSection.maxPhotos {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let small = FoodSection.shrink(data, maxSide: 1024, quality: 0.7) {
                        pending.append(small)
                    }
                }
                pickerItems = []
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { data in
                if pending.count < FoodSection.maxPhotos, let small = FoodSection.shrink(data, maxSide: 1024, quality: 0.7) {
                    pending.append(small)
                }
            }
                .ignoresSafeArea()
        }
    }

    /// Scales an image down so its longer side is at most `maxSide`, as JPEG.
    static func shrink(_ data: Data, maxSide: CGFloat, quality: CGFloat) -> Data? {
        guard let img = UIImage(data: data) else { return nil }
        let scale = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let out = UIGraphicsImageRenderer(size: size).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return out.jpegData(compressionQuality: quality)
    }

    private func add() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canAdd else { return }
        var entry = FoodEntry(text: t.isEmpty ? "照片" : t)
        if let first = pending.first {
            entry.thumb = FoodSection.shrink(first, maxSide: 160, quality: 0.6)
            entry.photoCount = pending.count
            photos[entry.id] = pending
        }
        store.update(day) { $0.food.append(entry) }
        text = ""
        pending = []
        focus.wrappedValue = nil
        estimate(entry)
    }

    private func estimate(_ f: FoodEntry) {
        estimating.insert(f.id)
        failed.remove(f.id)
        let day = self.day
        let images = photos[f.id] ?? (f.thumb.map { [$0] } ?? [])
        let prompt = f.text == "照片" ? (images.count > 1 ? "这几张照片是我这一餐吃的东西，请合在一起估算。" : "这是我吃的东西，请估算。")
                                       : (images.count > 1 ? f.text + "（共 \(images.count) 张照片，合在一起估算）" : f.text)
        Task {
            var est: FoodEstimate?
            if let reply = try? await Claude.send(system: Coach.foodSystem,
                                                  turns: [ChatTurn(role: "user", content: prompt)],
                                                  maxTokens: 2048,
                                                  images: images) {
                est = Claude.decodeJSON(FoodEstimate.self, from: reply)
            }
            if let est, est.kcal != nil {
                store.update(day) { l in
                    if let i = l.food.firstIndex(where: { $0.id == f.id }) {
                        l.food[i].kcal = est.kcal
                        l.food[i].protein = est.protein
                        l.food[i].note = est.note ?? ""
                        if l.food[i].text == "照片", let desc = est.desc, !desc.isEmpty { l.food[i].text = desc }
                    }
                }
            } else {
                failed.insert(f.id)
            }
            estimating.remove(f.id)
        }
    }
}

/// The system camera, returning the photo as JPEG data.
struct CameraPicker: UIViewControllerRepresentable {
    let onPick: (Data) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage, let data = img.jpegData(compressionQuality: 0.9) {
                parent.onPick(data)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

// MARK: - End-of-day review: the coach reviews today and may change the plan directly

struct ReviewSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var busy = true
    @State private var error: String?
    @State private var review = ""
    @State private var changeSummary: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if busy {
                        ProgressView("教练在看你今天的数据…").frame(maxWidth: .infinity).padding(.top, 40)
                    }
                    if let error {
                        Text(error).font(.footnote).foregroundColor(.red)
                        Button("再试一次") { run() }
                    }
                    if !review.isEmpty {
                        ReviewText(text: review)
                    }
                    if let c = changeSummary {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("已调整后面的计划", systemImage: "sparkles").font(.subheadline.weight(.semibold))
                            Text(c).font(.footnote)
                            Text("不满意就点「调整计划」跟教练说，或者在日历里改。")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color.coral.opacity(0.14)))
                    }
                }
                .padding(16)
            }
            .navigationTitle("今天的总评")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } } }
        }
        .task { run() }
    }

    private func run() {
        busy = true
        error = nil
        review = ""
        changeSummary = nil
        store.backfill(Store.today)
        let system = Coach.reviewSystem(store)
        Task {
            do {
                let full = try await Claude.stream(system: system,
                                                   turns: [ChatTurn(role: "user", content: "请给我今天的总评。")],
                                                   maxTokens: 6000) { soFar in
                    // show only the written review while it streams, not the plan data after the marker
                    review = ReviewSheet.reviewText(soFar)
                    busy = false
                }
                let text = ReviewSheet.reviewText(full)
                review = text
                store.update(Store.today) { $0.review = text }
                let tail = full.components(separatedBy: Coach.reviewMarker).dropFirst().joined()
                if let r = Claude.decodeJSON(ReviewReply.self, from: tail.isEmpty ? full : tail) {
                    apply(r)
                }
            } catch {
                self.error = error.localizedDescription
            }
            busy = false
        }
    }

    static func reviewText(_ s: String) -> String {
        let body = s.components(separatedBy: Coach.reviewMarker).first ?? s
        // a marker that is still arriving shows up as a few "=" at the end
        return body.trimmingCharacters(in: CharacterSet(charactersIn: "= \n"))
    }

    private func apply(_ r: ReviewReply) {
        if let m = r.memory?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty {
            store.s.memory = m
        }
        let drop = (r.memoryDrop ?? []).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "- ").union(.whitespaces)) }
        let add = (r.memoryAdd ?? []).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "- ").union(.whitespaces)) }
            .filter { !$0.isEmpty }
        if !drop.isEmpty || !add.isEmpty {
            var lines = store.s.memory.components(separatedBy: "\n").filter { line in
                let t = line.trimmingCharacters(in: CharacterSet(charactersIn: "- ").union(.whitespaces))
                return !t.isEmpty && !drop.contains(t)
            }
            lines += add.map { "- " + $0 }
            store.s.memory = lines.joined(separator: "\n")
        }
        if let e = r.eta, let date = e.date, Store.dayFormatter.date(from: date) != nil {
            store.s.goal.eta = date
            store.s.goal.etaReason = e.reason ?? ""
            store.s.goal.etaUpdated = Store.today
        }
        let summary = r.changeSummary ?? ""
        // apply, then report only what really changed, so the banner and the review never disagree
        var details = store.applySchedule(r.schedule ?? [], reason: summary)
        if let t = r.tomorrow {
            details += store.applyDayAdjust(Store.tomorrow, remove: t.remove ?? [], sets: t.sets ?? [:],
                                            add: t.add ?? [], note: summary)
        }
        guard !details.isEmpty else { return }
        store.announce(summary, details: details)
        changeSummary = details.joined(separator: "\n") + (summary.isEmpty ? "" : "\n" + summary)
    }
}
