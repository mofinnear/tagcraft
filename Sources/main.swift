import AppKit
import CoreImage
import Foundation
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

let TAGCRAFT_VERSION = "1.1.1"

let DATASET_IMAGE_EXTS: Set<String> = [
    "png", "jpg", "jpeg", "webp", "heic", "heif", "bmp", "tiff", "tif", "gif", "avif", "jxl"
]

// MARK: - Localization (Auto / EN / 简体中文 / 繁體中文 / 日本語 / 한국어)

enum TagLang: String, CaseIterable, Identifiable {
    case auto = "auto", en = "en", zhHans = "zh-Hans", zhHant = "zh-Hant", ja = "ja", ko = "ko"
    var id: String { rawValue }
    var label: String {
        switch self {
        case .auto: return "Auto / 自动"
        case .en: return "English"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .ja: return "日本語"
        case .ko: return "한국어"
        }
    }
    var resolved: TagLang {
        if self != .auto { return self }
        let p = Locale.preferredLanguages.first?.lowercased() ?? "en"
        if p.hasPrefix("zh-hant") || p.hasPrefix("zh-tw") || p.hasPrefix("zh-hk") { return .zhHant }
        if p.hasPrefix("zh") { return .zhHans }
        if p.hasPrefix("ja") { return .ja }
        if p.hasPrefix("ko") { return .ko }
        return .en
    }
}

struct TL {
    let lang: TagLang
    private var r: TagLang { lang.resolved }
    func t(_ k: String) -> String {
        let m: [TagLang: [String: String]] = [
            .en: [
                "open_folder": "Open Dataset…",
                "drop_title": "Drop a Dataset Folder Here",
                "drop_sub": "Automatically pairs images with same-name .txt caption files · Atomic auto-save",
                "search_images": "Filter images or tags…",
                "filter_all": "All",
                "filter_tagged": "Tagged",
                "filter_untagged": "Untagged",
                "select_all": "Select All",
                "clear_sel": "Clear",
                "tags_title": "Image Tags",
                "add_tag_ph": "Add tag and press Return…",
                "raw_caption": "Raw .txt Caption",
                "tab_tags": "Tags",
                "tab_batch": "Batch",
                "tab_ai": "AI Caption",
                "mode_chips": "Chips",
                "mode_raw": "Raw .txt",
                "no_tags_hint": "No tags yet — type below or run AI Caption",
                "scope_label": "Target Scope",
                "card_trigger": "Trigger & Tag Injection",
                "card_find_replace": "Find & Replace",
                "card_cleanup": "Cleanup & Order",
                "card_ai_conn": "Model Connection",
                "card_ai_rules": "Caption Rules",
                "conn_details": "Endpoint & Key",
                "search_tags": "Filter all tags…",
                "batch_ops": "Batch Operations",
                "scope_selected": "Selected (%d)",
                "scope_filtered": "Filtered (%d)",
                "trigger_ph": "Trigger word / tag…",
                "btn_prepend": "Prepend",
                "btn_append": "Append",
                "find_ph": "Find text / regex…",
                "replace_ph": "Replace with…",
                "use_regex": "Regex",
                "btn_replace": "Replace",
                "btn_dedup": "Deduplicate",
                "btn_sort": "Sort A-Z",
                "btn_undo_batch": "Undo Batch",
                "ai_provider": "Backend",
                "ai_endpoint": "API Endpoint",
                "ai_model": "Vision Model",
                "ai_key": "API Key (optional for local)",
                "ai_style": "Caption Style",
                "ai_write_mode": "Write Mode",
                "ai_prompt": "Instruction Prompt",
                "ai_run_one": "Caption Current",
                "ai_run_batch": "Batch Caption",
                "ai_stop": "Stop",
                "saved": "Saved",
                "mode_caption": "Caption",
                "mode_annotate": "Annotate",
                "images_count": "%d images · %d selected",
                "no_folder": "No dataset loaded",
            ],
            .zhHans: [
                "open_folder": "打开数据集…",
                "drop_title": "拖入训练图集文件夹开始打标",
                "drop_sub": "自动配对同名 .txt 标签文件 · 实时原子保存 · 零锁死纯文本",
                "search_images": "按文件名或标签筛选…",
                "filter_all": "全部",
                "filter_tagged": "已打标",
                "filter_untagged": "未打标",
                "select_all": "全选",
                "clear_sel": "取消",
                "tags_title": "当前图标签",
                "add_tag_ph": "输入新标签后回车添加…",
                "raw_caption": "原始 .txt 文本",
                "tab_tags": "词频",
                "tab_batch": "批量",
                "tab_ai": "AI 反推",
                "mode_chips": "标签芯片",
                "mode_raw": "原文 .txt",
                "no_tags_hint": "暂无标签 — 在下方输入添加，或使用右侧 AI 反推",
                "scope_label": "作用范围",
                "card_trigger": "触发词 / 批量加标",
                "card_find_replace": "查找与替换",
                "card_cleanup": "整理与清理",
                "card_ai_conn": "模型连接",
                "card_ai_rules": "打标规则",
                "conn_details": "接口与密钥配置",
                "search_tags": "筛选全局标签…",
                "batch_ops": "批量处理",
                "scope_selected": "已选 (%d)",
                "scope_filtered": "当前筛选 (%d)",
                "trigger_ph": "触发词或标签…",
                "btn_prepend": "前置",
                "btn_append": "追加",
                "find_ph": "查找内容 / 正则…",
                "replace_ph": "替换为…",
                "use_regex": "正则",
                "btn_replace": "批量替换",
                "btn_dedup": "去重清理",
                "btn_sort": "字母排序",
                "btn_undo_batch": "撤销批量",
                "ai_provider": "模型通道",
                "ai_endpoint": "接口地址",
                "ai_model": "视觉模型名",
                "ai_key": "API Key（本机可留空）",
                "ai_style": "打标风格",
                "ai_write_mode": "写入方式",
                "ai_prompt": "提示词指令",
                "ai_run_one": "打标当前图",
                "ai_run_batch": "批量 AI 打标",
                "ai_stop": "停止",
                "saved": "已实时保存",
                "mode_caption": "打标",
                "mode_annotate": "标注",
                "images_count": "共 %d 张 · 已选 %d 张",
                "no_folder": "尚未打开数据集",
            ],
            .zhHant: [
                "open_folder": "開啟資料集…",
                "drop_title": "拖入訓練圖集資料夾開始打標",
                "drop_sub": "自動配對同名 .txt 標籤檔 · 即時原子儲存",
                "search_images": "依檔名或標籤篩選…",
                "filter_all": "全部",
                "filter_tagged": "已打標",
                "filter_untagged": "未打標",
                "select_all": "全選",
                "clear_sel": "取消",
                "tags_title": "目前圖片標籤",
                "add_tag_ph": "輸入新標籤按 Enter 新增…",
                "raw_caption": "原始 .txt 文字",
                "tab_tags": "詞頻",
                "tab_batch": "批次",
                "tab_ai": "AI 反推",
                "mode_chips": "標籤晶片",
                "mode_raw": "原文 .txt",
                "no_tags_hint": "尚無標籤 — 在下方輸入新增，或使用右側 AI 反推",
                "scope_label": "作用範圍",
                "card_trigger": "觸發詞 / 批次加標",
                "card_find_replace": "尋找與取代",
                "card_cleanup": "整理與清理",
                "card_ai_conn": "模型連線",
                "card_ai_rules": "打標規則",
                "conn_details": "介面與金鑰設定",
                "search_tags": "篩選全域標籤…",
                "batch_ops": "批次處理",
                "scope_selected": "已選 (%d)",
                "scope_filtered": "目前篩選 (%d)",
                "trigger_ph": "觸發詞或標籤…",
                "btn_prepend": "前置",
                "btn_append": "追加",
                "find_ph": "尋找內容 / 正規…",
                "replace_ph": "取代為…",
                "use_regex": "正規",
                "btn_replace": "批次取代",
                "btn_dedup": "去重清理",
                "btn_sort": "字母排序",
                "btn_undo_batch": "復原批次",
                "ai_provider": "模型通道",
                "ai_endpoint": "介面網址",
                "ai_model": "視覺模型名",
                "ai_key": "API Key（本機可留空）",
                "ai_style": "打標風格",
                "ai_write_mode": "寫入方式",
                "ai_prompt": "提示詞指令",
                "ai_run_one": "打標目前圖",
                "ai_run_batch": "批次 AI 打標",
                "ai_stop": "停止",
                "saved": "已即時儲存",
                "mode_caption": "打標",
                "mode_annotate": "標註",
                "images_count": "共 %d 張 · 已選 %d 張",
                "no_folder": "尚未開啟資料集",
            ],
            .ja: [
                "open_folder": "フォルダを開く…",
                "drop_title": "データセットフォルダをドロップ",
                "drop_sub": "画像と同名 .txt キャプションを自動ペアリング・即時保存",
                "search_images": "画像名・タグで絞り込み…",
                "filter_all": "すべて",
                "filter_tagged": "タグ済",
                "filter_untagged": "未タグ",
                "select_all": "全選択",
                "clear_sel": "解除",
                "tags_title": "画像のタグ",
                "add_tag_ph": "タグを入力して Enter…",
                "raw_caption": "テキスト (.txt)",
                "tab_tags": "タグ頻度",
                "tab_batch": "一括編集",
                "tab_ai": "AI 生成",
                "mode_chips": "チップ",
                "mode_raw": "原文 .txt",
                "no_tags_hint": "タグがありません — 下から追加するか AI 生成を実行",
                "scope_label": "対象範囲",
                "card_trigger": "トリガーワード追加",
                "card_find_replace": "検索と置換",
                "card_cleanup": "整理・クリーニング",
                "card_ai_conn": "モデル接続",
                "card_ai_rules": "生成ルール",
                "conn_details": "エンドポイントとキー",
                "search_tags": "全タグを検索…",
                "batch_ops": "一括操作",
                "scope_selected": "選択中 (%d)",
                "scope_filtered": "表示中 (%d)",
                "trigger_ph": "トリガーワード…",
                "btn_prepend": "先頭に追加",
                "btn_append": "末尾に追加",
                "find_ph": "検索 / 正規表現…",
                "replace_ph": "置換後…",
                "use_regex": "正規表現",
                "btn_replace": "一括置換",
                "btn_dedup": "重複削除",
                "btn_sort": "A-Z 整列",
                "btn_undo_batch": "一括を戻す",
                "ai_provider": "バックエンド",
                "ai_endpoint": "API エンドポイント",
                "ai_model": "モデル名",
                "ai_key": "API Key（ローカル不要）",
                "ai_style": "出力スタイル",
                "ai_write_mode": "書き込み方式",
                "ai_prompt": "プロンプト",
                "ai_run_one": "現在の画像を生成",
                "ai_run_batch": "一括 AI 生成",
                "ai_stop": "停止",
                "saved": "保存済",
                "mode_caption": "タグ付け",
                "mode_annotate": "アノテーション",
                "images_count": "%d 枚 · %d 枚選択",
                "no_folder": "フォルダ未選択",
            ],
            .ko: [
                "open_folder": "데이터셋 열기…",
                "drop_title": "데이터셋 폴더를 여기에 드롭",
                "drop_sub": "이미지와 동일 이름의 .txt 캡션 자동 매칭 · 실시간 저장",
                "search_images": "파일명 또는 태그 검색…",
                "filter_all": "전체",
                "filter_tagged": "태그됨",
                "filter_untagged": "미태그",
                "select_all": "전체 선택",
                "clear_sel": "해제",
                "tags_title": "이미지 태그",
                "add_tag_ph": "태그 입력 후 Enter…",
                "raw_caption": "원본 .txt 캡션",
                "tab_tags": "태그 빈도",
                "tab_batch": "일괄 편집",
                "tab_ai": "AI 태깅",
                "mode_chips": "태그 칩",
                "mode_raw": "원본 .txt",
                "no_tags_hint": "태그가 없습니다 — 아래에 입력하거나 AI 태깅 실행",
                "scope_label": "적용 범위",
                "card_trigger": "트리거 워드 추가",
                "card_find_replace": "찾기 및 바꾸기",
                "card_cleanup": "정리 및 정렬",
                "card_ai_conn": "모델 연결",
                "card_ai_rules": "태깅 규칙",
                "conn_details": "엔드포인트 및 키",
                "search_tags": "전체 태그 필터…",
                "batch_ops": "일괄 작업",
                "scope_selected": "선택됨 (%d)",
                "scope_filtered": "필터됨 (%d)",
                "trigger_ph": "트리거 워드 / 태그…",
                "btn_prepend": "앞에 추가",
                "btn_append": "뒤에 추가",
                "find_ph": "찾기 / 정규식…",
                "replace_ph": "바꾸기…",
                "use_regex": "정규식",
                "btn_replace": "일괄 바꾸기",
                "btn_dedup": "중복 제거",
                "btn_sort": "정렬 A-Z",
                "btn_undo_batch": "일괄 실행취소",
                "ai_provider": "백엔드",
                "ai_endpoint": "API 주소",
                "ai_model": "비전 모델",
                "ai_key": "API Key (로컬 생략 가능)",
                "ai_style": "캡션 스타일",
                "ai_write_mode": "쓰기 모드",
                "ai_prompt": "프롬프트 지시",
                "ai_run_one": "현재 이미지 태깅",
                "ai_run_batch": "일괄 AI 태깅",
                "ai_stop": "중지",
                "saved": "저장됨",
                "mode_caption": "태깅",
                "mode_annotate": "어노테이션",
                "images_count": "%d개 · %d개 선택",
                "no_folder": "데이터셋 없음",
            ],
        ]
        return m[r]?[k] ?? m[.en]?[k] ?? k
    }
}

