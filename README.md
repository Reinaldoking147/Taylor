# Taylor — Native macOS Local AI Coding Agent

**Taylor** is a native SwiftUI desktop client and autonomous coding agent for macOS powered by `llama.cpp` (`llama-server`). Designed for local GPU execution (Metal & Vulkan/MoltenVK), it combines persistent project context, multimodal vision, local voice transcription, remote Telegram control, and toggleable Hermes-style agent tools.

## Key Features

- **100% Local GPU Inference:** Connects directly to `llama-server` on `http://localhost:8080` with automatic server lifecycle management, dynamic context sizing, and KV cache quantization.
- **Persistent Project Brain:** Manage per-project `SOUL.md` (persona & style), `AGENT.md` (technical architecture rules), and `MEMORY.md` (learned session summaries) directly in the sidebar.
- **7 Toggleable Agent Tools (Hermes-Style):**
  1. **Read & Search Files:** List directories, inspect line ranges, and search code across your workspace.
  2. **Surgical Code Patching:** Apply exact single-occurrence patches with automatic Swift brace validation.
  3. **Terminal & Python Execution:** Run diagnostics, builds, and scripts inside the project root.
  4. **Web Search:** Query live documentation and solutions without API keys.
  5. **Reusable Skills (`SKILL.md`):** Create and load custom Markdown workflows in `~/.taylor/skills/`.
  6. **Scheduled Tasks:** Run periodic background prompts while the app is active.
  7. **Auto-Fix Build Loop:** Automatically runs `xcodebuild` / `swift build` after edits and self-heals compiler errors (up to 3 attempts).
- **Safe Mode vs. Autopilot:** Require one-click approval before file modifications or shell commands, or let the agent run autonomously.
- **Multimodal Vision & Voice:** Attach `.png`, `.jpg`, or `.webp` images (via `--mmproj`) and transcribe audio locally using `whisper.cpp`.
- **Telegram Bridge:** Control your local agent remotely from your phone via Telegram Bot polling.
- **Automatic System Localization:** Adapts automatically to macOS language settings (**English**, **Português**, and **Español**).

## Requirements & Setup

1. **macOS 14.0+** and **Xcode 15+**.
2. Compile `llama.cpp` at `~/llama.cpp/build/bin/llama-server` (and optionally `whisper.cpp` at `~/whisper.cpp/build/bin/whisper-cli`).
3. Place your `.gguf` models inside `~/ModelosIA/` (e.g., `Qwen2.5-Coder-7B-Instruct-Q4_K_M.gguf`, `Qwen3.5-9B-Q4_K_M.gguf`).
4. Open `Taylor.xcodeproj` in Xcode and press **`Cmd + R`**.
