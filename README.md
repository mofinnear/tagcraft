# TagCraft

Native macOS AI dataset captioning & visual annotation studio for image training workflows.

Built with SwiftUI & AppKit (`arm64` + `x86_64` Universal, macOS 13.0+).

## Features

- **Dual-Mode Darkroom Studio (`Caption` + `Annotate`)**
  - **Caption Mode**: Automatically pairs images with same-name `.txt` caption files with atomic auto-save. Toggle cleanly between interactive **Tag Chips** (with autocomplete) and **Raw `.txt`** editor.
  - **Annotate Mode**: Interactive canvas with **Rectangle**, **Polygon**, and **Keypoint** tools, zoom/pan, per-class vivid colors, drag-to-move/resize with undo, and automatic atomic read/write of standard **LabelMe `.json`** files (never overwrites `.txt` captions).
- **Global Tag Frequency & Batch Editing**
  - Real-time frequency bars across the entire dataset with one-click filtering & global tag deletion.
  - Batch prepend trigger words, append tags, find & replace (with Regex), deduplicate, sort A–Z, and **1-click batch undo**.
- **Zero-Dependency AI Auto-Captioning & 2D Object Detection**
  - Connects directly to local **Ollama**, **Apple Silicon MLX / LM Studio**, or any **OpenAI-compatible Vision API** (e.g. `Qwen2.5-VL`, `GPT-4o`).
  - Supports both image captioning and 2D bounding-box detection (`bbox_2d`) with live progress and instant cancellation.
- **Format Interoperability**
  - Native same-name `.txt` + LabelMe `.json` storage.
  - One-click **Export YOLO** (`.txt` + `classes.txt`), **Export COCO** (`annotations.json`), and **Import YOLO**.
- **Multilingual**: English, 简体中文, 繁體中文, 日本語, 한국어.

## Build & Install

```bash
./build_tagcraft.sh               # Build universal app and install to /Applications/TagCraft.app
./build_tagcraft.sh --release 1.1.1  # Package universal DMG + SHA256SUMS.txt in dist/
```

## License

[AI Equilibrium License 1.0 (AEL-1.0)](https://github.com/mofinnear/ai-equilibrium-license) — see [LICENSE](LICENSE).
