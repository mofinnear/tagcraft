import SwiftUI
import AppKit
import Foundation

// MARK: - Workspace Mode & Annotation Models

enum WorkspaceMode: Int, CaseIterable, Identifiable {
    case caption = 0
    case annotate = 1
    var id: Int { rawValue }
}

enum AnnotationTool: String, CaseIterable, Identifiable {
    case select = "select"
    case rectangle = "rectangle"
    case polygon = "polygon"
    case point = "point"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .select: return "cursorarrow"
        case .rectangle: return "rectangle.dashed"
        case .polygon: return "pentagon"
        case .point: return "scope"
        }
    }
}

enum AnnotationShapeType: String, Codable {
    case rectangle = "rectangle"
    case polygon = "polygon"
    case point = "point"
}

struct AnnotationPoint: Codable, Equatable, Hashable {
    var x: Double
    var y: Double
}

struct AnnotationShape: Identifiable, Equatable {
    var id: UUID = UUID()
    var label: String
    var shapeType: AnnotationShapeType
    var points: [AnnotationPoint]
    var visible: Bool = true
    var groupId: Int? = nil
    var descriptionText: String = ""

    /// Bounding rect in image pixel coordinates
    var boundingBox: CGRect {
        guard !points.isEmpty else { return .zero }
        let xs = points.map(\.x)
        let ys = points.map(\.y)
        let minX = xs.min() ?? 0
        let maxX = xs.max() ?? 0
        let minY = ys.min() ?? 0
        let maxY = ys.max() ?? 0
        return CGRect(x: minX, y: minY, width: max(1, maxX - minX), height: max(1, maxY - minY))
    }

    /// Polygon shoelace area in image pixel^2
    var area: Double {
        switch shapeType {
        case .rectangle:
            let b = boundingBox
            return Double(b.width * b.height)
        case .point:
            return 1.0
        case .polygon:
            guard points.count >= 3 else { return 0 }
            var sum: Double = 0
            for i in 0..<points.count {
                let p1 = points[i]
                let p2 = points[(i + 1) % points.count]
                sum += (p1.x * p2.y - p2.x * p1.y)
            }
            return abs(sum) * 0.5
        }
    }
}

// MARK: - LabelMe Compatible JSON Schema

struct LabelMeShapeDTO: Codable {
    var label: String
    var points: [[Double]]
    var group_id: Int?
    var description: String?
    var shape_type: String?
    var flags: [String: Bool]?
}

struct LabelMeDocumentDTO: Codable {
    var version: String?
    var flags: [String: Bool]?
    var shapes: [LabelMeShapeDTO]
    var imagePath: String?
    var imageData: String?
    var imageHeight: Int?
    var imageWidth: Int?
}

// MARK: - Annotation Errors & Outcomes

enum GroundingParseError: LocalizedError {
    case invalidJSON
    case noValidBoxes

    var errorDescription: String? {
        switch self {
        case .invalidJSON:
            return "AI 返回内容不是有效的 JSON 检测数组，已保留原有标注"
        case .noValidBoxes:
            return "AI 返回的 JSON 中缺少有效的边界框坐标（bbox_2d），已保留原有标注"
        }
    }
}

enum AIGroundingApplyOutcome: Equatable {
    case applied(Int)
    case skippedDueToManualEdit
}

// MARK: - Annotation Manager

@MainActor
final class AnnotationManager: ObservableObject {
    @Published var shapesByImage: [URL: [AnnotationShape]] = [:]
    @Published var selectedShapeId: UUID? = nil
    @Published var activeTool: AnnotationTool = .rectangle
    @Published var activeLabel: String = "object"
    @Published var draftPolygonPoints: [AnnotationPoint] = []
    @Published var rightTab: Int = 0 // 0 = Objects & Classes, 1 = AI Detect & Export
    @Published var conflictedImageURLs: Set<URL> = []
    @Published var dirtyAnnotationIds: Set<URL> = []
    @Published var corruptedJSONURLs: Set<URL> = []
    @Published var saveErrors: [URL: String] = [:]
    @Published var lastIOError: String? = nil
    @Published private(set) var editRevisions: [URL: Int] = [:]

    // AI Grounding settings
    @Published var detectClassesInput: String = ""
    @Published var detectOverwrite: Bool = false
    @Published var isRunningDetect: Bool = false
    @Published var detectProgressText: String = ""
    @Published var detectProgressFraction: Double = 0

    var onNotifyError: ((String) -> Void)?

    private var undoStacks: [URL: [[AnnotationShape]]] = [:]
    private var detectTask: Task<Void, Never>?
    private var detectRunId = UUID()

    func editRevision(for imageURL: URL) -> Int {
        editRevisions[imageURL] ?? 0
    }

    private func bumpEditRevision(for imageURL: URL) {
        editRevisions[imageURL, default: 0] += 1
    }

    func jsonURL(for imageURL: URL) -> URL {
        imageURL.deletingPathExtension().appendingPathExtension("json")
    }

    func shapes(for imageURL: URL?) -> [AnnotationShape] {
        guard let url = imageURL else { return [] }
        return shapesByImage[url] ?? []
    }

    func shapeCount(for imageURL: URL) -> Int {
        shapesByImage[imageURL]?.count ?? 0
    }

    func canUndo(for imageURL: URL?) -> Bool {
        guard let url = imageURL else { return false }
        return !(undoStacks[url]?.isEmpty ?? true)
    }

    var allKnownClasses: [(label: String, count: Int)] {
        var counts: [String: Int] = [:]
        for list in shapesByImage.values {
            for s in list {
                let k = s.label.trimmingCharacters(in: .whitespacesAndNewlines)
                if !k.isEmpty { counts[k, default: 0] += 1 }
            }
        }
        return counts.map { ($0.key, $0.value) }.sorted {
            if $0.count != $1.count { return $0.count > $1.count }
            return $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending
        }
    }

    // MARK: Deterministic Vivid Class Colors
    func color(for label: String) -> Color {
        let palette: [Color] = [
            Color(red: 0.96, green: 0.56, blue: 0.24), // Shiba Amber
            Color(red: 0.28, green: 0.78, blue: 0.96), // Sky Cyan
            Color(red: 0.36, green: 0.85, blue: 0.55), // Mint Emerald
            Color(red: 0.95, green: 0.42, blue: 0.58), // Sakura Rose
            Color(red: 0.68, green: 0.52, blue: 0.98), // Lavender Violet
            Color(red: 0.98, green: 0.80, blue: 0.26), // Honey Gold
            Color(red: 0.24, green: 0.82, blue: 0.76), // Teal
            Color(red: 0.96, green: 0.44, blue: 0.32), // Coral Red
        ]
        var hash = 5381
        for byte in label.lowercased().utf8 {
            hash = ((hash << 5) &+ hash) &+ Int(byte)
        }
        return palette[abs(hash) % palette.count]
    }