// MARK: - Models

struct DatasetItem: Identifiable {
    let id: URL
    let imageURL: URL
    let captionURL: URL
    var caption: String
    var pixelSize: CGSize
    var hasSidecarConflict: Bool = false
    var editRevision: Int = 0

    var filename: String { imageURL.lastPathComponent }

    var tags: [String] {
        Self.parseTags(caption)
    }

    static func parseTags(_ raw: String) -> [String] {
        raw.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func joinTags(_ tags: [String]) -> String {
        tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }
}

enum ImageFilterScope: String, CaseIterable, Identifiable {
    case all, tagged, untagged
    var id: String { rawValue }
}

enum BatchScope: String, CaseIterable, Identifiable {
    case selected, filtered
    var id: String { rawValue }
}

enum AIProviderPreset: String, CaseIterable, Identifiable {
    case ollama = "Ollama (Local)"
    case mlx = "MLX / LM Studio (Local)"
    case openai = "OpenAI Compatible API"
    var id: String { rawValue }

    var defaultEndpoint: String {
        switch self {
        case .ollama: return "http://127.0.0.1:11434/v1/chat/completions"
        case .mlx: return "http://127.0.0.1:8000/v1/chat/completions"
        case .openai: return "https://api.openai.com/v1/chat/completions"
        }
    }

    var defaultModel: String {
        switch self {
        case .ollama: return "qwen2.5vl:7b"
        case .mlx: return "mlx-community/Qwen2.5-VL-7B-Instruct-4bit"
        case .openai: return "gpt-4o-mini"
        }
    }
}

enum CaptionStylePreset: String, CaseIterable, Identifiable {
    case danbooru = "Danbooru Tags (EN)"
    case naturalEN = "Natural Caption (EN)"
    case naturalZH = "中文详细描述"
    var id: String { rawValue }

    var defaultPrompt: String {
        switch self {
        case .danbooru:
            return "Output concise, comma-separated Danbooru-style English tags describing the subject, clothing, pose, expression, lighting, camera angle, and background. Output ONLY the comma-separated tags with no extra commentary."
        case .naturalEN:
            return "Write a clear, detailed, objective English caption describing the subject, appearance, action, lighting, composition, and background for image model training. Output ONLY the caption paragraph."
        case .naturalZH:
            return "用清晰、客观的简体中文详细描述画面主体、服装、动作、表情、光影、构图与背景，适合图像模型训练。仅输出描述正文，不要额外解释。"
        }
    }
}

enum AIWriteMode: String, CaseIterable, Identifiable {
    case onlyUntagged = "仅未打标"
    case append = "追加末尾"
    case overwrite = "覆盖原标签"
    var id: String { rawValue }
}

// MARK: - Store & AI Auto-Caption Engine

@MainActor
final class TagCraftStore: ObservableObject {
    static let shared = TagCraftStore()

    @Published var folderURL: URL?
    @Published var items: [DatasetItem] = []
    @Published var currentId: URL?
    @Published var selectedIds: Set<URL> = []
    @Published var filterScope: ImageFilterScope = .all
    @Published var filterTag: String? = nil
    @Published var searchQuery: String = ""
    @Published var tagSearchQuery: String = ""
    @Published var rightTab: Int = 0  // 0 = Tags, 1 = Batch, 2 = AI Auto-Caption
    @Published var workspaceMode: WorkspaceMode = .caption
    let annotator = AnnotationManager()

    @Published var batchScope: BatchScope = .selected
    @Published var triggerInput: String = ""
    @Published var findInput: String = ""
    @Published var replaceInput: String = ""
    @Published var useRegex: Bool = false
    @Published var newTagInput: String = ""
    @Published var statusToast: String?
    @Published var currentPreviewImage: NSImage?
    @Published var thumbnails: [URL: NSImage] = [:]
    @Published var conflictedImageURLs: Set<URL> = []
    @Published var dirtyCaptionIds: Set<URL> = []
    @Published var captionSaveErrors: [URL: String] = [:]
    @Published var unreadableCaptionURLs: Set<URL> = []
    @Published var conflictBannerMessage: String? = nil

    // AI Auto-Caption settings (persisted)
    @Published var aiProvider: AIProviderPreset {
        didSet {
            UserDefaults.standard.set(aiProvider.rawValue, forKey: "tagcraft.aiProvider")
            aiEndpoint = aiProvider.defaultEndpoint
            aiModel = aiProvider.defaultModel
        }
    }
    @Published var aiEndpoint: String {
        didSet { UserDefaults.standard.set(aiEndpoint, forKey: "tagcraft.aiEndpoint") }
    }
    @Published var aiModel: String {
        didSet { UserDefaults.standard.set(aiModel, forKey: "tagcraft.aiModel") }
    }
    @Published var aiApiKey: String {
        didSet { UserDefaults.standard.set(aiApiKey, forKey: "tagcraft.aiApiKey") }
    }
    @Published var aiStyle: CaptionStylePreset {
        didSet {
            UserDefaults.standard.set(aiStyle.rawValue, forKey: "tagcraft.aiStyle")
            aiPrompt = aiStyle.defaultPrompt
        }
    }
    @Published var aiPrompt: String {
        didSet { UserDefaults.standard.set(aiPrompt, forKey: "tagcraft.aiPrompt") }
    }
    @Published var aiWriteMode: AIWriteMode = .onlyUntagged
    @Published var aiTriggerPrefix: String = ""
    @Published var isRunningAI: Bool = false
    @Published var aiProgressText: String = ""
    @Published var aiProgressFraction: Double = 0