    // MARK: Load & Atomic Save (LabelMe .json)
    func loadAll(for items: [DatasetItem]) {
        stopDetect()
        shapesByImage.removeAll()
        undoStacks.removeAll()
        conflictedImageURLs.removeAll()
        dirtyAnnotationIds.removeAll()
        corruptedJSONURLs.removeAll()
        saveErrors.removeAll()
        editRevisions.removeAll()
        lastIOError = nil
        selectedShapeId = nil
        draftPolygonPoints.removeAll()

        var stemGroups: [String: [URL]] = [:]
        for item in items {
            let stem = item.imageURL.deletingPathExtension().lastPathComponent.lowercased()
            stemGroups[stem, default: []].append(item.imageURL)
            if item.hasSidecarConflict {
                conflictedImageURLs.insert(item.imageURL)
            }
        }
        for (_, group) in stemGroups where group.count > 1 {
            for u in group { conflictedImageURLs.insert(u) }
        }

        let decoder = JSONDecoder()
        for item in items {
            let jURL = jsonURL(for: item.imageURL)
            guard FileManager.default.fileExists(atPath: jURL.path) else {
                continue
            }
            let data: Data
            do {
                data = try Data(contentsOf: jURL)
            } catch {
                let msg = "读取标注失败（\(jURL.lastPathComponent)）：\(error.localizedDescription)"
                saveErrors[item.imageURL] = msg
                lastIOError = msg
                onNotifyError?("⚠️ \(msg)")
                continue
            }

            let doc: LabelMeDocumentDTO
            do {
                doc = try decoder.decode(LabelMeDocumentDTO.self, from: data)
            } catch {
                corruptedJSONURLs.insert(item.imageURL)
                let backupName = Self.backupCorruptedFile(at: jURL, data: data)
                let msg = backupName.map {
                    "标注文件 \(jURL.lastPathComponent) 已损坏，已备份为 \($0) 并跳过覆盖：\(error.localizedDescription)"
                } ?? "标注文件 \(jURL.lastPathComponent) 已损坏（备份失败），已跳过覆盖：\(error.localizedDescription)"
                saveErrors[item.imageURL] = msg
                lastIOError = msg
                onNotifyError?("⚠️ \(msg)")
                continue
            }

            let parsed: [AnnotationShape] = doc.shapes.compactMap { dto in
                let st: AnnotationShapeType
                switch (dto.shape_type ?? "").lowercased() {
                case "rectangle": st = .rectangle
                case "polygon": st = .polygon
                case "point": st = .point
                default:
                    if dto.points.count == 2 { st = .rectangle }
                    else if dto.points.count == 1 { st = .point }
                    else { st = .polygon }
                }
                let pts = dto.points.compactMap { pair -> AnnotationPoint? in
                    guard pair.count >= 2 else { return nil }
                    return AnnotationPoint(x: pair[0], y: pair[1])
                }
                guard !pts.isEmpty else { return nil }
                return AnnotationShape(
                    label: dto.label,
                    shapeType: st,
                    points: pts,
                    visible: true,
                    groupId: dto.group_id,
                    descriptionText: dto.description ?? ""
                )
            }
            if !parsed.isEmpty {
                shapesByImage[item.imageURL] = parsed
            }
        }
        if let firstClass = allKnownClasses.first?.label {
            activeLabel = firstClass
        }
    }