    @Published var language: TagLang {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "tagcraft.lang") }
    }

    private var saveWorkItems: [URL: DispatchWorkItem] = [:]
    private var undoSnapshot: [URL: String]?
    private var aiTask: Task<Void, Never>?
    private var aiRunId = UUID()
    private var thumbTask: Task<Void, Never>?
    private var previewTask: Task<Void, Never>?
    private var loadGeneration: Int = 0
    private var toastId = UUID()

    var L: TL { TL(lang: language) }
    var canUndoBatch: Bool { undoSnapshot != nil }

    init() {
        let savedLang = UserDefaults.standard.string(forKey: "tagcraft.lang") ?? "auto"
        self.language = TagLang(rawValue: savedLang) ?? .auto

        let prov = AIProviderPreset(rawValue: UserDefaults.standard.string(forKey: "tagcraft.aiProvider") ?? "") ?? .ollama
        self.aiProvider = prov
        self.aiEndpoint = UserDefaults.standard.string(forKey: "tagcraft.aiEndpoint") ?? prov.defaultEndpoint
        self.aiModel = UserDefaults.standard.string(forKey: "tagcraft.aiModel") ?? prov.defaultModel
        self.aiApiKey = UserDefaults.standard.string(forKey: "tagcraft.aiApiKey") ?? ""

        let style = CaptionStylePreset(rawValue: UserDefaults.standard.string(forKey: "tagcraft.aiStyle") ?? "") ?? .danbooru
        self.aiStyle = style
        self.aiPrompt = UserDefaults.standard.string(forKey: "tagcraft.aiPrompt") ?? style.defaultPrompt

        self.annotator.onNotifyError = { [weak self] msg in
            self?.toast(msg)
        }
    }

    // MARK: - Folder Loading

    func openFolderPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            loadFolder(url)
        }
    }

    func loadFolder(_ url: URL) {
        flushAll()
        thumbTask?.cancel()
        aiTask?.cancel()
        isRunningAI = false
        loadGeneration += 1
        let gen = loadGeneration

        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else { return }

        folderURL = url
        thumbnails.removeAll()
        selectedIds.removeAll()
        filterTag = nil
        undoSnapshot = nil
        conflictedImageURLs.removeAll()
        dirtyCaptionIds.removeAll()
        captionSaveErrors.removeAll()
        unreadableCaptionURLs.removeAll()
        conflictBannerMessage = nil

        let entries: [URL]
        do {
            entries = try FileManager.default.contentsOfDirectory(
                at: url,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            items = []
            currentId = nil
            currentPreviewImage = nil
            toast("❌ 无法读取数据集目录：\(error.localizedDescription)")
            return
        }

        let imageURLs = entries
            .filter { u in
                let vals = try? u.resourceValues(forKeys: [.isDirectoryKey])
                if vals?.isDirectory == true { return false }
                return DATASET_IMAGE_EXTS.contains(u.pathExtension.lowercased())
            }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        var stemGroups: [String: [URL]] = [:]
        for imgURL in imageURLs {
            let stem = imgURL.deletingPathExtension().lastPathComponent.lowercased()
            stemGroups[stem, default: []].append(imgURL)
        }
        var conflicts = Set<URL>()
        var conflictNames: [String] = []
        for (_, group) in stemGroups where group.count > 1 {
            for u in group { conflicts.insert(u) }
            conflictNames.append(group.map(\.lastPathComponent).joined(separator: " / "))
        }
        self.conflictedImageURLs = conflicts

        var loaded: [DatasetItem] = []
        var readWarnings: [String] = []
        for imgURL in imageURLs {
            let txtURL = imgURL.deletingPathExtension().appendingPathExtension("txt")
            var caption = ""
            if FileManager.default.fileExists(atPath: txtURL.path) {
                do {
                    caption = try String(contentsOf: txtURL, encoding: .utf8)
                } catch {
                    unreadableCaptionURLs.insert(imgURL)
                    if let rawData = try? Data(contentsOf: txtURL) {
                        _ = AnnotationManager.backupCorruptedFile(at: txtURL, data: rawData)
                    }
                    let msg = "读取 \(txtURL.lastPathComponent) 失败：\(error.localizedDescription)"
                    captionSaveErrors[imgURL] = msg
                    readWarnings.append(msg)
                }
            }
            let sz = Self.fastImageSize(url: imgURL)
            loaded.append(DatasetItem(
                id: imgURL,
                imageURL: imgURL,
                captionURL: txtURL,
                caption: caption,
                pixelSize: sz,
                hasSidecarConflict: conflicts.contains(imgURL),
                editRevision: 0
            ))
        }

        self.items = loaded
        self.annotator.loadAll(for: loaded)
        self.currentId = loaded.first?.id
        if let first = loaded.first?.id {
            self.selectedIds = [first]
            loadPreviewImage(for: first)
        } else {
            self.currentPreviewImage = nil
        }

        if !conflictNames.isEmpty {
            let summary = "检测到同名不同后缀图片冲突（\(conflictNames.prefix(3).joined(separator: "；"))），已阻止共用 .txt/.json 覆盖保存"
            self.conflictBannerMessage = summary
            self.toast("⚠️ \(summary)")
        } else if !readWarnings.isEmpty {
            self.toast("⚠️ \(readWarnings[0])")
        }

        // Prefetch thumbnails in bounded background batches
        let urlsToThumb = imageURLs.prefix(180)
        thumbTask = Task.detached(priority: .utility) {
            var batch: [URL: NSImage] = [:]
            for (idx, u) in urlsToThumb.enumerated() {
                if Task.isCancelled { return }
                if let th = Self.makeThumbnail(url: u, maxSide: 140) {
                    batch[u] = th
                }
                if batch.count >= 16 || idx == urlsToThumb.count - 1 {
                    let flush = batch
                    batch.removeAll()
                    await MainActor.run {
                        guard self.loadGeneration == gen else { return }
                        for (k, v) in flush { self.thumbnails[k] = v }
                    }
                }
            }
        }
    }

    nonisolated private static func fastImageSize(url: URL) -> CGSize {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? CGFloat,
              let h = props[kCGImagePropertyPixelHeight] as? CGFloat else {
            return .zero
        }
        return CGSize(width: w, height: h)
    }

    nonisolated private static func makeThumbnail(url: URL, maxSide: CGFloat) -> NSImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxSide * 2),
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    nonisolated private static func decodePreviewImage(url: URL) -> NSImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return NSImage(contentsOf: url)
        }
        let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
        let orientation = (props?[kCGImagePropertyOrientation] as? Int32) ?? 1
        if orientation != 1 {
            let ci = CIImage(cgImage: cg).oriented(forExifOrientation: orientation)
            if let upright = CIContext(options: nil).createCGImage(ci, from: ci.extent) {
                return NSImage(cgImage: upright, size: NSSize(width: upright.width, height: upright.height))
            }
        }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    func selectItem(_ id: URL, toggleMulti: Bool = false) {
        if toggleMulti {
            if selectedIds.contains(id) {
                selectedIds.remove(id)
            } else {
                selectedIds.insert(id)
            }
        } else {
            selectedIds = [id]
        }
        currentId = id
        loadPreviewImage(for: id)
    }

    func loadPreviewImage(for id: URL) {
        previewTask?.cancel()
        let targetId = id
        previewTask = Task.detached(priority: .userInitiated) {
            let img = Self.decodePreviewImage(url: targetId)
            if Task.isCancelled { return }
            await MainActor.run {
                if self.currentId == targetId {
                    self.currentPreviewImage = img
                }
            }
        }
    }

    // MARK: - Filtering & Tag Stats

    var filteredItems: [DatasetItem] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return items.filter { item in
            switch filterScope {
            case .all: break
            case .tagged: if item.tags.isEmpty { return false }
            case .untagged: if !item.tags.isEmpty { return false }
            }
            if let ft = filterTag, !item.tags.contains(ft) { return false }
            if !q.isEmpty {
                let hitName = item.filename.lowercased().contains(q)
                let hitCap = item.caption.lowercased().contains(q)
                if !hitName && !hitCap { return false }
            }
            return true
        }
    }

    var currentIndex: Int? {
        guard let id = currentId else { return nil }
        return items.firstIndex(where: { $0.id == id })
    }

    var allTagFrequencies: [(tag: String, count: Int)] {
        var counts: [String: Int] = [:]
        for item in items {
            for t in Set(item.tags) {
                counts[t, default: 0] += 1
            }
        }
        let q = tagSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return counts
            .filter { q.isEmpty || $0.key.lowercased().contains(q) }
            .map { ($0.key, $0.value) }
            .sorted {
                if $0.count != $1.count { return $0.count > $1.count }
                return $0.tag.localizedCaseInsensitiveCompare($1.tag) == .orderedAscending
            }
    }

    var autocompleteSuggestions: [String] {
        let q = newTagInput.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        let existing = Set(currentIndex.map { items[$0].tags } ?? [])
        return allTagFrequencies
            .map(\.tag)
            .filter { $0.lowercased().contains(q) && !existing.contains($0) }
            .prefix(6)
            .map { $0 }
    }

    // MARK: - Editing & Atomic Persistence

    func updateCaption(for id: URL, newCaption: String, immediate: Bool = false) {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return }
        if items[idx].caption == newCaption { return }
        items[idx].caption = newCaption
        items[idx].editRevision += 1
        dirtyCaptionIds.insert(id)
        let item = items[idx]

        saveWorkItems[id]?.cancel()
        if immediate {
            saveWorkItems.removeValue(forKey: id)
            writeCaption(item)
        } else {
            let work = DispatchWorkItem { [weak self] in
                self?.saveWorkItems.removeValue(forKey: id)
                self?.writeCaption(item)
            }
            saveWorkItems[id] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }
    }

    func flushAll() {
        let keys = Array(saveWorkItems.keys)
        for id in keys {
            saveWorkItems[id]?.cancel()
            saveWorkItems.removeValue(forKey: id)
            if let item = items.first(where: { $0.id == id }) {
                writeCaption(item)
            }
        }
    }

    private func writeCaption(_ item: DatasetItem) {
        if item.hasSidecarConflict || conflictedImageURLs.contains(item.imageURL) {
            dirtyCaptionIds.insert(item.id)
            let msg = "冲突保护：\(item.filename) 与同目录其他后缀图片共用 \(item.captionURL.lastPathComponent)，已阻止覆盖保存"
            captionSaveErrors[item.id] = msg
            toast("⚠️ \(msg)")
            return
        }
        if item.caption.isEmpty && unreadableCaptionURLs.contains(item.id) {
            dirtyCaptionIds.insert(item.id)
            let msg = "原标签文件 \(item.captionURL.lastPathComponent) 读取异常，已阻止空文本覆盖"
            captionSaveErrors[item.id] = msg
            toast("⚠️ \(msg)")
            return
        }
        do {
            try item.caption.write(to: item.captionURL, atomically: true, encoding: .utf8)
            dirtyCaptionIds.remove(item.id)
            captionSaveErrors.removeValue(forKey: item.id)
            if !item.caption.isEmpty {
                unreadableCaptionURLs.remove(item.id)
            }
        } catch {
            dirtyCaptionIds.insert(item.id)
            captionSaveErrors[item.id] = error.localizedDescription
            toast("❌ 保存标签失败（\(item.filename)）：\(error.localizedDescription)")
        }
    }

    func addTagToCurrent(_ rawTag: String) {
        guard let id = currentId, let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let incoming = DatasetItem.parseTags(rawTag)
        guard !incoming.isEmpty else { return }
        var tags = items[idx].tags
        for t in incoming where !tags.contains(t) {
            tags.append(t)
        }
        updateCaption(for: id, newCaption: DatasetItem.joinTags(tags), immediate: true)
        newTagInput = ""
    }

    func removeTagFromCurrent(_ tag: String) {
        guard let id = currentId, let idx = items.firstIndex(where: { $0.id == id }) else { return }
        let tags = items[idx].tags.filter { $0 != tag }
        updateCaption(for: id, newCaption: DatasetItem.joinTags(tags), immediate: true)
    }

    // MARK: - Batch Operations (with 1-Click Undo!)

    var targetBatchIds: [URL] {
        switch batchScope {
        case .selected:
            let sel = filteredItems.map(\.id).filter { selectedIds.contains($0) }
            return sel.isEmpty ? (currentId.map { [$0] } ?? []) : sel
        case .filtered:
            return filteredItems.map(\.id)
        }
    }

    private func captureUndo(for ids: [URL]) {
        var snap: [URL: String] = [:]
        for id in ids {
            if let item = items.first(where: { $0.id == id }) {
                snap[id] = item.caption
            }
        }
        undoSnapshot = snap
    }

    func undoLastBatch() {
        guard let snap = undoSnapshot else { return }
        for (id, oldCaption) in snap {
            updateCaption(for: id, newCaption: oldCaption, immediate: true)
        }
        undoSnapshot = nil
        toast("↩️ 已撤销上一次批量修改 (\(snap.count))")
    }

    func batchPrepend(_ raw: String) {
        let toAdd = DatasetItem.parseTags(raw)
        let ids = targetBatchIds
        guard !toAdd.isEmpty, !ids.isEmpty else { return }
        captureUndo(for: ids)
        for id in ids {
            guard let idx = items.firstIndex(where: { $0.id == id }) else { continue }
            var tags = items[idx].tags.filter { !toAdd.contains($0) }
            tags.insert(contentsOf: toAdd, at: 0)
            updateCaption(for: id, newCaption: DatasetItem.joinTags(tags), immediate: true)
        }
        toast("✅ 已为 \(ids.count) 张图片前置标签")
    }

    func batchAppend(_ raw: String) {
        let toAdd = DatasetItem.parseTags(raw)
        let ids = targetBatchIds
        guard !toAdd.isEmpty, !ids.isEmpty else { return }
        captureUndo(for: ids)
        for id in ids {
            guard let idx = items.firstIndex(where: { $0.id == id }) else { continue }
            var tags = items[idx].tags
            for t in toAdd where !tags.contains(t) { tags.append(t) }
            updateCaption(for: id, newCaption: DatasetItem.joinTags(tags), immediate: true)
        }
        toast("✅ 已为 \(ids.count) 张图片追加标签")
    }

    func batchFindReplace() {
        guard !findInput.isEmpty else { return }
        let ids = targetBatchIds
        guard !ids.isEmpty else { return }
        captureUndo(for: ids)
        var changed = 0
        for id in ids {
            guard let idx = items.firstIndex(where: { $0.id == id }) else { continue }
            let orig = items[idx].caption
            let updated: String
            if useRegex, let re = try? NSRegularExpression(pattern: findInput, options: []) {
                let ns = orig as NSString
                updated = re.stringByReplacingMatches(in: orig, range: NSRange(location: 0, length: ns.length), withTemplate: replaceInput)
            } else {
                updated = orig.replacingOccurrences(of: findInput, with: replaceInput)
            }
            if updated != orig {
                updateCaption(for: id, newCaption: updated, immediate: true)
                changed += 1
            }
        }
        toast("✅ 替换完成：修改了 \(changed) / \(ids.count) 张图片")
    }

    func batchDeduplicate() {
        let ids = targetBatchIds
        guard !ids.isEmpty else { return }
        captureUndo(for: ids)
        for id in ids {
            guard let idx = items.firstIndex(where: { $0.id == id }) else { continue }
            var seen = Set<String>()
            var clean: [String] = []
            for t in items[idx].tags {
                let key = t.lowercased()
                if !seen.contains(key) {
                    seen.insert(key)
                    clean.append(t)
                }
            }
            updateCaption(for: id, newCaption: DatasetItem.joinTags(clean), immediate: true)
        }
        toast("✅ 已完成 \(ids.count) 张图片去重与格式清理")
    }

    func batchSortTags() {
        let ids = targetBatchIds
        guard !ids.isEmpty else { return }
        captureUndo(for: ids)
        for id in ids {
            guard let idx = items.firstIndex(where: { $0.id == id }) else { continue }
            let sorted = items[idx].tags.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            updateCaption(for: id, newCaption: DatasetItem.joinTags(sorted), immediate: true)
        }
        toast("✅ 已完成 \(ids.count) 张图片标签字母排序")
    }

    func deleteTagGlobally(_ tag: String) {
        let affected = items.filter { $0.tags.contains(tag) }.map(\.id)
        guard !affected.isEmpty else { return }
        captureUndo(for: affected)
        for id in affected {
            guard let idx = items.firstIndex(where: { $0.id == id }) else { continue }
            let next = items[idx].tags.filter { $0 != tag }
            updateCaption(for: id, newCaption: DatasetItem.joinTags(next), immediate: true)
        }
        if filterTag == tag { filterTag = nil }
        toast("🗑️ 已从 \(affected.count) 张图片移除标签「\(tag)」")
    }

    func selectAllFiltered() {
        selectedIds = Set(filteredItems.map(\.id))
    }

    func clearSelection() {
        selectedIds.removeAll()
        if let c = currentId { selectedIds.insert(c) }
    }

    func stepSelection(delta: Int) {
        let list = filteredItems
        guard !list.isEmpty else { return }
        if let cur = currentId, let idx = list.firstIndex(where: { $0.id == cur }) {
            let next = (idx + delta + list.count) % list.count
            selectItem(list[next].id)
        } else {
            selectItem(list[0].id)
        }
    }

    // MARK: - AI Auto-Captioner (Ollama / MLX / OpenAI-Compatible Vision API)

    func stopAI() {
        aiRunId = UUID()
        aiTask?.cancel()
        aiTask = nil
        isRunningAI = false
        aiProgressText = "已停止"
    }

    func runAIOnCurrent() {
        guard let id = currentId else { return }
        runAI(on: [id])
    }

    func runAIOnBatch() {
        var ids = targetBatchIds
        if aiWriteMode == .onlyUntagged {
            ids = ids.filter { id in
                items.first(where: { $0.id == id })?.tags.isEmpty ?? false
            }
        }
        if ids.isEmpty {
            toast("没有需要 AI 打标的图片")
            return
        }
        runAI(on: ids)
    }

    private func runAI(on ids: [URL]) {
        guard !isRunningAI else { return }
        let trimmedEndpoint = aiEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let endpointURL = URL(string: trimmedEndpoint),
              let scheme = endpointURL.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              endpointURL.host != nil else {
            toast("无效的 API 接口地址，请检查是否以 http:// 或 https:// 开头")
            return
        }
        let model = aiModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else {
            toast("请先在「模型连接」中填写视觉模型名称")
            return
        }

        captureUndo(for: ids)
        var initialRevisions: [URL: Int] = [:]
        for id in ids {
            if let item = items.first(where: { $0.id == id }) {
                initialRevisions[id] = item.editRevision
            }
        }

        let runId = UUID()
        aiRunId = runId
        isRunningAI = true
        aiProgressFraction = 0
        aiProgressText = "准备打标 0 / \(ids.count)…"

        let apiKey = aiApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt = aiPrompt
        let writeMode = aiWriteMode
        let prefix = aiTriggerPrefix.trimmingCharacters(in: .whitespacesAndNewlines)

        aiTask = Task {
            var okCount = 0
            var skippedCount = 0
            var failCount = 0
            var lastFailure: String? = nil
            for (i, id) in ids.enumerated() {
                if Task.isCancelled { break }
                let stillActive = await MainActor.run { self.aiRunId == runId }
                if !stillActive { break }
                await MainActor.run {
                    self.aiProgressText = "正在打标 \(i + 1) / \(ids.count)：\(id.lastPathComponent)"
                    self.aiProgressFraction = Double(i) / Double(max(1, ids.count))
                }
                do {
                    let result = try await Self.requestVisionCaption(imageURL: id, endpoint: endpointURL, model: model, apiKey: apiKey, prompt: prompt)
                    let expectedRev = initialRevisions[id] ?? 0
                    await MainActor.run {
                        guard self.aiRunId == runId else { return }
                        let applied = self.applyAICaptionResult(
                            result,
                            to: id,
                            expectedRevision: expectedRev,
                            writeMode: writeMode,
                            prefix: prefix
                        )
                        if applied {
                            okCount += 1
                        } else {
                            skippedCount += 1
                            self.toast("⚠️ \(id.lastPathComponent)：已检测到手工修改，跳过 AI 覆盖")
                        }
                    }
                } catch is CancellationError {
                    break
                } catch let urlErr as URLError where urlErr.code == .cancelled {
                    break
                } catch {
                    failCount += 1
                    lastFailure = error.localizedDescription
                    await MainActor.run {
                        guard self.aiRunId == runId else { return }
                        self.toast("AI 打标失败（\(id.lastPathComponent)）：\(error.localizedDescription)")
                    }
                }
            }
            await MainActor.run {
                guard self.aiRunId == runId else { return }
                self.isRunningAI = false
                self.aiProgressFraction = 1.0
                var parts = ["完成：成功 \(okCount) 张"]
                if skippedCount > 0 { parts.append("跳过手改 \(skippedCount) 张") }
                if failCount > 0 { parts.append("失败 \(failCount) 张") }
                if okCount == 0, let err = lastFailure {
                    self.aiProgressText = "失败：\(err)"
                } else {
                    self.aiProgressText = parts.joined(separator: "，")
                }
                if okCount > 0 {
                    self.toast("✨ AI 打标完成：成功 \(okCount) 张")
                }
            }
        }
    }

    @discardableResult
    func applyAICaptionResult(
        _ result: String,
        to id: URL,
        expectedRevision: Int,
        writeMode: AIWriteMode,
        prefix: String
    ) -> Bool {
        guard let idx = items.firstIndex(where: { $0.id == id }) else { return false }
        guard items[idx].editRevision == expectedRevision else {
            undoSnapshot?.removeValue(forKey: id)
            if undoSnapshot?.isEmpty == true { undoSnapshot = nil }
            return false
        }
        var finalText = result.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !finalText.isEmpty else {
            return false
        }
        if !prefix.isEmpty && !finalText.lowercased().hasPrefix(prefix.lowercased()) {
            finalText = "\(prefix), \(finalText)"
        }
        switch writeMode {
        case .overwrite, .onlyUntagged:
            updateCaption(for: id, newCaption: finalText, immediate: true)
        case .append:
            let cur = items[idx].caption.trimmingCharacters(in: .whitespacesAndNewlines)
            let combined = cur.isEmpty ? finalText : "\(cur), \(finalText)"
            updateCaption(for: id, newCaption: combined, immediate: true)
        }
        return true
    }

    nonisolated static func requestVisionCaption(
        imageURL: URL,
        endpoint: URL,
        model: String,
        apiKey: String,
        prompt: String
    ) async throws -> String {
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedModel.isEmpty else {
            throw NSError(domain: "TagCraft", code: 10, userInfo: [NSLocalizedDescriptionKey: "模型名称不能为空，请在模型连接设置中填写模型名"])
        }
        guard let scheme = endpoint.scheme?.lowercased(), (scheme == "http" || scheme == "https"), endpoint.host != nil else {
            throw NSError(domain: "TagCraft", code: 11, userInfo: [NSLocalizedDescriptionKey: "API 接口地址无效，请检查是否包含 http:// 或 https://"])
        }
        guard let thumb = makeThumbnail(url: imageURL, maxSide: 512),
              let tiff = thumb.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) else {
            throw NSError(domain: "TagCraft", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法读取或编码图片「\(imageURL.lastPathComponent)」"])
        }
        let b64 = jpeg.base64EncodedString()
        let payload: [String: Any] = [
            "model": trimmedModel,
            "temperature": 0.2,
            "max_tokens": 300,
            "messages": [
                [
                    "role": "user",
                    "content": [
                        ["type": "text", "text": prompt],
                        ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(b64)"]],
                    ],
                ]
            ],
        ]
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let data: Data
        let resp: URLResponse
        do {
            (data, resp) = try await URLSession.shared.data(for: req)
        } catch let urlErr as URLError {
            if urlErr.code == .cancelled { throw urlErr }
            let friendly: String
            switch urlErr.code {
            case .cannotConnectToHost, .cannotFindHost, .networkConnectionLost, .notConnectedToInternet:
                let hostLabel = endpoint.host ?? endpoint.absoluteString
                friendly = "无法连接到 AI 服务（\(hostLabel)），请确认 Ollama / MLX / 推理服务已启动且地址正确"
            case .timedOut:
                friendly = "AI 服务请求超时（90s），请检查模型是否正在加载或尝试更换更轻量的模型"
            default:
                friendly = "网络请求失败：\(urlErr.localizedDescription)"
            }
            throw NSError(domain: "TagCraft", code: urlErr.errorCode, userInfo: [NSLocalizedDescriptionKey: friendly])
        }

        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let body = (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let snippet = body.isEmpty ? "" : "：\(body.prefix(120))"
            let friendly: String
            switch http.statusCode {
            case 401, 403:
                friendly = "鉴权失败（HTTP \(http.statusCode)），请检查 API Key 是否正确或有效\(snippet)"
            case 404:
                friendly = "接口路径或模型「\(trimmedModel)」不存在（HTTP 404），请检查接口地址与模型名"
            case 429:
                friendly = "请求过于频繁或配额不足（HTTP 429），请稍后重试"
            case 500...599:
                friendly = "AI 服务端内部错误（HTTP \(http.statusCode)）\(snippet)"
            default:
                friendly = "AI 请求返回错误（HTTP \(http.statusCode)）\(snippet)"
            }
            throw NSError(domain: "TagCraft", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: friendly])
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let msg = choices.first?["message"] as? [String: Any] else {
            throw NSError(domain: "TagCraft", code: 2, userInfo: [NSLocalizedDescriptionKey: "AI 返回格式不兼容（缺少 choices[0].message），请确认使用的是 OpenAI Chat Completions 兼容接口"])
        }
        if let content = msg["content"] as? String {
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                return trimmed
            }
        }
        if let blocks = msg["content"] as? [[String: Any]] {
            let textParts = blocks.compactMap { ($0["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            if !textParts.isEmpty {
                return textParts.joined(separator: "\n")
            }
        }
        throw NSError(domain: "TagCraft", code: 2, userInfo: [NSLocalizedDescriptionKey: "AI 返回内容为空或不包含文本字段（message.content）"])
    }

    func toast(_ msg: String) {
        let tid = UUID()
        toastId = tid
        statusToast = msg
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            if self?.toastId == tid { self?.statusToast = nil }
        }
    }
}