    nonisolated static func backupCorruptedFile(at url: URL, data: Data) -> String? {
        let dir = url.deletingLastPathComponent()
        let base = url.lastPathComponent
        if let existing = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for candidate in existing where candidate.lastPathComponent.hasPrefix("\(base).corrupt-") && candidate.pathExtension == "bak" {
                if let prevData = try? Data(contentsOf: candidate), prevData == data {
                    return candidate.lastPathComponent
                }
            }
        }
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd-HHmmss"
        let stamp = df.string(from: Date())
        let shortId = String(UUID().uuidString.prefix(6))
        let backupURL = dir.appendingPathComponent("\(base).corrupt-\(stamp)-\(shortId).bak")
        do {
            try data.write(to: backupURL, options: .atomic)
            return backupURL.lastPathComponent
        } catch {
            return nil
        }
    }

    func save(for item: DatasetItem) {
        let jURL = jsonURL(for: item.imageURL)
        if item.hasSidecarConflict || conflictedImageURLs.contains(item.imageURL) {
            let msg = "同名图片冲突（\(item.filename) 与同目录其他后缀图片共用 \(jURL.lastPathComponent)），已阻止覆盖保存"
            dirtyAnnotationIds.insert(item.imageURL)
            saveErrors[item.imageURL] = msg
            lastIOError = msg
            onNotifyError?("⚠️ \(msg)")
            return
        }

        let list = shapesByImage[item.imageURL] ?? []
        if list.isEmpty && corruptedJSONURLs.contains(item.imageURL) {
            let msg = "原标注文件 \(jURL.lastPathComponent) 已损坏，已阻止空数组覆盖保存"
            dirtyAnnotationIds.insert(item.imageURL)
            saveErrors[item.imageURL] = msg
            lastIOError = msg
            onNotifyError?("⚠️ \(msg)")
            return
        }

        let dtos = list.map { s in
            LabelMeShapeDTO(
                label: s.label,
                points: s.points.map { [round($0.x * 100) / 100, round($0.y * 100) / 100] },
                group_id: s.groupId,
                description: s.descriptionText,
                shape_type: s.shapeType.rawValue,
                flags: [:]
            )
        }
        let doc = LabelMeDocumentDTO(
            version: "2.3.0",
            flags: [:],
            shapes: dtos,
            imagePath: item.filename,
            imageData: nil,
            imageHeight: max(1, Int(item.pixelSize.height)),
            imageWidth: max(1, Int(item.pixelSize.width))
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(doc)
            try data.write(to: jURL, options: .atomic)
            dirtyAnnotationIds.remove(item.imageURL)
            saveErrors.removeValue(forKey: item.imageURL)
            if !list.isEmpty {
                corruptedJSONURLs.remove(item.imageURL)
            }
        } catch {
            let msg = "保存标注失败（\(item.filename)）：\(error.localizedDescription)"
            dirtyAnnotationIds.insert(item.imageURL)
            saveErrors[item.imageURL] = msg
            lastIOError = msg
            onNotifyError?("❌ \(msg)")
        }
    }

    // MARK: Shape Editing & Undo
    private func pushUndo(for imageURL: URL) {
        var stack = undoStacks[imageURL] ?? []
        stack.append(shapesByImage[imageURL] ?? [])
        if stack.count > 30 { stack.removeFirst() }
        undoStacks[imageURL] = stack
    }

    func undo(for item: DatasetItem) {
        guard var stack = undoStacks[item.imageURL], let prev = stack.popLast() else { return }
        undoStacks[item.imageURL] = stack
        shapesByImage[item.imageURL] = prev
        bumpEditRevision(for: item.imageURL)
        if let sel = selectedShapeId, !prev.contains(where: { $0.id == sel }) {
            selectedShapeId = nil
        }
        save(for: item)
    }

    func addShape(_ shape: AnnotationShape, to item: DatasetItem) {
        pushUndo(for: item.imageURL)
        var list = shapesByImage[item.imageURL] ?? []
        list.append(shape)
        shapesByImage[item.imageURL] = list
        bumpEditRevision(for: item.imageURL)
        selectedShapeId = shape.id
        save(for: item)
    }

    func beginInteractiveEdit(for imageURL: URL) {
        pushUndo(for: imageURL)
        bumpEditRevision(for: imageURL)
    }

    func updateShape(_ shape: AnnotationShape, in item: DatasetItem, recordUndo: Bool = false, saveImmediately: Bool = true) {
        if recordUndo { pushUndo(for: item.imageURL) }
        guard var list = shapesByImage[item.imageURL],
              let idx = list.firstIndex(where: { $0.id == shape.id }) else { return }
        list[idx] = shape
        shapesByImage[item.imageURL] = list
        bumpEditRevision(for: item.imageURL)
        if saveImmediately {
            save(for: item)
        }
    }

    func deleteShape(_ id: UUID, from item: DatasetItem) {
        guard var list = shapesByImage[item.imageURL],
              let idx = list.firstIndex(where: { $0.id == id }) else { return }
        pushUndo(for: item.imageURL)
        list.remove(at: idx)
        shapesByImage[item.imageURL] = list
        bumpEditRevision(for: item.imageURL)
        if selectedShapeId == id { selectedShapeId = nil }
        save(for: item)
    }

    func toggleVisibility(_ id: UUID, in item: DatasetItem) {
        guard var list = shapesByImage[item.imageURL],
              let idx = list.firstIndex(where: { $0.id == id }) else { return }
        list[idx].visible.toggle()
        shapesByImage[item.imageURL] = list
    }

    func renameShape(_ id: UUID, newLabel: String, in item: DatasetItem) {
        let clean = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty,
              var list = shapesByImage[item.imageURL],
              let idx = list.firstIndex(where: { $0.id == id }) else { return }
        pushUndo(for: item.imageURL)
        list[idx].label = clean
        shapesByImage[item.imageURL] = list
        bumpEditRevision(for: item.imageURL)
        save(for: item)
    }

    func finishDraftPolygon(for item: DatasetItem) {
        guard draftPolygonPoints.count >= 3 else {
            draftPolygonPoints.removeAll()
            return
        }
        let lbl = activeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let shape = AnnotationShape(
            label: lbl.isEmpty ? "object" : lbl,
            shapeType: .polygon,
            points: draftPolygonPoints
        )
        draftPolygonPoints.removeAll()
        addShape(shape, to: item)
    }

    func cancelDraftPolygon() {
        draftPolygonPoints.removeAll()
    }

    // MARK: Export / Import YOLO & Export COCO

    func exportYOLO(items: [DatasetItem], to outputDir: URL) throws -> (files: Int, classes: Int) {
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        let classes = allKnownClasses.map(\.label)
        let classIndex = Dictionary(uniqueKeysWithValues: classes.enumerated().map { ($0.element, $0.offset) })
        let classesTxt = classes.joined(separator: "\n")
        try classesTxt.write(to: outputDir.appendingPathComponent("classes.txt"), atomically: true, encoding: .utf8)

        var exportedFiles = 0
        for item in items {
            let shapes = shapesByImage[item.imageURL] ?? []
            guard !shapes.isEmpty, item.pixelSize.width > 0, item.pixelSize.height > 0 else { continue }
            let W = Double(item.pixelSize.width)
            let H = Double(item.pixelSize.height)
            var lines: [String] = []
            for s in shapes {
                let trimmed = s.label.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let cid = classIndex[trimmed] else { continue }
                switch s.shapeType {
                case .rectangle:
                    let b = s.boundingBox
                    let cx = min(1, max(0, (Double(b.midX)) / W))
                    let cy = min(1, max(0, (Double(b.midY)) / H))
                    let nw = min(1, max(0, Double(b.width) / W))
                    let nh = min(1, max(0, Double(b.height) / H))
                    lines.append(String(format: "%d %.6f %.6f %.6f %.6f", cid, cx, cy, nw, nh))
                case .polygon:
                    let coords = s.points.flatMap { [min(1, max(0, $0.x / W)), min(1, max(0, $0.y / H))] }
                    let str = coords.map { String(format: "%.6f", $0) }.joined(separator: " ")
                    lines.append("\(cid) \(str)")
                case .point:
                    if let p = s.points.first {
                        let nx = min(1, max(0, p.x / W))
                        let ny = min(1, max(0, p.y / H))
                        lines.append(String(format: "%d %.6f %.6f 0.010000 0.010000", cid, nx, ny))
                    }
                }
            }
            if !lines.isEmpty {
                let stem = item.imageURL.deletingPathExtension().lastPathComponent
                try lines.joined(separator: "\n").write(
                    to: outputDir.appendingPathComponent("\(stem).txt"),
                    atomically: true,
                    encoding: .utf8
                )
                exportedFiles += 1
            }
        }
        return (exportedFiles, classes.count)
    }

    func importYOLO(items: [DatasetItem], from yoloDir: URL) throws -> Int {
        let classesURL = yoloDir.appendingPathComponent("classes.txt")
        let classesText = (try? String(contentsOf: classesURL, encoding: .utf8)) ?? ""
        var classes = classesText
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        while classes.last?.isEmpty == true { classes.removeLast() }

        var importedImages = 0
        for item in items {
            let stem = item.imageURL.deletingPathExtension().lastPathComponent
            let txtURL = yoloDir.appendingPathComponent("\(stem).txt")
            guard FileManager.default.fileExists(atPath: txtURL.path),
                  let content = try? String(contentsOf: txtURL, encoding: .utf8),
                  item.pixelSize.width > 0, item.pixelSize.height > 0 else { continue }
            let W = Double(item.pixelSize.width)
            let H = Double(item.pixelSize.height)
            var parsed: [AnnotationShape] = []
            for rawLine in content.components(separatedBy: .newlines) {
                let parts = rawLine.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                guard parts.count >= 5, let cid = Int(parts[0]) else { continue }
                let label = (cid >= 0 && cid < classes.count && !classes[cid].isEmpty) ? classes[cid] : "class_\(cid)"
                let nums = parts.dropFirst().compactMap(Double.init)
                guard nums.count == parts.count - 1 else { continue }
                if nums.count == 4 {
                    let cx = nums[0] * W
                    let cy = nums[1] * H
                    let bw = nums[2] * W
                    let bh = nums[3] * H
                    let p1 = AnnotationPoint(x: max(0, cx - bw / 2), y: max(0, cy - bh / 2))
                    let p2 = AnnotationPoint(x: min(W, cx + bw / 2), y: min(H, cy + bh / 2))
                    parsed.append(AnnotationShape(label: label, shapeType: .rectangle, points: [p1, p2]))
                } else if nums.count >= 6 && nums.count % 2 == 0 {
                    var pts: [AnnotationPoint] = []
                    for i in stride(from: 0, to: nums.count, by: 2) {
                        pts.append(AnnotationPoint(x: nums[i] * W, y: nums[i + 1] * H))
                    }
                    parsed.append(AnnotationShape(label: label, shapeType: .polygon, points: pts))
                }
            }
            if !parsed.isEmpty {
                pushUndo(for: item.imageURL)
                shapesByImage[item.imageURL] = parsed
                bumpEditRevision(for: item.imageURL)
                save(for: item)
                importedImages += 1
            }
        }
        return importedImages
    }

    func exportCOCO(items: [DatasetItem], to outputURL: URL) throws -> (images: Int, annotations: Int) {
        let classes = allKnownClasses.map(\.label)
        let classIdMap = Dictionary(uniqueKeysWithValues: classes.enumerated().map { ($0.element, $0.offset + 1) })

        var cocoImages: [[String: Any]] = []
        var cocoAnnotations: [[String: Any]] = []
        let cocoCategories: [[String: Any]] = classes.enumerated().map { idx, name in
            ["id": idx + 1, "name": name, "supercategory": "object"]
        }

        var nextAnnId = 1
        for (i, item) in items.enumerated() {
            let imgId = i + 1
            cocoImages.append([
                "id": imgId,
                "file_name": item.filename,
                "width": Int(item.pixelSize.width),
                "height": Int(item.pixelSize.height),
            ])
            let shapes = shapesByImage[item.imageURL] ?? []
            for s in shapes {
                let trimmed = s.label.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let catId = classIdMap[trimmed] else { continue }
                let b = s.boundingBox
                let bbox: [Double] = [Double(b.origin.x), Double(b.origin.y), Double(b.width), Double(b.height)]
                var seg: [[Double]] = []
                if s.shapeType == .polygon && s.points.count >= 3 {
                    seg = [s.points.flatMap { [$0.x, $0.y] }]
                }
                cocoAnnotations.append([
                    "id": nextAnnId,
                    "image_id": imgId,
                    "category_id": catId,
                    "bbox": bbox,
                    "area": s.area,
                    "iscrowd": 0,
                    "segmentation": seg,
                ])
                nextAnnId += 1
            }
        }

        let root: [String: Any] = [
            "info": ["description": "Exported by TagCraft"],
            "images": cocoImages,
            "annotations": cocoAnnotations,
            "categories": cocoCategories,
        ]
        let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: outputURL, options: .atomic)
        return (cocoImages.count, cocoAnnotations.count)
    }

    // MARK: Interactive Save Panels for Export / Import
    func exportYOLOPanel(items: [DatasetItem], store: TagCraftStore) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "导出 YOLO 到此文件夹"
        if panel.runModal() == .OK, let dir = panel.url {
            if let root = store.folderURL, dir.standardizedFileURL == root.standardizedFileURL {
                store.toast("⚠️ 请新建或选择独立的导出文件夹，避免覆盖原图集的 .txt 文本标签")
                return
            }
            do {
                let res = try exportYOLO(items: items, to: dir)
                store.toast("✅ 已导出 YOLO：\(res.files) 个标注文件，\(res.classes) 个类别")
            } catch {
                store.toast("❌ 导出 YOLO 失败：\(error.localizedDescription)")
            }
        }
    }

    func importYOLOPanel(items: [DatasetItem], store: TagCraftStore) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.prompt = "选择 YOLO 标注文件夹"
        if panel.runModal() == .OK, let dir = panel.url {
            do {
                let n = try importYOLO(items: items, from: dir)
                store.toast("✅ 已导入 YOLO 标注并同步为 .json：\(n) 张图片")
            } catch {
                store.toast("❌ 导入 YOLO 失败：\(error.localizedDescription)")
            }
        }
    }

    func exportCOCOPanel(items: [DatasetItem], store: TagCraftStore) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "annotations_coco.json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let res = try exportCOCO(items: items, to: url)
                store.toast("✅ 已导出 COCO JSON：\(res.images) 张图，\(res.annotations) 个标注")
            } catch {
                store.toast("❌ 导出 COCO 失败：\(error.localizedDescription)")
            }
        }
    }

    // MARK: AI Auto-Detect (Zero-Dependency Vision LLM 2D Grounding)

    func stopDetect() {
        detectRunId = UUID()
        detectTask?.cancel()
        detectTask = nil
        isRunningDetect = false
        detectProgressText = "已停止"
    }

    func runAIDetect(on targetItems: [DatasetItem], store: TagCraftStore) {
        guard !isRunningDetect, !targetItems.isEmpty else { return }
        guard let endpointURL = URL(string: store.aiEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            store.toast("无效的 API 接口地址")
            return
        }

        let runId = UUID()
        detectRunId = runId
        let model = store.aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiKey = store.aiApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let classesHint = detectClassesInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let overwrite = detectOverwrite

        let groundingPrompt: String
        if classesHint.isEmpty {
            groundingPrompt = """
            Detect all main objects in this image and return ONLY a valid JSON array (no markdown fences, no commentary).
            Each item must be: {"label": "<short class name>", "bbox_2d": [x1, y1, x2, y2]}
            where x1, y1, x2, y2 are normalized coordinates in the range 0 to 1000 (top-left to bottom-right).
            """
        } else {
            groundingPrompt = """
            Detect all instances of these target classes in the image: \(classesHint).
            Return ONLY a valid JSON array (no markdown fences, no commentary).
            Each item must be: {"label": "<class name>", "bbox_2d": [x1, y1, x2, y2]}
            where x1, y1, x2, y2 are normalized coordinates in the range 0 to 1000 (top-left to bottom-right).
            """
        }

        let initialRevisions = Dictionary(
            uniqueKeysWithValues: targetItems.map { ($0.imageURL, self.editRevision(for: $0.imageURL)) }
        )

        isRunningDetect = true
        detectProgressFraction = 0
        detectProgressText = "准备检测 0 / \(targetItems.count)…"

        detectTask = Task {
            var okImages = 0
            var totalBoxes = 0
            var skippedImages = 0
            var failImages = 0
            var lastFailure: String? = nil

            for (idx, item) in targetItems.enumerated() {
                if Task.isCancelled { break }
                let stillActive = await MainActor.run { self.detectRunId == runId }
                if !stillActive { break }
                await MainActor.run {
                    self.detectProgressText = "正在检测 \(idx + 1) / \(targetItems.count)：\(item.filename)"
                    self.detectProgressFraction = Double(idx) / Double(max(1, targetItems.count))
                }
                do {
                    let raw = try await TagCraftStore.requestVisionCaption(
                        imageURL: item.imageURL,
                        endpoint: endpointURL,
                        model: model,
                        apiKey: apiKey,
                        prompt: groundingPrompt
                    )
                    let expectedRev = initialRevisions[item.imageURL] ?? 0
                    let outcome = try await MainActor.run { () -> AIGroundingApplyOutcome in
                        guard self.detectRunId == runId else { return .skippedDueToManualEdit }
                        return try self.applyAIGroundingResult(
                            raw,
                            to: item,
                            expectedRevision: expectedRev,
                            overwrite: overwrite
                        )
                    }
                    switch outcome {
                    case .applied(let count):
                        okImages += 1
                        totalBoxes += count
                    case .skippedDueToManualEdit:
                        if await MainActor.run(body: { self.detectRunId == runId }) {
                            skippedImages += 1
                            await MainActor.run {
                                store.toast("⚠️ \(item.filename)：已检测到手工修改，跳过 AI 覆盖")
                            }
                        }
                    }
                } catch is CancellationError {
                    break
                } catch let urlErr as URLError where urlErr.code == .cancelled {
                    break
                } catch {
                    failImages += 1
                    lastFailure = error.localizedDescription
                    await MainActor.run {
                        guard self.detectRunId == runId else { return }
                        store.toast("AI 检测失败（\(item.filename)）：\(error.localizedDescription)")
                    }
                }
            }
            await MainActor.run {
                guard self.detectRunId == runId else { return }
                self.isRunningDetect = false
                self.detectProgressFraction = 1.0
                var parts = ["完成：成功 \(okImages) 张（检出 \(totalBoxes) 个目标）"]
                if skippedImages > 0 { parts.append("跳过手改 \(skippedImages) 张") }
                if failImages > 0 { parts.append("失败 \(failImages) 张") }
                if okImages == 0, let err = lastFailure {
                    self.detectProgressText = "检测失败：\(err)"
                } else {
                    self.detectProgressText = parts.joined(separator: "，")
                }
                if okImages > 0 {
                    store.toast("✨ AI 自动画框完成：检出 \(totalBoxes) 个目标")
                }
            }
        }
    }

    func applyAIGroundingResult(
        _ rawResponse: String,
        to item: DatasetItem,
        expectedRevision: Int,
        overwrite: Bool
    ) throws -> AIGroundingApplyOutcome {
        let boxes = try Self.parseGroundingResponse(rawResponse, imageSize: item.pixelSize)
        guard editRevision(for: item.imageURL) == expectedRevision else {
            return .skippedDueToManualEdit
        }
        pushUndo(for: item.imageURL)
        var current = overwrite ? [] : (shapesByImage[item.imageURL] ?? [])
        current.append(contentsOf: boxes)
        shapesByImage[item.imageURL] = current
        bumpEditRevision(for: item.imageURL)
        save(for: item)
        return .applied(boxes.count)
    }

    nonisolated static func parseGroundingResponse(_ raw: String, imageSize: CGSize) throws -> [AnnotationShape] {
        let W = max(1.0, Double(imageSize.width))
        let H = max(1.0, Double(imageSize.height))

        // Strip markdown code fences first, then locate valid JSON array
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let fenceStart = cleaned.range(of: "```") {
            let afterFence = cleaned[fenceStart.upperBound...]
            if let nl = afterFence.firstIndex(of: "\n") {
                let body = afterFence[afterFence.index(after: nl)...]
                if let fenceEnd = body.range(of: "```") {
                    cleaned = String(body[..<fenceEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }

        var parsedArray: [[String: Any]]? = nil
        if let d = cleaned.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d) {
            if let arr = obj as? [[String: Any]] {
                parsedArray = arr
            } else if let dict = obj as? [String: Any] {
                // Reject error responses like {"error": []} so overwrite mode never wipes annotations.
                if dict["error"] != nil {
                    throw GroundingParseError.invalidJSON
                }
                for key in ["annotations", "objects", "detections", "items", "boxes"] {
                    if let arr = dict[key] as? [[String: Any]] {
                        parsedArray = arr
                        break
                    }
                }
                if parsedArray == nil {
                    throw GroundingParseError.invalidJSON
                }
            } else {
                throw GroundingParseError.invalidJSON
            }
        } else {
            // Try balanced bracket slices starting from each '[' only when full text is prose + JSON
            var searchIdx = cleaned.startIndex
            while let openIdx = cleaned[searchIdx...].firstIndex(of: "[") {
                if let closeIdx = cleaned.lastIndex(of: "]"), openIdx < closeIdx {
                    let sub = String(cleaned[openIdx...closeIdx])
                    if let d = sub.data(using: .utf8),
                       let arr = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] {
                        parsedArray = arr
                        break
                    }
                }
                searchIdx = cleaned.index(after: openIdx)
            }
        }
        guard let arr = parsedArray else {
            throw GroundingParseError.invalidJSON
        }

        var results: [AnnotationShape] = []
        for obj in arr {
            let label = ((obj["label"] as? String) ?? (obj["name"] as? String) ?? (obj["class"] as? String) ?? "object")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let boxRaw = (obj["bbox_2d"] as? [Any]) ?? (obj["bbox"] as? [Any]) ?? (obj["box"] as? [Any])
            guard let coords = boxRaw?.compactMap({ ($0 as? NSNumber)?.doubleValue }), coords.count == 4 else {
                continue
            }
            var x1 = coords[0], y1 = coords[1], x2 = coords[2], y2 = coords[3]
            let maxVal = max(x1, y1, x2, y2)
            if maxVal <= 1.05 {
                // 0..1 normalized
                x1 *= W; x2 *= W; y1 *= H; y2 *= H
            } else if maxVal <= 1000.5 {
                // 0..1000 Qwen-VL / standard grounding scale
                x1 = (x1 / 1000.0) * W
                x2 = (x2 / 1000.0) * W
                y1 = (y1 / 1000.0) * H
                y2 = (y2 / 1000.0) * H
            }
            let minX = min(W, max(0, min(x1, x2)))
            let maxX = min(W, max(0, max(x1, x2)))
            let minY = min(H, max(0, min(y1, y2)))
            let maxY = min(H, max(0, max(y1, y2)))
            guard (maxX - minX) >= 2 && (maxY - minY) >= 2 else { continue }
            results.append(AnnotationShape(
                label: label.isEmpty ? "object" : label,
                shapeType: .rectangle,
                points: [AnnotationPoint(x: minX, y: minY), AnnotationPoint(x: maxX, y: maxY)]
            ))
        }
        if !arr.isEmpty && results.isEmpty {
            throw GroundingParseError.noValidBoxes
        }
        return results
    }
}

// MARK: - Interactive Annotation Canvas View

struct AnnotationCanvasView: View {
    @ObservedObject var store: TagCraftStore
    @ObservedObject var annotator: AnnotationManager

    @State private var zoom: CGFloat = 1.0
    @State private var pan: CGSize = .zero
    @State private var lastPan: CGSize = .zero

    // Live drawing & manipulation states
    @State private var dragRectStart: AnnotationPoint? = nil
    @State private var dragRectCurrent: AnnotationPoint? = nil
    @State private var draggingShapeId: UUID? = nil
    @State private var draggingVertexIndex: Int? = nil
    @State private var dragOriginPoints: [AnnotationPoint] = []
    @State private var dragStartImgPoint: AnnotationPoint? = nil
    @State private var hasPushedDragUndo: Bool = false
    @State private var didMutateShapeInDrag: Bool = false
    @State private var isPanning: Bool = false

    private let bgCanvas = Color(red: 0.059, green: 0.063, blue: 0.078)
    private let bgChrome = Color(red: 0.098, green: 0.106, blue: 0.129)
    private let bgElevated = Color(red: 0.125, green: 0.135, blue: 0.165)
    private let bgInput = Color(red: 0.067, green: 0.073, blue: 0.090)
    private let accent = Color(red: 0.96, green: 0.56, blue: 0.24)

    private var currentItem: DatasetItem? {
        guard let idx = store.currentIndex else { return nil }
        return store.items[idx]
    }

    var body: some View {
        VStack(spacing: 0) {
            annotationToolbar
            Rectangle().fill(Color.white.opacity(0.075)).frame(height: 1)

            ZStack(alignment: .bottom) {
                bgCanvas

                if let item = currentItem, let nsImg = store.currentPreviewImage {
                    GeometryReader { geo in
                        let imgSize = item.pixelSize.width > 0 ? item.pixelSize : nsImg.size
                        let baseRect = fittedRect(imageSize: imgSize, in: geo.size)
                        let displayRect = CGRect(
                            x: baseRect.midX - (baseRect.width * zoom) / 2 + pan.width,
                            y: baseRect.midY - (baseRect.height * zoom) / 2 + pan.height,
                            width: baseRect.width * zoom,
                            height: baseRect.height * zoom
                        )

                        ZStack(alignment: .topLeading) {
                            Image(nsImage: nsImg)
                                .resizable()
                                .frame(width: displayRect.width, height: displayRect.height)
                                .overlay(Rectangle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1))
                                .shadow(color: .black.opacity(0.45), radius: 18, y: 8)
                                .position(x: displayRect.midX, y: displayRect.midY)

                            // Existing Shapes Overlay
                            shapesCanvas(for: item, imgSize: imgSize, displayRect: displayRect)

                            // Draft Rectangle Preview
                            if let s = dragRectStart, let c = dragRectCurrent {
                                let p1 = imageToView(s, imgSize: imgSize, displayRect: displayRect)
                                let p2 = imageToView(c, imgSize: imgSize, displayRect: displayRect)
                                let r = CGRect(x: min(p1.x, p2.x), y: min(p1.y, p2.y), width: abs(p2.x - p1.x), height: abs(p2.y - p1.y))
                                Rectangle()
                                    .fill(accent.opacity(0.16))
                                    .overlay(Rectangle().strokeBorder(accent, style: StrokeStyle(lineWidth: 2, dash: [5, 4])))
                                    .frame(width: max(1, r.width), height: max(1, r.height))
                                    .position(x: r.midX, y: r.midY)
                            }

                            // Draft Polygon Preview
                            if !annotator.draftPolygonPoints.isEmpty {
                                let viewPts = annotator.draftPolygonPoints.map { imageToView($0, imgSize: imgSize, displayRect: displayRect) }
                                Path { path in
                                    guard let first = viewPts.first else { return }
                                    path.move(to: first)
                                    for pt in viewPts.dropFirst() { path.addLine(to: pt) }
                                }
                                .stroke(accent, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))

                                ForEach(Array(viewPts.enumerated()), id: \.offset) { idx, pt in
                                    Circle()
                                        .fill(idx == 0 ? Color.green : accent)
                                        .frame(width: idx == 0 ? 10 : 7, height: idx == 0 ? 10 : 7)
                                        .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                                        .position(pt)
                                }
                            }
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                        .contentShape(Rectangle())
                        .gesture(canvasGesture(item: item, imgSize: imgSize, displayRect: displayRect))
                    }
                    .clipped()
                } else {
                    Text(store.L.t("no_folder"))
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.35))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // Polygon finish floating pill
                if !annotator.draftPolygonPoints.isEmpty, let item = currentItem {
                    HStack(spacing: 10) {
                        Text("多边形顶点: \(annotator.draftPolygonPoints.count)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white)
                            .monospacedDigit()
                        Button("闭合完成") { annotator.finishDraftPolygon(for: item) }
                            .buttonStyle(.borderedProminent)
                            .tint(accent)
                            .controlSize(.mini)
                            .disabled(annotator.draftPolygonPoints.count < 3)
                        Button("取消") { annotator.cancelDraftPolygon() }
                            .buttonStyle(.bordered)
                            .controlSize(.mini)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.78))
                    .overlay(Capsule().stroke(accent.opacity(0.5), lineWidth: 1))
                    .clipShape(Capsule())
                    .padding(.bottom, 52)
                }

                // Bottom Darkroom Navigation HUD
                if let item = currentItem {
                    let posInFiltered = store.filteredItems.firstIndex(where: { $0.id == item.id }).map { $0 + 1 } ?? 0
                    let count = annotator.shapeCount(for: item.imageURL)
                    HStack(spacing: 12) {
                        Button {
                            annotator.cancelDraftPolygon()
                            store.stepSelection(delta: -1)
                        } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white.opacity(store.filteredItems.count > 1 ? 0.9 : 0.25))
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(store.filteredItems.count <= 1)

                        Text(item.filename)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.92))
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 200)

                        if item.pixelSize.width > 0 {
                            Text("\(Int(item.pixelSize.width))×\(Int(item.pixelSize.height))")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                                .monospacedDigit()
                        }

                        Text("\(count) 个标注")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(accent)
                            .monospacedDigit()

                        if posInFiltered > 0 {
                            Text("\(posInFiltered) / \(store.filteredItems.count)")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.55))
                                .monospacedDigit()
                        }

                        Button {
                            annotator.cancelDraftPolygon()
                            store.stepSelection(delta: 1)
                        } label: {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white.opacity(store.filteredItems.count > 1 ? 0.9 : 0.25))
                                .frame(width: 24, height: 24)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(store.filteredItems.count <= 1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.68))
                    .overlay(Capsule().stroke(Color.white.opacity(0.12), lineWidth: 1))
                    .clipShape(Capsule())
                    .padding(.bottom, 12)
                }
            }
            .onChange(of: store.currentId) { _ in
                zoom = 1.0
                pan = .zero
                lastPan = .zero
                annotator.selectedShapeId = nil
                annotator.cancelDraftPolygon()
            }
        }
    }

    // MARK: Top Annotation Tool Strip
    private var annotationToolbar: some View {
        HStack(spacing: 10) {
            // Tool pills
            HStack(spacing: 3) {
                toolBtn(.select, tip: "选择/移动 (V)")
                toolBtn(.rectangle, tip: "矩形框 (R)")
                toolBtn(.polygon, tip: "多边形 (P)")
                toolBtn(.point, tip: "关键点 (K)")
            }
            .padding(3)
            .background(bgInput)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            Rectangle().fill(Color.white.opacity(0.10)).frame(width: 1, height: 16)

            // Active drawing class indicator
            HStack(spacing: 6) {
                Circle()
                    .fill(annotator.color(for: annotator.activeLabel))
                    .frame(width: 8, height: 8)
                TextField("类别名…", text: $annotator.activeLabel)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.white)
                    .frame(width: 110)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(bgInput)
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.white.opacity(0.11), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))

            Spacer()

            // Zoom controls
            HStack(spacing: 4) {
                Button { zoom = max(0.5, zoom - 0.25) } label: {
                    Image(systemName: "minus.magnifyingglass").font(.system(size: 11.5))
                        .frame(width: 24, height: 22)
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.75))

                Text("\(Int(round(zoom * 100)))%")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.8))
                    .monospacedDigit()
                    .frame(width: 40)

                Button { zoom = min(6.0, zoom + 0.25) } label: {
                    Image(systemName: "plus.magnifyingglass").font(.system(size: 11.5))
                        .frame(width: 24, height: 22)
                }
                .buttonStyle(.plain)
                .foregroundColor(.white.opacity(0.75))

                Button {
                    zoom = 1.0
                    pan = .zero
                    lastPan = .zero
                } label: {
                    Text("适配")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(bgElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            if let item = currentItem, annotator.canUndo(for: item.imageURL) {
                Button { annotator.undo(for: item) } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.system(size: 11.5))
                        .foregroundColor(.white.opacity(0.85))
                        .frame(width: 26, height: 22)
                        .background(bgElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("撤销上一步标注")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(bgChrome)
    }

    @ViewBuilder
    private func toolBtn(_ tool: AnnotationTool, tip: String) -> some View {
        let active = annotator.activeTool == tool
        Button {
            if tool != .polygon { annotator.cancelDraftPolygon() }
            annotator.activeTool = tool
        } label: {
            Image(systemName: tool.icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(active ? .white : .white.opacity(0.5))
                .frame(width: 28, height: 24)
                .background(active ? accent : Color.clear)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .help(tip)
    }

    // MARK: Rendered Shapes Overlay
    @ViewBuilder
    private func shapesCanvas(for item: DatasetItem, imgSize: CGSize, displayRect: CGRect) -> some View {
        let shapes = annotator.shapes(for: item.imageURL).filter(\.visible)
        ForEach(shapes) { shape in
            let col = annotator.color(for: shape.label)
            let isSel = annotator.selectedShapeId == shape.id
            let viewPts = shape.points.map { imageToView($0, imgSize: imgSize, displayRect: displayRect) }

            Group {
                if shape.shapeType == .rectangle, viewPts.count >= 2 {
                    let r = CGRect(
                        x: min(viewPts[0].x, viewPts[1].x),
                        y: min(viewPts[0].y, viewPts[1].y),
                        width: abs(viewPts[1].x - viewPts[0].x),
                        height: abs(viewPts[1].y - viewPts[0].y)
                    )
                    ZStack(alignment: .topLeading) {
                        Rectangle()
                            .fill(col.opacity(isSel ? 0.24 : 0.12))
                            .overlay(Rectangle().strokeBorder(col, lineWidth: isSel ? 2.5 : 1.7))
                            .frame(width: max(2, r.width), height: max(2, r.height))
                            .position(x: r.midX, y: r.midY)

                        // Label pill
                        Text(shape.label)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(col.opacity(0.92))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .position(x: r.minX + 26, y: max(10, r.minY - 10))

                        if isSel {
                            ForEach(Array(viewPts.enumerated()), id: \.offset) { _, pt in
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 9, height: 9)
                                    .overlay(Circle().stroke(col, lineWidth: 2))
                                    .position(pt)
                            }
                        }
                    }
                } else if shape.shapeType == .polygon, viewPts.count >= 3 {
                    ZStack(alignment: .topLeading) {
                        Path { path in
                            path.move(to: viewPts[0])
                            for pt in viewPts.dropFirst() { path.addLine(to: pt) }
                            path.closeSubpath()
                        }
                        .fill(col.opacity(isSel ? 0.26 : 0.14))

                        Path { path in
                            path.move(to: viewPts[0])
                            for pt in viewPts.dropFirst() { path.addLine(to: pt) }
                            path.closeSubpath()
                        }
                        .stroke(col, lineWidth: isSel ? 2.5 : 1.7)

                        if let first = viewPts.first {
                            Text(shape.label)
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(col.opacity(0.92))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .position(x: first.x + 24, y: max(10, first.y - 12))
                        }

                        if isSel {
                            ForEach(Array(viewPts.enumerated()), id: \.offset) { _, pt in
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 8, height: 8)
                                    .overlay(Circle().stroke(col, lineWidth: 2))
                                    .position(pt)
                            }
                        }
                    }
                } else if shape.shapeType == .point, let pt = viewPts.first {
                    ZStack {
                        Circle()
                            .fill(col)
                            .frame(width: isSel ? 12 : 9, height: isSel ? 12 : 9)
                            .overlay(Circle().stroke(Color.white, lineWidth: 2))
                            .position(pt)
                        Text(shape.label)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(col.opacity(0.9))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .position(x: pt.x + 22, y: max(10, pt.y - 12))
                    }
                }
            }
        }
    }

    // MARK: Coordinate Math & Gestures
    private func fittedRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        let padW = max(40, container.width - 40)
        let padH = max(40, container.height - 84)
        let scale = min(padW / max(1, imageSize.width), padH / max(1, imageSize.height))
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(x: (container.width - w) / 2, y: (container.height - 44 - h) / 2, width: w, height: h)
    }

    private func imageToView(_ pt: AnnotationPoint, imgSize: CGSize, displayRect: CGRect) -> CGPoint {
        let nx = pt.x / max(1, Double(imgSize.width))
        let ny = pt.y / max(1, Double(imgSize.height))
        return CGPoint(
            x: displayRect.minX + CGFloat(nx) * displayRect.width,
            y: displayRect.minY + CGFloat(ny) * displayRect.height
        )
    }

    private func viewToImage(_ pt: CGPoint, imgSize: CGSize, displayRect: CGRect) -> AnnotationPoint {
        let nx = Double((pt.x - displayRect.minX) / max(1, displayRect.width))
        let ny = Double((pt.y - displayRect.minY) / max(1, displayRect.height))
        return AnnotationPoint(
            x: min(Double(imgSize.width), max(0, nx * Double(imgSize.width))),
            y: min(Double(imgSize.height), max(0, ny * Double(imgSize.height)))
        )
    }

    private func canvasGesture(item: DatasetItem, imgSize: CGSize, displayRect: CGRect) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let isOptionPan = NSEvent.modifierFlags.contains(.option)
                if isOptionPan {
                    isPanning = true
                    dragRectStart = nil
                    dragRectCurrent = nil
                    pan = CGSize(width: lastPan.width + value.translation.width, height: lastPan.height + value.translation.height)
                    return
                }

                let startImg = viewToImage(value.startLocation, imgSize: imgSize, displayRect: displayRect)
                let curImg = viewToImage(value.location, imgSize: imgSize, displayRect: displayRect)

                switch annotator.activeTool {
                case .rectangle:
                    if dragRectStart == nil { dragRectStart = startImg }
                    dragRectCurrent = curImg

                case .select:
                    if draggingShapeId == nil && dragStartImgPoint == nil {
                        // Hit-test vertices of selected shape first, then shapes
                        let shapes = annotator.shapes(for: item.imageURL).filter(\.visible)
                        if let selId = annotator.selectedShapeId,
                           let sel = shapes.first(where: { $0.id == selId }) {
                            for (vIdx, p) in sel.points.enumerated() {
                                let vp = imageToView(p, imgSize: imgSize, displayRect: displayRect)
                                if hypot(vp.x - value.startLocation.x, vp.y - value.startLocation.y) <= 12 {
                                    draggingShapeId = sel.id
                                    draggingVertexIndex = vIdx
                                    dragOriginPoints = sel.points
                                    dragStartImgPoint = startImg
                                    hasPushedDragUndo = false
                                    didMutateShapeInDrag = false
                                    return
                                }
                            }
                        }
                        // Hit-test shape bodies (reverse order = top-most first)
                        for s in shapes.reversed() {
                            if hitTest(shape: s, viewPoint: value.startLocation, imgSize: imgSize, displayRect: displayRect) {
                                annotator.selectedShapeId = s.id
                                draggingShapeId = s.id
                                draggingVertexIndex = nil
                                dragOriginPoints = s.points
                                dragStartImgPoint = startImg
                                hasPushedDragUndo = false
                                didMutateShapeInDrag = false
                                return
                            }
                        }
                        annotator.selectedShapeId = nil
                        dragStartImgPoint = startImg
                    } else if let sid = draggingShapeId,
                              let originStart = dragStartImgPoint,
                              var shape = annotator.shapes(for: item.imageURL).first(where: { $0.id == sid }) {
                        if !hasPushedDragUndo {
                            annotator.beginInteractiveEdit(for: item.imageURL)
                            hasPushedDragUndo = true
                        }
                        if let vIdx = draggingVertexIndex, vIdx < shape.points.count {
                            shape.points[vIdx] = curImg
                        } else {
                            let W = Double(imgSize.width)
                            let H = Double(imgSize.height)
                            let minX = dragOriginPoints.map(\.x).min() ?? 0
                            let maxX = dragOriginPoints.map(\.x).max() ?? W
                            let minY = dragOriginPoints.map(\.y).min() ?? 0
                            let maxY = dragOriginPoints.map(\.y).max() ?? H
                            let dx = min(W - maxX, max(-minX, curImg.x - originStart.x))
                            let dy = min(H - maxY, max(-minY, curImg.y - originStart.y))
                            shape.points = dragOriginPoints.map {
                                AnnotationPoint(x: $0.x + dx, y: $0.y + dy)
                            }
                        }
                        didMutateShapeInDrag = true
                        annotator.updateShape(shape, in: item, recordUndo: false, saveImmediately: false)
                    }

                case .polygon, .point:
                    break
                }
            }
            .onEnded { value in
                if isPanning {
                    lastPan = pan
                    isPanning = false
                    dragRectStart = nil
                    dragRectCurrent = nil
                    return
                }
                let endImg = viewToImage(value.location, imgSize: imgSize, displayRect: displayRect)
                let lbl = annotator.activeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                let safeLabel = lbl.isEmpty ? "object" : lbl

                switch annotator.activeTool {
                case .rectangle:
                    if let s = dragRectStart, let c = dragRectCurrent {
                        let minX = min(s.x, c.x), maxX = max(s.x, c.x)
                        let minY = min(s.y, c.y), maxY = max(s.y, c.y)
                        if (maxX - minX) >= 4 && (maxY - minY) >= 4 {
                            let shape = AnnotationShape(
                                label: safeLabel,
                                shapeType: .rectangle,
                                points: [AnnotationPoint(x: minX, y: minY), AnnotationPoint(x: maxX, y: maxY)]
                            )
                            annotator.addShape(shape, to: item)
                        }
                    }
                    dragRectStart = nil
                    dragRectCurrent = nil

                case .polygon:
                    if let first = annotator.draftPolygonPoints.first, annotator.draftPolygonPoints.count >= 3 {
                        let firstView = imageToView(first, imgSize: imgSize, displayRect: displayRect)
                        if hypot(firstView.x - value.location.x, firstView.y - value.location.y) <= 14 {
                            annotator.finishDraftPolygon(for: item)
                            return
                        }
                    }
                    annotator.draftPolygonPoints.append(endImg)

                case .point:
                    let shape = AnnotationShape(label: safeLabel, shapeType: .point, points: [endImg])
                    annotator.addShape(shape, to: item)

                case .select:
                    if didMutateShapeInDrag {
                        annotator.save(for: item)
                    }
                    draggingShapeId = nil
                    draggingVertexIndex = nil
                    dragOriginPoints = []
                    dragStartImgPoint = nil
                    hasPushedDragUndo = false
                    didMutateShapeInDrag = false
                }
            }
    }

    private func hitTest(shape: AnnotationShape, viewPoint: CGPoint, imgSize: CGSize, displayRect: CGRect) -> Bool {
        let viewPts = shape.points.map { imageToView($0, imgSize: imgSize, displayRect: displayRect) }
        switch shape.shapeType {
        case .rectangle:
            guard viewPts.count >= 2 else { return false }
            let r = CGRect(
                x: min(viewPts[0].x, viewPts[1].x) - 4,
                y: min(viewPts[0].y, viewPts[1].y) - 4,
                width: abs(viewPts[1].x - viewPts[0].x) + 8,
                height: abs(viewPts[1].y - viewPts[0].y) + 8
            )
            return r.contains(viewPoint)
        case .point:
            guard let pt = viewPts.first else { return false }
            return hypot(pt.x - viewPoint.x, pt.y - viewPoint.y) <= 14
        case .polygon:
            guard viewPts.count >= 3 else { return false }
            let path = CGMutablePath()
            path.move(to: viewPts[0])
            for pt in viewPts.dropFirst() { path.addLine(to: pt) }
            path.closeSubpath()
            return path.contains(viewPoint)
        }
    }
}

// MARK: - Right Inspector for Annotate Mode

struct AnnotateInspectorView: View {
    @ObservedObject var store: TagCraftStore
    @ObservedObject var annotator: AnnotationManager

    @State private var editingShapeId: UUID? = nil
    @State private var editingLabelText: String = ""

    private let bgSidebar = Color(red: 0.082, green: 0.088, blue: 0.106)
    private let bgChrome = Color(red: 0.098, green: 0.106, blue: 0.129)
    private let bgElevated = Color(red: 0.125, green: 0.135, blue: 0.165)
    private let bgInput = Color(red: 0.067, green: 0.073, blue: 0.090)
    private let strokeSubtle = Color.white.opacity(0.075)
    private let strokeInput = Color.white.opacity(0.11)
    private let accent = Color(red: 0.96, green: 0.56, blue: 0.24)

    private var currentItem: DatasetItem? {
        guard let idx = store.currentIndex else { return nil }
        return store.items[idx]
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                tabPill("标注对象", icon: "square.on.square", active: annotator.rightTab == 0) { annotator.rightTab = 0 }
                tabPill("AI 检测与导出", icon: "viewfinder", active: annotator.rightTab == 1) { annotator.rightTab = 1 }
            }
            .padding(4)
            .background(bgInput)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(bgChrome)