// MARK: - Wrapping Tag Chips Layout

struct TagFlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 400
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowH: CGFloat = 0
        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x + sz.width > maxW && x > 0 {
                x = 0
                y += rowH + spacing
                rowH = 0
            }
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
        return CGSize(width: maxW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowH: CGFloat = 0
        for sub in subviews {
            let sz = sub.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX && x > bounds.minX {
                x = bounds.minX
                y += rowH + spacing
                rowH = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
        }
    }
}

// MARK: - Main 3-Pane Darkroom Dataset Studio

struct TagCraftRootView: View {
    @ObservedObject var store: TagCraftStore
    @ObservedObject var annotator: AnnotationManager
    private var L: TL { store.L }

    // Local view-only layout states
    @State private var isGridView: Bool = false
    @State private var captionMode: Int = 0 // 0 = Chips, 1 = Raw .txt
    @State private var showAIConnectionDetails: Bool = false

    // Warm Charcoal Darkroom Palette (harmonized with Shiba Amber-Coral accent)
    private let bgCanvas = Color(red: 0.059, green: 0.063, blue: 0.078)     // #0F1014
    private let bgSidebar = Color(red: 0.082, green: 0.088, blue: 0.106)    // #15161B
    private let bgChrome = Color(red: 0.098, green: 0.106, blue: 0.129)     // #191B21
    private let bgElevated = Color(red: 0.125, green: 0.135, blue: 0.165)   // #20222A
    private let bgInput = Color(red: 0.067, green: 0.073, blue: 0.090)      // #111317
    private let strokeSubtle = Color.white.opacity(0.075)
    private let strokeInput = Color.white.opacity(0.11)
    private let accent = Color(red: 0.96, green: 0.56, blue: 0.24)          // Warm Shiba Amber-Coral