            Rectangle().fill(strokeSubtle).frame(height: 1)

            if annotator.rightTab == 0 {
                objectsTab
            } else {
                aiAndExportTab
            }
        }
        .background(bgSidebar)
    }

    @ViewBuilder
    private func tabPill(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(title).font(.system(size: 11.5, weight: active ? .semibold : .medium)).lineLimit(1)
            }
            .foregroundColor(active ? .white : .white.opacity(0.55))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(active ? bgElevated : Color.clear)
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(active ? Color.white.opacity(0.11) : Color.clear, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var objectsTab: some View {
        VStack(spacing: 0) {
            // Quick class chips
            if !annotator.allKnownClasses.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text("数据集类别（点选切换画笔）")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.5))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(annotator.allKnownClasses, id: \.label) { entry in
                                let col = annotator.color(for: entry.label)
                                let isActive = annotator.activeLabel == entry.label
                                Button {
                                    annotator.activeLabel = entry.label
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle().fill(col).frame(width: 7, height: 7)
                                        Text(entry.label).font(.system(size: 11, weight: .medium))
                                        Text("\(entry.count)")
                                            .font(.system(size: 10))
                                            .foregroundColor(.white.opacity(0.55))
                                            .monospacedDigit()
                                    }
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(isActive ? col.opacity(0.28) : bgElevated)
                                    .overlay(Capsule().stroke(isActive ? col : Color.white.opacity(0.1), lineWidth: 1))
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(12)
                Rectangle().fill(strokeSubtle).frame(height: 1)
            }

            // Current image shapes list
            ScrollView {
                if let item = currentItem {
                    let shapes = annotator.shapes(for: item.imageURL)
                    if shapes.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "rectangle.dashed")
                                .font(.system(size: 24))
                                .foregroundColor(.white.opacity(0.22))
                            Text("当前图暂无标注")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.white.opacity(0.45))
                            Text("在画布上拖动画框，或使用右侧 AI 自动检测")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.32))
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 44)
                        .padding(.horizontal, 16)
                    } else {
                        LazyVStack(spacing: 5) {
                            ForEach(shapes) { shape in
                                let col = annotator.color(for: shape.label)
                                let isSel = annotator.selectedShapeId == shape.id

                                HStack(spacing: 8) {
                                    Circle().fill(col).frame(width: 8, height: 8)
                                    Image(systemName: shape.shapeType == .rectangle ? "rectangle" : (shape.shapeType == .polygon ? "pentagon" : "scope"))
                                        .font(.system(size: 10.5))
                                        .foregroundColor(.white.opacity(0.5))

                                    if editingShapeId == shape.id {
                                        TextField("", text: $editingLabelText)
                                            .textFieldStyle(.plain)
                                            .font(.system(size: 12))
                                            .foregroundColor(.white)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(bgInput)
                                            .clipShape(RoundedRectangle(cornerRadius: 5))
                                            .onSubmit {
                                                annotator.renameShape(shape.id, newLabel: editingLabelText, in: item)
                                                editingShapeId = nil
                                            }
                                    } else {
                                        Text(shape.label)
                                            .font(.system(size: 12, weight: isSel ? .semibold : .regular))
                                            .foregroundColor(shape.visible ? .white.opacity(0.92) : .white.opacity(0.35))
                                            .lineLimit(1)
                                            .onTapGesture(count: 2) {
                                                editingShapeId = shape.id
                                                editingLabelText = shape.label
                                            }
                                    }

                                    Spacer()

                                    Button {
                                        annotator.toggleVisibility(shape.id, in: item)
                                    } label: {
                                        Image(systemName: shape.visible ? "eye" : "eye.slash")
                                            .font(.system(size: 10.5))
                                            .foregroundColor(.white.opacity(shape.visible ? 0.5 : 0.25))
                                    }
                                    .buttonStyle(.plain)

                                    Button {
                                        annotator.deleteShape(shape.id, from: item)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 10.5))
                                            .foregroundColor(.white.opacity(0.35))
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(isSel ? bgElevated : Color.white.opacity(0.025))
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(isSel ? col.opacity(0.65) : Color.clear, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .contentShape(Rectangle())
                                .onTapGesture { annotator.selectedShapeId = shape.id }
                            }
                        }
                        .padding(12)
                    }
                }
            }
        }
    }

    private var aiAndExportTab: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Card 1: Zero-Dependency Vision LLM Auto-Detect
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "viewfinder.circle").font(.system(size: 12, weight: .semibold)).foregroundColor(accent)
                            Text("AI 自动画框检测").font(.system(size: 12, weight: .semibold)).foregroundColor(.white.opacity(0.92))
                            Spacer()
                            Text(store.aiModel)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.white.opacity(0.45))
                                .lineLimit(1)
                        }

                        Text("复用当前视觉模型（如 Qwen2.5-VL / GPT-4o）自动输出 2D 边界框并实时写入同名 .json。")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.5))

                        VStack(alignment: .leading, spacing: 4) {
                            Text("目标类别（逗号分隔，留空自动检测主体）")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.55))
                            TextField("例如: person, dog, car", text: $annotator.detectClassesInput)
                                .textFieldStyle(.plain)
                                .font(.system(size: 12))
                                .foregroundColor(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(bgInput)
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(strokeInput, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }

                        Toggle("覆盖当前图已有标注", isOn: $annotator.detectOverwrite)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 11.5))
                            .foregroundColor(.white.opacity(0.75))

                        if annotator.isRunningDetect {
                            ProgressView(value: annotator.detectProgressFraction).tint(accent)
                            Text(annotator.detectProgressText)
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.6))
                                .lineLimit(1)
                            Button("停止检测") { annotator.stopDetect() }
                                .buttonStyle(.bordered)
                                .tint(.red)
                                .frame(maxWidth: .infinity)
                        } else {
                            if !annotator.detectProgressText.isEmpty {
                                Text(annotator.detectProgressText)
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.55))
                                    .lineLimit(1)
                            }
                            HStack(spacing: 8) {
                                Button("检测当前图") {
                                    if let item = currentItem {
                                        annotator.runAIDetect(on: [item], store: store)
                                    }
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .frame(maxWidth: .infinity)
                                .disabled(currentItem == nil)

                                Button("批量 AI 检测") {
                                    let ids = store.targetBatchIds
                                    let targets = store.items.filter { ids.contains($0.id) }
                                    annotator.runAIDetect(on: targets, store: store)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(accent)
                                .controlSize(.small)
                                .frame(maxWidth: .infinity)
                                .disabled(store.items.isEmpty)
                            }
                        }
                    }
                    .padding(14)
                    .background(bgElevated.opacity(0.72))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(strokeSubtle, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    // Card 2: Format Interop (LabelMe / YOLO / COCO)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11.5, weight: .semibold)).foregroundColor(accent)
                            Text("数据集格式互通").font(.system(size: 12, weight: .semibold)).foregroundColor(.white.opacity(0.92))
                        }

                        Text("每张图已自动实时读写同名 .json（100% 兼容标准 LabelMe JSON 格式，不会覆盖 .txt 文本标签）。")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.5))

                        Button {
                            annotator.exportYOLOPanel(items: store.items, store: store)
                        } label: {
                            Label("导出 YOLO (.txt + classes.txt)", systemImage: "square.and.arrow.up")
                                .font(.system(size: 11.5, weight: .medium))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            annotator.exportCOCOPanel(items: store.items, store: store)
                        } label: {
                            Label("导出 COCO (annotations.json)", systemImage: "doc.badge.arrow.up")
                                .font(.system(size: 11.5, weight: .medium))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            annotator.importYOLOPanel(items: store.items, store: store)
                        } label: {
                            Label("导入 YOLO 标注到当前数据集", systemImage: "square.and.arrow.down")
                                .font(.system(size: 11.5, weight: .medium))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(14)
                    .background(bgElevated.opacity(0.72))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(strokeSubtle, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .padding(14)
            }
        }
    }
}