    var body: some View {
        ZStack {
            bgCanvas.ignoresSafeArea()

            VStack(spacing: 0) {
                topBar
                Rectangle().fill(strokeSubtle).frame(height: 1)

                if let banner = store.conflictBannerMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                            .foregroundColor(.orange)
                        Text(banner)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(.white.opacity(0.9))
                            .lineLimit(2)
                        Spacer()
                        Button {
                            store.conflictBannerMessage = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(.white.opacity(0.6))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(Color.orange.opacity(0.16))
                    Rectangle().fill(Color.orange.opacity(0.3)).frame(height: 1)
                }

                if store.folderURL == nil {
                    emptyDropZone
                } else {
                    HSplitView {
                        leftDatasetPane
                            .frame(minWidth: 236, idealWidth: 264, maxWidth: 340)
                        if store.workspaceMode == .caption {
                            centerWorkspacePane
                                .frame(minWidth: 440)
                            rightInspectorPane
                                .frame(minWidth: 276, idealWidth: 304, maxWidth: 380)
                        } else {
                            AnnotationCanvasView(store: store, annotator: annotator)
                                .frame(minWidth: 440)
                            AnnotateInspectorView(store: store, annotator: annotator)
                                .frame(minWidth: 276, idealWidth: 304, maxWidth: 380)
                        }
                    }
                }
            }

            if let msg = store.statusToast {
                VStack {
                    Spacer()
                    HStack(spacing: 7) {
                        Circle().fill(accent).frame(width: 6, height: 6)
                        Text(msg)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(bgElevated.opacity(0.96))
                    .overlay(Capsule().stroke(Color.white.opacity(0.14), lineWidth: 1))
                    .clipShape(Capsule())
                    .shadow(color: .black.opacity(0.45), radius: 14, y: 6)
                    .padding(.bottom, 20)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
                .allowsHitTesting(false)
            }
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 1040, minHeight: 680)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard let item = providers.first else { return false }
            _ = item.loadObject(ofClass: URL.self) { url, _ in
                if let url = url {
                    Task { @MainActor in store.loadFolder(url) }
                }
            }
            return true
        }
    }

    // MARK: Reusable Darkroom Surfaces & Inputs
    @ViewBuilder
    private func darkTextField(_ placeholder: String, text: Binding<String>, monospaced: Bool = false, onSubmit: (() -> Void)? = nil) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(monospaced ? .system(size: 11.5, design: .monospaced) : .system(size: 12))
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(bgInput)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(strokeInput, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onSubmit { onSubmit?() }
    }

    @ViewBuilder
    private func darkSecureField(_ placeholder: String, text: Binding<String>) -> some View {
        SecureField(placeholder, text: text)
            .textFieldStyle(.plain)
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(bgInput)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(strokeInput, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder
    private func inspectorCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(accent)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white.opacity(0.92))
                Spacer()
            }
            content()
        }
        .padding(14)
        .background(bgElevated.opacity(0.72))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(strokeSubtle, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    @ViewBuilder
    private func pillTabButton(_ title: String, icon: String, isActive: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundColor(isActive ? .white : .white.opacity(0.55))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .background(isActive ? bgElevated : Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(isActive ? Color.white.opacity(0.11) : Color.clear, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func modePill(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(title).font(.system(size: 11.5, weight: active ? .semibold : .medium))
            }
            .foregroundColor(active ? .white : .white.opacity(0.55))
            .padding(.horizontal, 11)
            .padding(.vertical, 4)
            .background(active ? accent : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Top Command Bar
    private var topBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                if let icns = Bundle.main.url(forResource: "TagCraft", withExtension: "icns"),
                   let img = NSImage(contentsOf: icns) {
                    Image(nsImage: img)
                        .resizable()
                        .frame(width: 22, height: 22)
                }
                Text("TagCraft")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.white)
            }

            if let folder = store.folderURL {
                Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 14)

                HStack(spacing: 7) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 11))
                        .foregroundColor(accent)
                    Text(folder.lastPathComponent)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(1)
                    Text("·")
                        .foregroundColor(.white.opacity(0.3))
                    Text(String(format: L.t("images_count"), store.items.count, store.selectedIds.count))
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.55))
                        .monospacedDigit()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.05))
                .overlay(Capsule().stroke(strokeSubtle, lineWidth: 1))
                .clipShape(Capsule())
            }

            if let ft = store.filterTag {
                HStack(spacing: 5) {
                    Text("#\(ft)")
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                    Button { store.filterTag = nil } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .buttonStyle(.plain)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(accent.opacity(0.28))
                .overlay(Capsule().stroke(accent.opacity(0.55), lineWidth: 1))
                .clipShape(Capsule())
            }

            Spacer()

            if store.folderURL != nil {
                HStack(spacing: 3) {
                    modePill(L.t("mode_caption"), icon: "tag.fill", active: store.workspaceMode == .caption) {
                        store.workspaceMode = .caption
                    }
                    modePill(L.t("mode_annotate"), icon: "rectangle.dashed", active: store.workspaceMode == .annotate) {
                        store.workspaceMode = .annotate
                    }
                }
                .padding(3)
                .background(bgInput)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(strokeInput, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if store.canUndoBatch {
                Button {
                    store.undoLastBatch()
                } label: {
                    Label(L.t("btn_undo_batch"), systemImage: "arrow.uturn.backward")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Button {
                store.openFolderPanel()
            } label: {
                Label(L.t("open_folder"), systemImage: "folder.badge.plus")
                    .font(.system(size: 11.5, weight: .semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
            .controlSize(.small)

            Menu {
                Picker("Language", selection: $store.language) {
                    ForEach(TagLang.allCases) { lang in
                        Text(lang.label).tag(lang)
                    }
                }
            } label: {
                Image(systemName: "globe")
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.65))
                    .frame(width: 26, height: 26)
                    .background(Color.white.opacity(0.05))
                    .clipShape(Circle())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 16)
        .frame(height: 44)
        .background(bgChrome)
    }

    // MARK: Empty Drop Zone
    private var emptyDropZone: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(accent.opacity(0.14))
                    .frame(width: 120, height: 120)
                    .blur(radius: 26)
                if let icns = Bundle.main.url(forResource: "TagCraft", withExtension: "icns"),
                   let img = NSImage(contentsOf: icns) {
                    Image(nsImage: img)
                        .resizable()
                        .frame(width: 88, height: 88)
                        .shadow(color: .black.opacity(0.45), radius: 16, y: 8)
                }
            }

            VStack(spacing: 8) {
                Text(L.t("drop_title"))
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(.white)
                Text(L.t("drop_sub"))
                    .font(.system(size: 13))
                    .foregroundColor(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
            }

            Button {
                store.openFolderPanel()
            } label: {
                Label(L.t("open_folder"), systemImage: "folder.badge.plus")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
            .controlSize(.large)
        }
        .padding(.horizontal, 52)
        .padding(.vertical, 48)
        .background(bgChrome.opacity(0.75))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [6, 6]))
                .foregroundColor(Color.white.opacity(0.14))
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Left Pane - Dataset Image Feed (List / Grid)
    private var leftDatasetPane: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                // Search well
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.42))
                    TextField(L.t("search_images"), text: $store.searchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundColor(.white)
                    if !store.searchQuery.isEmpty {
                        Button { store.searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.45))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(bgInput)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(strokeInput, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                // Filter segmented control
                Picker("", selection: $store.filterScope) {
                    Text(L.t("filter_all")).tag(ImageFilterScope.all)
                    Text(L.t("filter_tagged")).tag(ImageFilterScope.tagged)
                    Text(L.t("filter_untagged")).tag(ImageFilterScope.untagged)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.small)

                // Compact utility row: Select All / Clear | View toggle + count
                HStack(spacing: 10) {
                    Button(L.t("select_all")) { store.selectAllFiltered() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                    Button(L.t("clear_sel")) { store.clearSelection() }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.48))

                    Spacer()

                    Text("\(store.filteredItems.count)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.45))
                        .monospacedDigit()

                    HStack(spacing: 2) {
                        Button { isGridView = false } label: {
                            Image(systemName: "list.bullet")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(!isGridView ? .white : .white.opacity(0.4))
                                .frame(width: 22, height: 20)
                                .background(!isGridView ? bgElevated : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        Button { isGridView = true } label: {
                            Image(systemName: "square.grid.2x2")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(isGridView ? .white : .white.opacity(0.4))
                                .frame(width: 22, height: 20)
                                .background(isGridView ? bgElevated : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(2)
                    .background(bgInput)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
            .padding(12)
            .background(bgChrome)

            Rectangle().fill(strokeSubtle).frame(height: 1)

            ScrollView {
                if isGridView {
                    let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
                    LazyVGrid(columns: cols, spacing: 8) {
                        ForEach(store.filteredItems) { item in
                            gridCard(item)
                        }
                    }
                    .padding(10)
                } else {
                    LazyVStack(spacing: 4) {
                        ForEach(store.filteredItems) { item in
                            listRow(item)
                        }
                    }
                    .padding(8)
                }
            }
        }
        .background(bgSidebar)
    }

    @ViewBuilder
    private func listRow(_ item: DatasetItem) -> some View {
        let isCurrent = store.currentId == item.id
        let isSelected = store.selectedIds.contains(item.id)

        HStack(spacing: 10) {
            // Subtle leading indicator bar
            RoundedRectangle(cornerRadius: 2)
                .fill(isCurrent ? accent : Color.clear)
                .frame(width: 3, height: 34)

            // Thumbnail with corner selection badge
            ZStack(alignment: .topLeading) {
                Group {
                    if let th = store.thumbnails[item.id] {
                        Image(nsImage: th).resizable().scaledToFill()
                    } else {
                        bgElevated
                    }
                }
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                )

                Button {
                    store.selectItem(item.id, toggleMulti: true)
                } label: {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(isSelected ? accent : .white.opacity(0.55))
                        .background(Circle().fill(Color.black.opacity(0.55)).padding(1))
                }
                .buttonStyle(.plain)
                .offset(x: -3, y: -3)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(item.filename)
                    .font(.system(size: 12, weight: isCurrent ? .semibold : .medium))
                    .foregroundColor(isCurrent ? .white : .white.opacity(0.88))
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: 6) {
                    Text("\(item.tags.count) tags")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(item.tags.isEmpty ? Color.orange.opacity(0.85) : accent)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background((item.tags.isEmpty ? Color.orange : accent).opacity(0.13))
                        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        .monospacedDigit()

                    if item.pixelSize.width > 0 {
                        Text("\(Int(item.pixelSize.width))×\(Int(item.pixelSize.height))")
                            .font(.system(size: 10))
                            .foregroundColor(.white.opacity(0.42))
                            .monospacedDigit()
                    }
                    let shapeCount = annotator.shapeCount(for: item.imageURL)
                    if shapeCount > 0 {
                        Text("\(shapeCount) 框")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(Color(red: 0.28, green: 0.78, blue: 0.96))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Color(red: 0.28, green: 0.78, blue: 0.96).opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            .monospacedDigit()
                    }
                    if item.hasSidecarConflict {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 10))
                            .foregroundColor(.orange)
                            .help("同名不同扩展名图片冲突，已阻止覆盖共用 .txt/.json")
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .padding(.trailing, 8)
        .padding(.leading, 4)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isCurrent ? bgElevated : (isSelected ? accent.opacity(0.08) : Color.clear))
        )
        .contentShape(Rectangle())
        .onTapGesture {
            let cmd = NSEvent.modifierFlags.contains(.command)
            store.selectItem(item.id, toggleMulti: cmd)
        }
    }

    @ViewBuilder
    private func gridCard(_ item: DatasetItem) -> some View {
        let isCurrent = store.currentId == item.id
        let isSelected = store.selectedIds.contains(item.id)

        VStack(alignment: .leading, spacing: 5) {
            ZStack {
                Group {
                    if let th = store.thumbnails[item.id] {
                        Image(nsImage: th).resizable().scaledToFill()
                    } else {
                        bgElevated
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 96, maxHeight: 96)
                .clipped()

                VStack {
                    HStack {
                        Button {
                            store.selectItem(item.id, toggleMulti: true)
                        } label: {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(isSelected ? accent : .white.opacity(0.75))
                                .background(Circle().fill(Color.black.opacity(0.55)).padding(1))
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    Spacer()
                    HStack {
                        Spacer()
                        Text("\(item.tags.count)")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white)
                            .monospacedDigit()
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.black.opacity(0.68))
                            .clipShape(Capsule())
                    }
                }
                .padding(6)
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(isCurrent ? accent : Color.white.opacity(0.10), lineWidth: isCurrent ? 2 : 1)
            )

            Text(item.filename)
                .font(.system(size: 10.5, weight: isCurrent ? .semibold : .regular))
                .foregroundColor(isCurrent ? .white : .white.opacity(0.7))
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            let cmd = NSEvent.modifierFlags.contains(.command)
            store.selectItem(item.id, toggleMulti: cmd)
        }
    }

    // MARK: Center Pane - Gallery Stage + Unified Caption Deck
    private var centerWorkspacePane: some View {
        VStack(spacing: 0) {
            // Top Gallery Stage
            ZStack(alignment: .bottom) {
                bgCanvas

                if let img = store.currentPreviewImage {
                    Image(nsImage: img)
                        .resizable()
                        .scaledToFit()
                        .overlay(
                            Rectangle()
                                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.5), radius: 22, y: 10)
                        .padding(.top, 20)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 54)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Text(L.t("no_folder"))
                        .font(.system(size: 13))
                        .foregroundColor(.white.opacity(0.35))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                // Sleek floating bottom darkroom HUD
                if let idx = store.currentIndex {
                    let item = store.items[idx]
                    let posInFiltered = store.filteredItems.firstIndex(where: { $0.id == item.id }).map { $0 + 1 } ?? 0

                    HStack(spacing: 12) {
                        Button { store.stepSelection(delta: -1) } label: {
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
                            .frame(maxWidth: 220)

                        if item.pixelSize.width > 0 {
                            Text("\(Int(item.pixelSize.width))×\(Int(item.pixelSize.height))")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.5))
                                .monospacedDigit()
                        }

                        if posInFiltered > 0 {
                            Text("\(posInFiltered) / \(store.filteredItems.count)")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(accent)
                                .monospacedDigit()
                        }

                        Button { store.stepSelection(delta: 1) } label: {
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
            .frame(maxWidth: .infinity, minHeight: 300, maxHeight: .infinity)

            Rectangle().fill(strokeSubtle).frame(height: 1)

            // Bottom Unified Caption Deck (Clean Chips / Raw .txt switcher)
            if let idx = store.currentIndex {
                let item = store.items[idx]
                let captionBinding = Binding<String>(
                    get: { store.items.first(where: { $0.id == item.id })?.caption ?? "" },
                    set: { store.updateCaption(for: item.id, newCaption: $0) }
                )

                VStack(alignment: .leading, spacing: 12) {
                    // Deck Header
                    HStack(spacing: 10) {
                        Text(L.t("tags_title"))
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white.opacity(0.92))

                        Text("\(item.tags.count)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(accent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(accent.opacity(0.15))
                            .clipShape(Capsule())
                            .monospacedDigit()

                        Picker("", selection: $captionMode) {
                            Text(L.t("mode_chips")).tag(0)
                            Text(L.t("mode_raw")).tag(1)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .controlSize(.small)
                        .frame(width: 164)

                        Spacer()

                        if let err = store.captionSaveErrors[item.id] {
                            HStack(spacing: 5) {
                                Circle().fill(Color.red.opacity(0.9)).frame(width: 6, height: 6)
                                Text(item.hasSidecarConflict ? "同名冲突未保存" : "保存失败")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.orange)
                            }
                            .help(err)
                        } else if store.dirtyCaptionIds.contains(item.id) {
                            HStack(spacing: 5) {
                                Circle().fill(Color.orange.opacity(0.9)).frame(width: 6, height: 6)
                                Text("未保存…")
                                    .font(.system(size: 11))
                                    .foregroundColor(.orange.opacity(0.85))
                            }
                        } else {
                            HStack(spacing: 5) {
                                Circle().fill(Color.green.opacity(0.85)).frame(width: 6, height: 6)
                                Text(L.t("saved"))
                                    .font(.system(size: 11))
                                    .foregroundColor(.white.opacity(0.48))
                            }
                        }
                    }

                    if captionMode == 0 {
                        // Chips Mode
                        ScrollView {
                            if item.tags.isEmpty {
                                Text(L.t("no_tags_hint"))
                                    .font(.system(size: 12))
                                    .foregroundColor(.white.opacity(0.35))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 10)
                            } else {
                                TagFlowLayout(spacing: 7) {
                                    ForEach(item.tags, id: \.self) { tag in
                                        let isFiltered = store.filterTag == tag
                                        HStack(spacing: 5) {
                                            Text(tag)
                                                .font(.system(size: 11.5, weight: .medium))
                                                .onTapGesture { store.filterTag = (isFiltered ? nil : tag) }
                                            Button {
                                                store.removeTagFromCurrent(tag)
                                            } label: {
                                                Image(systemName: "xmark")
                                                    .font(.system(size: 8.5, weight: .bold))
                                                    .foregroundColor(.white.opacity(0.55))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                        .foregroundColor(isFiltered ? accent : .white.opacity(0.92))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(isFiltered ? accent.opacity(0.18) : bgElevated)
                                        .overlay(
                                            Capsule().stroke(isFiltered ? accent.opacity(0.55) : Color.white.opacity(0.10), lineWidth: 1)
                                        )
                                        .clipShape(Capsule())
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 2)
                            }
                        }
                        .frame(minHeight: 74, maxHeight: 116)

                        // Sleek inline Add Tag input + Autocomplete
                        VStack(alignment: .leading, spacing: 7) {
                            HStack(spacing: 8) {
                                darkTextField(L.t("add_tag_ph"), text: $store.newTagInput) {
                                    store.addTagToCurrent(store.newTagInput)
                                }
                                Button {
                                    store.addTagToCurrent(store.newTagInput)
                                } label: {
                                    Image(systemName: "plus")
                                        .font(.system(size: 12, weight: .bold))
                                        .frame(width: 24, height: 22)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(accent)
                                .controlSize(.small)
                            }

                            if !store.autocompleteSuggestions.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 6) {
                                        ForEach(store.autocompleteSuggestions, id: \.self) { sug in
                                            Button {
                                                store.addTagToCurrent(sug)
                                            } label: {
                                                Text("+ \(sug)")
                                                    .font(.system(size: 11, weight: .medium))
                                                    .foregroundColor(accent)
                                                    .padding(.horizontal, 9)
                                                    .padding(.vertical, 3.5)
                                                    .background(accent.opacity(0.12))
                                                    .clipShape(Capsule())
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    } else {
                        // Raw .txt Mode
                        TextEditor(text: captionBinding)
                            .font(.system(size: 12.5, design: .monospaced))
                            .foregroundColor(.white.opacity(0.92))
                            .scrollContentBackground(.hidden)
                            .padding(10)
                            .background(bgInput)
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(strokeInput, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .frame(height: 122)
                    }
                }
                .padding(16)
                .background(bgChrome)
            }
        }
    }

    // MARK: Right Pane - 3 Clean Tabs (Tags / Batch / AI)
    private var rightInspectorPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                pillTabButton(L.t("tab_tags"), icon: "tag", isActive: store.rightTab == 0) {
                    store.rightTab = 0
                }
                pillTabButton(L.t("tab_batch"), icon: "slider.horizontal.3", isActive: store.rightTab == 1) {
                    store.rightTab = 1
                }
                pillTabButton(L.t("tab_ai"), icon: "sparkles", isActive: store.rightTab == 2) {
                    store.rightTab = 2
                }
            }
            .padding(4)
            .background(bgInput)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(bgChrome)

            Rectangle().fill(strokeSubtle).frame(height: 1)

            if store.rightTab == 0 {
                allTagsTab
            } else if store.rightTab == 1 {
                batchTab
            } else {
                aiCaptionTab
            }
        }
        .background(bgSidebar)
    }

    // MARK: Right Tab 0 - Global Tag Frequencies
    private var allTagsTab: some View {
        let freqs = store.allTagFrequencies
        let maxCount = max(1, freqs.first?.count ?? 1)

        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.42))
                    TextField(L.t("search_tags"), text: $store.tagSearchQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .foregroundColor(.white)
                    if !store.tagSearchQuery.isEmpty {
                        Button { store.tagSearchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(.white.opacity(0.45))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(bgInput)
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(strokeInput, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                Text("\(freqs.count)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white.opacity(0.55))
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            }
            .padding(12)

            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(freqs.prefix(200), id: \.tag) { entry in
                        let active = store.filterTag == entry.tag
                        let ratio = CGFloat(entry.count) / CGFloat(maxCount)

                        ZStack(alignment: .leading) {
                            GeometryReader { geo in
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(active ? accent.opacity(0.26) : accent.opacity(0.08))
                                    .frame(width: max(6, geo.size.width * ratio))
                            }

                            HStack(spacing: 8) {
                                Text(entry.tag)
                                    .font(.system(size: 12, weight: active ? .semibold : .regular))
                                    .foregroundColor(active ? accent : .white.opacity(0.9))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(entry.count)")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(active ? accent : .white.opacity(0.5))
                                    .monospacedDigit()
                                Button {
                                    store.deleteTagGlobally(entry.tag)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 10))
                                        .foregroundColor(.white.opacity(0.3))
                                        .frame(width: 20, height: 20)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                        }
                        .frame(height: 30)
                        .background(bgElevated.opacity(0.38))
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(active ? accent.opacity(0.55) : Color.clear, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            store.filterTag = active ? nil : entry.tag
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 14)
            }
        }
    }

    // MARK: Right Tab 1 - Batch Operations (3 Calm Cards)
    private var batchTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                // Scope Pill Selector
                VStack(alignment: .leading, spacing: 7) {
                    Text(L.t("scope_label"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.white.opacity(0.5))
                    Picker("", selection: $store.batchScope) {
                        Text(String(format: L.t("scope_selected"), store.selectedIds.count)).tag(BatchScope.selected)
                        Text(String(format: L.t("scope_filtered"), store.filteredItems.count)).tag(BatchScope.filtered)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .controlSize(.small)
                }

                // Card 1: Trigger / Tag Injection
                inspectorCard(title: L.t("card_trigger"), icon: "plus.circle") {
                    darkTextField(L.t("trigger_ph"), text: $store.triggerInput)
                    HStack(spacing: 8) {
                        Button(L.t("btn_prepend")) { store.batchPrepend(store.triggerInput) }
                            .buttonStyle(.borderedProminent)
                            .tint(accent)
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)
                        Button(L.t("btn_append")) { store.batchAppend(store.triggerInput) }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)
                    }
                }

                // Card 2: Find & Replace
                inspectorCard(title: L.t("card_find_replace"), icon: "arrow.left.arrow.right") {
                    darkTextField(L.t("find_ph"), text: $store.findInput)
                    darkTextField(L.t("replace_ph"), text: $store.replaceInput)
                    HStack {
                        Toggle(L.t("use_regex"), isOn: $store.useRegex)
                            .toggleStyle(.checkbox)
                            .font(.system(size: 11.5))
                            .foregroundColor(.white.opacity(0.75))
                        Spacer()
                        Button(L.t("btn_replace")) { store.batchFindReplace() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                }

                // Card 3: Cleanup & Order
                inspectorCard(title: L.t("card_cleanup"), icon: "wand.and.stars") {
                    HStack(spacing: 8) {
                        Button(L.t("btn_dedup")) { store.batchDeduplicate() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)
                        Button(L.t("btn_sort")) { store.batchSortTags() }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(14)
        }
    }

    // MARK: Right Tab 2 - AI Auto-Captioner (Structured Cards + Pinned Action Footer)
    private var aiCaptionTab: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Card 1: Connection
                    inspectorCard(title: L.t("card_ai_conn"), icon: "cpu") {
                        Picker("", selection: $store.aiProvider) {
                            ForEach(AIProviderPreset.allCases) { p in
                                Text(p.rawValue).tag(p)
                            }
                        }
                        .labelsHidden()
                        .controlSize(.small)

                        DisclosureGroup(isExpanded: $showAIConnectionDetails) {
                            VStack(alignment: .leading, spacing: 9) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L.t("ai_endpoint"))
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundColor(.white.opacity(0.5))
                                    darkTextField("http://127.0.0.1:11434/v1/chat/completions", text: $store.aiEndpoint, monospaced: true)
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L.t("ai_model"))
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundColor(.white.opacity(0.5))
                                    darkTextField("qwen2.5vl:7b", text: $store.aiModel, monospaced: true)
                                }
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L.t("ai_key"))
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundColor(.white.opacity(0.5))
                                    darkSecureField("sk-…", text: $store.aiApiKey)
                                }
                            }
                            .padding(.top, 8)
                        } label: {
                            HStack {
                                Text(L.t("conn_details"))
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundColor(.white.opacity(0.75))
                                Spacer()
                                Text(store.aiModel)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(.white.opacity(0.45))
                                    .lineLimit(1)
                            }
                        }
                        .tint(.white.opacity(0.5))
                    }

                    // Card 2: Caption Rules
                    inspectorCard(title: L.t("card_ai_rules"), icon: "text.badge.star") {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L.t("ai_style"))
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.5))
                            Picker("", selection: $store.aiStyle) {
                                ForEach(CaptionStylePreset.allCases) { s in
                                    Text(s.rawValue).tag(s)
                                }
                            }
                            .labelsHidden()
                            .controlSize(.small)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(L.t("ai_write_mode"))
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.5))
                            Picker("", selection: $store.aiWriteMode) {
                                ForEach(AIWriteMode.allCases) { m in
                                    Text(m.rawValue).tag(m)
                                }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                            .controlSize(.small)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(L.t("trigger_ph"))
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.5))
                            darkTextField("e.g. sks_style", text: $store.aiTriggerPrefix)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(L.t("ai_prompt"))
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.white.opacity(0.5))
                            TextEditor(text: $store.aiPrompt)
                                .font(.system(size: 11.5))
                                .foregroundColor(.white.opacity(0.9))
                                .scrollContentBackground(.hidden)
                                .padding(8)
                                .background(bgInput)
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(strokeInput, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .frame(height: 76)
                        }
                    }
                }
                .padding(14)
            }

            Rectangle().fill(strokeSubtle).frame(height: 1)

            // Pinned Action Footer
            VStack(alignment: .leading, spacing: 8) {
                if store.isRunningAI {
                    ProgressView(value: store.aiProgressFraction)
                        .tint(accent)
                    Text(store.aiProgressText)
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.6))
                        .lineLimit(1)
                    Button(L.t("ai_stop")) { store.stopAI() }
                        .buttonStyle(.bordered)
                        .tint(.red)
                        .controlSize(.regular)
                        .frame(maxWidth: .infinity)
                } else {
                    if !store.aiProgressText.isEmpty {
                        Text(store.aiProgressText)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                    HStack(spacing: 8) {
                        Button(L.t("ai_run_one")) { store.runAIOnCurrent() }
                            .buttonStyle(.bordered)
                            .controlSize(.regular)
                            .frame(maxWidth: .infinity)
                            .disabled(store.currentId == nil)
                        Button(L.t("ai_run_batch")) { store.runAIOnBatch() }
                            .buttonStyle(.borderedProminent)
                            .tint(accent)
                            .controlSize(.regular)
                            .frame(maxWidth: .infinity)
                            .disabled(store.items.isEmpty)
                    }
                }
            }
            .padding(12)
            .background(bgChrome)
        }
    }
}

// MARK: - AppDelegate & Entrypoint

final class TagCraftAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icns = Bundle.main.url(forResource: "TagCraft", withExtension: "icns"),
           let img = NSImage(contentsOf: icns) {
            NSApplication.shared.applicationIconImage = img
        }
        let args = CommandLine.arguments.dropFirst().filter { !$0.hasPrefix("-") }
        if let first = args.first {
            let url = URL(fileURLWithPath: first)
            Task { @MainActor in TagCraftStore.shared.loadFolder(url) }
        }
    }

    func applicationWillResignActive(_ notification: Notification) {
        Task { @MainActor in TagCraftStore.shared.flushAll() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { TagCraftStore.shared.flushAll() }
    }
}

struct TagCraftApp: App {
    @NSApplicationDelegateAdaptor(TagCraftAppDelegate.self) var appDelegate
    @ObservedObject private var store = TagCraftStore.shared

    var body: some Scene {
        Window("TagCraft", id: "main") {
            TagCraftRootView(store: store, annotator: store.annotator)
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Dataset Folder…") { store.openFolderPanel() }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Save All Captions") { store.flushAll() }
                    .keyboardShortcut("s", modifiers: .command)
            }
            CommandMenu("Dataset") {
                Button("Previous Image") { store.stepSelection(delta: -1) }
                    .keyboardShortcut(.upArrow, modifiers: .command)
                Button("Next Image") { store.stepSelection(delta: 1) }
                    .keyboardShortcut(.downArrow, modifiers: .command)
                Divider()
                Button("Select All Filtered") { store.selectAllFiltered() }
                    .keyboardShortcut("a", modifiers: [.command, .shift])
                Button("Undo Last Batch") { store.undoLastBatch() }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
                    .disabled(!store.canUndoBatch)
            }
            CommandMenu("Annotate") {
                Button("Select Tool") { store.annotator.activeTool = .select }
                    .keyboardShortcut("1", modifiers: .command)
                Button("Rectangle Tool") { store.annotator.activeTool = .rectangle }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Polygon Tool") { store.annotator.activeTool = .polygon }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Point Tool") { store.annotator.activeTool = .point }
                    .keyboardShortcut("4", modifiers: .command)
                Divider()
                Button("Delete Selected Shape") {
                    if let idx = store.currentIndex, let sel = store.annotator.selectedShapeId {
                        store.annotator.deleteShape(sel, from: store.items[idx])
                    }
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(store.annotator.selectedShapeId == nil)
                Button("Undo Shape Edit") {
                    if let idx = store.currentIndex {
                        store.annotator.undo(for: store.items[idx])
                    }
                }
                .keyboardShortcut("z", modifiers: [.command, .option])
            }
        }
    }
}

@main
enum TagCraftEntry {
    @inline(__always)
    private static func requireCheck(_ cond: @autoclosure () -> Bool, _ msg: String) {
        if !cond() {
            fputs("SELF-TEST FAIL: \(msg)\n", stderr)
            exit(1)
        }
    }

    private static func writeTestPNG(to url: URL) throws {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 256,
            pixelsHigh: 256,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ), let pngData = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "TagCraftSelfTest", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create PNG data"])
        }
        try pngData.write(to: url)
    }

    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--version") || args.contains("-v") {
            print("TagCraft \(TAGCRAFT_VERSION)")
            return
        }
        if args.contains("--self-test") {
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("tagcraft-selftest-\(UUID().uuidString)")
            do {
                try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
            } catch {
                fputs("SELF-TEST FAIL: cannot create temp dir: \(error)\n", stderr)
                exit(1)
            }
            defer { try? FileManager.default.removeItem(at: tmp) }

            do {
                for name in ["01_shiba.png", "02_cat.png"] {
                    try writeTestPNG(to: tmp.appendingPathComponent(name))
                }
                try "1girl, smile, smile, outdoors".write(to: tmp.appendingPathComponent("01_shiba.txt"), atomically: true, encoding: .utf8)
            } catch {
                fputs("SELF-TEST FAIL: fixture setup error: \(error)\n", stderr)
                exit(1)
            }

            MainActor.assumeIsolated {
                let s = TagCraftStore()
                s.loadFolder(tmp)
                requireCheck(s.items.count == 2, "expected 2 loaded images")
                requireCheck(s.items[0].tags.count == 4, "expected 4 tags on 01_shiba")
                s.batchScope = .filtered
                s.batchDeduplicate()
                requireCheck(s.items[0].tags == ["1girl", "smile", "outdoors"], "batchDeduplicate failed")
                s.batchPrepend("sks_style")
                requireCheck(s.items[0].tags.first == "sks_style" && s.items[1].tags.first == "sks_style", "batchPrepend failed")
                s.findInput = "outdoors"
                s.replaceInput = "sunlight"
                s.batchFindReplace()
                requireCheck(s.items[0].tags.contains("sunlight"), "batchFindReplace failed")
                s.undoLastBatch()
                requireCheck(s.items[0].tags.contains("outdoors"), "undoLastBatch failed")
                do {
                    let diskTxt = try String(contentsOf: tmp.appendingPathComponent("01_shiba.txt"), encoding: .utf8)
                    requireCheck(diskTxt == s.items[0].caption, "disk txt mismatch")
                } catch {
                    requireCheck(false, "cannot read 01_shiba.txt: \(error)")
                }

                // Annotation Engine self-test: LabelMe .json, YOLO export/import, COCO export, AI Grounding parser
                let box = AnnotationShape(
                    label: "shiba",
                    shapeType: .rectangle,
                    points: [AnnotationPoint(x: 20, y: 30), AnnotationPoint(x: 200, y: 220)]
                )
                let poly = AnnotationShape(
                    label: "ear",
                    shapeType: .polygon,
                    points: [AnnotationPoint(x: 40, y: 40), AnnotationPoint(x: 80, y: 40), AnnotationPoint(x: 60, y: 90)]
                )
                s.annotator.addShape(box, to: s.items[0])
                s.annotator.addShape(poly, to: s.items[0])
                let shibaJsonURL = tmp.appendingPathComponent("01_shiba.json")
                requireCheck(FileManager.default.fileExists(atPath: shibaJsonURL.path), "01_shiba.json not written")

                let yoloOut = tmp.appendingPathComponent("yolo_out")
                do {
                    let yRes = try s.annotator.exportYOLO(items: s.items, to: yoloOut)
                    requireCheck(yRes.files == 1 && yRes.classes == 2, "exportYOLO counts mismatch")
                    let cocoURL = tmp.appendingPathComponent("coco.json")
                    let cRes = try s.annotator.exportCOCO(items: s.items, to: cocoURL)
                    requireCheck(cRes.images == 2 && cRes.annotations == 2, "exportCOCO counts mismatch")

                    let parsedGrounding = try AnnotationManager.parseGroundingResponse(
                        "```json\n[{\"label\":\"dog\",\"bbox_2d\":[100,200,800,900]}]\n```",
                        imageSize: CGSize(width: 1000, height: 500)
                    )
                    requireCheck(parsedGrounding.count == 1 && parsedGrounding[0].label == "dog", "parseGroundingResponse label mismatch")
                    requireCheck(abs(parsedGrounding[0].points[0].x - 100) < 0.1 && abs(parsedGrounding[0].points[1].y - 450) < 0.1, "parseGroundingResponse coords mismatch")

                    // P0-1: AI parse failure must throw & never wipe existing annotations even in overwrite mode
                    var threwOnBadJSON = false
                    do {
                        _ = try AnnotationManager.parseGroundingResponse("not-valid-json", imageSize: CGSize(width: 256, height: 256))
                    } catch {
                        threwOnBadJSON = true
                    }
                    requireCheck(threwOnBadJSON, "parseGroundingResponse must throw on invalid JSON")

                    var threwOnMissingBbox = false
                    do {
                        _ = try AnnotationManager.parseGroundingResponse("[{\"label\":\"dog\"}]", imageSize: CGSize(width: 256, height: 256))
                    } catch {
                        threwOnMissingBbox = true
                    }
                    requireCheck(threwOnMissingBbox, "parseGroundingResponse must throw when no valid bbox_2d exists")

                    let jsonBeforeBadAI = try Data(contentsOf: shibaJsonURL)
                    var threwOnApplyBadAI = false
                    do {
                        _ = try s.annotator.applyAIGroundingResult(
                            "{\"error\":\"malformed\"}",
                            to: s.items[0],
                            expectedRevision: s.annotator.editRevision(for: s.items[0].imageURL),
                            overwrite: true
                        )
                    } catch {
                        threwOnApplyBadAI = true
                    }
                    requireCheck(threwOnApplyBadAI, "applyAIGroundingResult must throw on malformed AI output")
                    requireCheck(s.annotator.shapeCount(for: s.items[0].imageURL) == 2, "existing shapes cleared on AI parse failure")
                    let jsonAfterBadAI = try Data(contentsOf: shibaJsonURL)
                    requireCheck(jsonBeforeBadAI == jsonAfterBadAI, "01_shiba.json modified on AI parse failure")

                    // P1-1: editRevision protection against async AI overwrite after manual edit
                    let capRevBefore = s.items[0].editRevision
                    s.addTagToCurrent("manual_tag")
                    requireCheck(s.items[0].editRevision > capRevBefore, "editRevision did not increment on manual caption edit")
                    let capApplied = s.applyAICaptionResult("ai_overwrite", to: s.items[0].id, expectedRevision: capRevBefore, writeMode: .overwrite, prefix: "")
                    requireCheck(!capApplied && s.items[0].tags.contains("manual_tag"), "stale AI caption overwrote manual edit")

                    let annRevBefore = s.annotator.editRevision(for: s.items[0].imageURL)
                    let manualBox = AnnotationShape(label: "manual_box", shapeType: .rectangle, points: [AnnotationPoint(x: 10, y: 10), AnnotationPoint(x: 50, y: 50)])
                    s.annotator.addShape(manualBox, to: s.items[0])
                    requireCheck(s.annotator.editRevision(for: s.items[0].imageURL) > annRevBefore, "annotation editRevision did not increment")
                    let annOutcome = try s.annotator.applyAIGroundingResult(
                        "[{\"label\":\"ai_box\",\"bbox_2d\":[100,100,500,500]}]",
                        to: s.items[0],
                        expectedRevision: annRevBefore,
                        overwrite: true
                    )
                    requireCheck(annOutcome == .skippedDueToManualEdit && s.annotator.shapeCount(for: s.items[0].imageURL) == 3, "stale AI grounding overwrote manual shape")

                    // Reload verify
                    let s2 = TagCraftStore()
                    s2.loadFolder(tmp)
                    requireCheck(s2.annotator.shapeCount(for: s2.items[0].imageURL) == 3, "reloaded shape count mismatch")

                    // P0-2 & P1-1: Same-stem different-extension conflict & corrupted JSON backup
                    let conflictDir = tmp.appendingPathComponent("conflict_case")
                    try FileManager.default.createDirectory(at: conflictDir, withIntermediateDirectories: true)
                    try writeTestPNG(to: conflictDir.appendingPathComponent("cat.png"))
                    try writeTestPNG(to: conflictDir.appendingPathComponent("cat.jpg"))
                    try writeTestPNG(to: conflictDir.appendingPathComponent("dog.png"))
                    let catTxtURL = conflictDir.appendingPathComponent("cat.txt")
                    let catJsonURL = conflictDir.appendingPathComponent("cat.json")
                    try "existing_cat_caption".write(to: catTxtURL, atomically: true, encoding: .utf8)
                    let validCatJson = """
                    {"version":"2.3.0","shapes":[{"label":"cat","shape_type":"rectangle","points":[[10,10],[100,100]]}],"imagePath":"cat.png","imageHeight":256,"imageWidth":256}
                    """
                    try validCatJson.write(to: catJsonURL, atomically: true, encoding: .utf8)
                    let brokenJsonURL = conflictDir.appendingPathComponent("dog.json")
                    try "{corrupt json!!!".write(to: brokenJsonURL, atomically: true, encoding: .utf8)

                    let s3 = TagCraftStore()
                    s3.loadFolder(conflictDir)
                    requireCheck(s3.items.count == 3, "conflictDir expected 3 images")
                    guard let catPng = s3.items.first(where: { $0.filename == "cat.png" }),
                          let catJpg = s3.items.first(where: { $0.filename == "cat.jpg" }),
                          let dogPng = s3.items.first(where: { $0.filename == "dog.png" }) else {
                        requireCheck(false, "missing expected test items in conflictDir")
                        return
                    }
                    requireCheck(catPng.hasSidecarConflict && catJpg.hasSidecarConflict, "cat.png/cat.jpg should be flagged as sidecar conflict")
                    requireCheck(!dogPng.hasSidecarConflict, "dog.png should not be flagged as sidecar conflict")

                    // Verify corrupted dog.json was backed up and not overwritten
                    let dirEntries = try FileManager.default.contentsOfDirectory(at: conflictDir, includingPropertiesForKeys: nil)
                    let bakFiles = dirEntries.filter { $0.lastPathComponent.hasPrefix("dog.json.corrupt-") && $0.pathExtension == "bak" }
                    requireCheck(bakFiles.count == 1, "corrupted dog.json backup not created")
                    let brokenDisk = try String(contentsOf: brokenJsonURL, encoding: .utf8)
                    requireCheck(brokenDisk == "{corrupt json!!!", "corrupted dog.json was unexpectedly modified on load")
                    requireCheck(s3.annotator.lastIOError != nil, "expected IO error recorded for corrupted dog.json")

                    // Verify saving conflicted items does not overwrite shared cat.txt / cat.json
                    s3.updateCaption(for: catPng.id, newCaption: "overwrite_attempt", immediate: true)
                    let catTxtAfter = try String(contentsOf: catTxtURL, encoding: .utf8)
                    requireCheck(catTxtAfter == "existing_cat_caption", "conflicted save overwrote shared cat.txt")
                    requireCheck(s3.dirtyCaptionIds.contains(catPng.id), "conflicted caption should stay dirty")

                    s3.annotator.addShape(
                        AnnotationShape(label: "intruder", shapeType: .rectangle, points: [AnnotationPoint(x: 1, y: 1), AnnotationPoint(x: 50, y: 50)]),
                        to: catJpg
                    )
                    let catJsonAfter = try String(contentsOf: catJsonURL, encoding: .utf8)
                    requireCheck(catJsonAfter == validCatJson, "conflicted save overwrote shared cat.json")
                    requireCheck(s3.annotator.dirtyAnnotationIds.contains(catJpg.imageURL), "conflicted annotation should stay dirty")

                    // Verify non-conflicted dog.png caption still saves normally
                    s3.updateCaption(for: dogPng.id, newCaption: "good_dog", immediate: true)
                    let dogTxtAfter = try String(contentsOf: conflictDir.appendingPathComponent("dog.txt"), encoding: .utf8)
                    requireCheck(dogTxtAfter == "good_dog", "non-conflicted dog.txt did not save")

                    print("SELF-TEST PASS: v=\(TAGCRAFT_VERSION), images=\(s.items.count), shapes0=\(s2.annotator.shapeCount(for: s2.items[0].imageURL)), yolo=\(yRes.files), coco=\(cRes.annotations), conflictChecked=true, corruptBackup=true")
                } catch {
                    fputs("SELF-TEST FAIL: unexpected error: \(error)\n", stderr)
                    exit(1)
                }
            }
            return
        }
        TagCraftApp.main()
    }
}
