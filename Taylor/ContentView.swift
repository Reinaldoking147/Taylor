import SwiftUI
import Combine
import UniformTypeIdentifiers
import AppKit
import Speech
import AVFoundation

enum AppThemeMode: String, CaseIterable, Identifiable {
    case system = "Sistema"
    case pastel = "Pastel"
    case white = "Branco"
    case black = "Preto"
    var id: String { rawValue }
}

enum ReasoningLevel: String, CaseIterable, Identifiable {
    case off = "Desativado"
    case low = "Pouco"
    case medium = "Médio"
    case high = "Muito"
    case genius = "Gênio"
    var id: String { rawValue }

    var apiEffort: String {
        switch self {
        case .off: return "none"
        case .low: return "low"
        case .medium: return "medium"
        case .high: return "high"
        case .genius: return "high"
        }
    }

    var systemInstruction: String {
        let openTag = "<" + "think" + ">"
        let closeTag = "</" + "think" + ">"
        switch self {
        case .off:
            return "Responda de forma direta e objetiva sem gerar blocos de raciocínio interno."
        case .low:
            return "OBRIGATÓRIO: Antes da resposta final, escreva seu raciocínio breve dentro das tags \(openTag) ... \(closeTag)."
        case .medium:
            return "OBRIGATÓRIO: Antes da resposta final, analise o problema passo a passo dentro das tags \(openTag) ... \(closeTag) e depois entregue a resposta limpa fora das tags."
        case .high:
            return "OBRIGATÓRIO: Antes da resposta final, pense profundamente avaliando casos de borda e alternativas dentro das tags \(openTag) ... \(closeTag)."
        case .genius:
            return "Modo Gênio: OBRIGATÓRIO antes da resposta final fazer uma análise exaustiva passo a passo dentro das tags \(openTag) ... \(closeTag), verificando arquitetura, segurança e performance antes de concluir fora das tags."
        }
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}

struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: String
    var content: String
    var thinking: String = ""
    var isThinkingPhase: Bool = false
    var toolSteps: [String] = []
    var pendingToolTag: String? = nil
    let attachedFileName: String?
    var modelUsed: String = ""
    var tokenCount: Int = 0
    var elapsedSeconds: Double = 0
    var tokensPerSecond: Double = 0
}

struct ModelOption: Identifiable, Hashable {
    let id: String
    var baseName: String {
        let clean = URL(fileURLWithPath: id).lastPathComponent.replacingOccurrences(of: ".gguf", with: "")
        if let dashRange = clean.range(of: "-", options: .backwards) {
            return String(clean[..<dashRange.lowerBound])
        }
        return clean
    }
    var sizeBadge: String {
        let clean = URL(fileURLWithPath: id).lastPathComponent.replacingOccurrences(of: ".gguf", with: "")
        if let dashRange = clean.range(of: "-", options: .backwards) {
            return String(clean[dashRange.upperBound...]).uppercased()
        }
        return "GGUF"
    }
}

@MainActor
final class LocalCoderViewModel: ObservableObject {
    @Published var messages: [ChatMessage] = []
    @Published var inputText: String = ""
    @Published var isGenerating: Bool = false
    @Published var availableModels: [ModelOption] = [ModelOption(id: "Qwen2.5-Coder-7B-Instruct-Q4_K_M")]
    @Published var selectedModel: String = UserDefaults.standard.string(forKey: "Taylor_SelectedModel") ?? "Qwen2.5-Coder-7B-Instruct-Q4_K_M" {
        didSet { UserDefaults.standard.set(selectedModel, forKey: "Taylor_SelectedModel") }
    }
    @Published var isServerOnline: Bool = false
    @Published var isResettingServer: Bool = false
    @Published var statusText: String = "Iniciando GPU..."
    @Published var attachedFileURL: URL? = nil
@Published var projectContextFiles: [URL] = [] {
        didSet { persistProjectContextFiles() }
    }
    @Published var projectRootURL: URL

    @Published var soulText: String = ""
    @Published var agentText: String = ""
    @Published var memoryText: String = ""
    @Published var hasSoulFile: Bool = false
    @Published var hasAgentFile: Bool = false
    @Published var hasMemoryFile: Bool = false
    @Published var isSidebarOpen: Bool = true
    @Published var themeMode: AppThemeMode = AppThemeMode(rawValue: UserDefaults.standard.string(forKey: "SwiftCoderChat_ThemeMode") ?? "Pastel") ?? .pastel {
        didSet { UserDefaults.standard.set(themeMode.rawValue, forKey: "SwiftCoderChat_ThemeMode") }
    }
    @Published var appLanguage: AppLanguage = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "Taylor_AppLanguage") ?? "system") ?? .system {
        didSet { UserDefaults.standard.set(appLanguage.rawValue, forKey: "Taylor_AppLanguage") }
    }
    @Published var reasoningLevel: ReasoningLevel = ReasoningLevel(rawValue: UserDefaults.standard.string(forKey: "Taylor_ReasoningLevel") ?? "Médio") ?? .medium {
        didSet { UserDefaults.standard.set(reasoningLevel.rawValue, forKey: "Taylor_ReasoningLevel") }
    }
    @Published var isGlassEnabled: Bool = false {
        didSet { UserDefaults.standard.set(isGlassEnabled, forKey: "SwiftCoderChat_GlassEnabled") }
    }
    @Published var telegramBotToken: String = UserDefaults.standard.string(forKey: "SwiftCoderChat_TGToken") ?? "" {
        didSet { UserDefaults.standard.set(telegramBotToken, forKey: "SwiftCoderChat_TGToken"); if isTelegramEnabled && !telegramBotToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { startTelegramPolling() } }
    }
    @Published var telegramAllowedChatId: String = UserDefaults.standard.string(forKey: "SwiftCoderChat_TGChatId") ?? "" {
        didSet { UserDefaults.standard.set(telegramAllowedChatId, forKey: "SwiftCoderChat_TGChatId") }
    }
    @Published var isTelegramEnabled: Bool = UserDefaults.standard.bool(forKey: "SwiftCoderChat_TGEnabled") {
        didSet {
            UserDefaults.standard.set(isTelegramEnabled, forKey: "SwiftCoderChat_TGEnabled")
            if isTelegramEnabled { startTelegramPolling() } else { telegramTask?.cancel() }
        }
    }
    @Published var telegramStatus: String = "Desativado"
    private var telegramTask: Task<Void, Never>?
    private var generationTask: Task<Void, Never>?
    private var telegramLastUpdateId: Int = UserDefaults.standard.integer(forKey: "SwiftCoderChat_TGLastUpdate")

    @Published var lastExecutionOutput: String? = nil
    @Published var memoryNotification: String? = nil
    @Published var toolsManager = TaylorToolsManager()
    @Published var trackedProjects: [String] = TaylorBrainEngine.shared.listTrackedProjects()
    @Published var workspaceManager = TaylorWorkspaceManager()
    @Published var newBotName: String = "" 
    private var autoHealAttempts: Int = 0
    private var thinkingRecoveryAttempts: Int = 0
    private var toolLoopRounds: Int = 0
    private var executedToolTagsInTurn: Set<String> = []
    @Published var isRunningScript: Bool = false
    @Published var isRebuildingApp: Bool = false
    var taylorRepoURL: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent() }
    var canRebuildSelf: Bool {
        #if DEBUG
        return FileManager.default.fileExists(atPath: taylorRepoURL.appendingPathComponent("Taylor.xcodeproj").path)
        #else
        return false
        #endif
    }
    func rebuildAndRestartSelf() {
        guard canRebuildSelf, !isRebuildingApp else { return }
        isRebuildingApp = true
        statusText = "Recompilando..."
        let repoPath = taylorRepoURL.path
        Task.detached(priority: .userInitiated) {
            let cmd = "rm -rf \"/Volumes/Hd Servidor/Xcode/Intermediates.noindex/XCBuildData\" && cd \"\(repoPath)\" && xcodebuild -scheme Taylor -destination \"platform=macOS\" -configuration Debug build CODE_SIGNING_ALLOWED=NO >/tmp/taylor_rebuild.log 2>&1 && if [ -d \"/Volumes/Hd Servidor/Xcode/Products/Debug/Taylor.app\" ]; then (sleep 0.8; open -n \"/Volumes/Hd Servidor/Xcode/Products/Debug/Taylor.app\") & exit 0; elif [ -d \"/tmp/TaylorSelfRestart/Build/Products/Debug/Taylor.app\" ]; then (sleep 0.8; open -n \"/tmp/TaylorSelfRestart/Build/Products/Debug/Taylor.app\") & exit 0; else exit 1; fi"
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
            proc.arguments = ["-c", cmd]
            try? proc.run()
            proc.waitUntilExit()
            let ok = proc.terminationStatus == 0
            await MainActor.run {
                self.isRebuildingApp = false
                if ok { NSApp.terminate(nil) } else { let logErr = (try? String(contentsOfFile: "/tmp/taylor_rebuild.log", encoding: .utf8))?.components(separatedBy: .newlines).filter { $0.contains("error:") }.suffix(3).joined(separator: "\n") ?? ""; self.statusText = self.isServerOnline ? "Online" : "Offline"; self.lastExecutionOutput = "❌ Falha ao recompilar:\n" + (logErr.isEmpty ? "Veja /tmp/taylor_rebuild.log" : logErr) }
            }
        }
    }

    private let maxHistoryWindow = 12
    private let savedProjectKey = "SwiftCoderChat_LastProjectPath"
    private let serverPort = 8080
    private var serverProcess: Process?
    private var healthMonitorTask: Task<Void, Never>?

    var projectName: String { projectRootURL.lastPathComponent }
    var soulFileURL: URL { projectRootURL.appendingPathComponent("SOUL.md") }
    var agentFileURL: URL { projectRootURL.appendingPathComponent("AGENT.md") }
    var memoryFileURL: URL { projectRootURL.appendingPathComponent("MEMORY.md") }

    var currentModelOption: ModelOption {
        availableModels.first(where: { $0.id == selectedModel }) ?? ModelOption(id: selectedModel)
    }

    init() {
        if let savedPath = UserDefaults.standard.string(forKey: "SwiftCoderChat_LastProjectPath"),
           FileManager.default.fileExists(atPath: savedPath) {
            self.projectRootURL = URL(fileURLWithPath: savedPath)
        } else {
            self.projectRootURL = URL(fileURLWithPath: "\(FileManager.default.homeDirectoryForCurrentUser.path)/Desktop/TotalFocus")
        }
        Task { @MainActor in DispatchQueue.main.async { self.loadProjectContextFiles() } }
        Task {
            if await self.checkServerHealth() {
                self.isServerOnline = true
                self.statusText = "Online"
            } else {
                self.resetLlamaServer()
            }
        }
        startHealthMonitor()
        if isTelegramEnabled { startTelegramPolling() }
    
        NotificationCenter.default.addObserver(forName: NSNotification.Name("TaylorMemoryUpdated"), object: nil, queue: .main) { [weak self] _ in
            guard let vm = self else { return }
            Task { @MainActor in
                vm.loadProjectContextFiles()
                vm.refreshTrackedProjects()
                vm.memoryNotification = "🧠 Taylor memorizou um novo aprendizado no MEMORY.md"
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if vm.memoryNotification?.hasPrefix("🧠") == true { vm.memoryNotification = nil }
            }
        }
        NotificationCenter.default.addObserver(forName: NSNotification.Name("TaylorScheduledPrompt"), object: nil, queue: .main) { [weak self] note in
            guard let vm = self, let prompt = note.object as? String else { return }
            Task { @MainActor in
                if !vm.isGenerating {
                    vm.sendMessage(overrideText: "[ROTINA AGENDADA]: \(prompt)")
                }
            }
        }
    }

    deinit {
        healthMonitorTask?.cancel()
        telegramTask?.cancel()
        serverProcess?.terminate()
    }

    func startHealthMonitor() {
        healthMonitorTask?.cancel()
        healthMonitorTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                if isResettingServer || isGenerating { continue }
                let online = await checkServerHealth()
                if online != self.isServerOnline {
                    withAnimation(.snappy(duration: 0.2)) {
                        self.isServerOnline = online
                        self.statusText = online ? "Online" : "Offline"
                    }
                }
            }
        }
    }

    func checkServerHealth() async -> Bool {
        guard let url = URL(string: "http://localhost:\(serverPort)/v1/models") else { return false }
        var req = URLRequest(url: url)
        req.timeoutInterval = 4.0
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            if let http = response as? HTTPURLResponse, http.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let list = json["data"] as? [[String: Any]], !list.isEmpty {
                if let activeId = list.first?["id"] as? String {
                    let cleanId = URL(fileURLWithPath: activeId).lastPathComponent.replacingOccurrences(of: ".gguf", with: "")
                    if !cleanId.isEmpty && self.availableModels.contains(where: { $0.id == cleanId }) && self.selectedModel != cleanId {
                        self.selectedModel = cleanId
                    }
                }
                return true
            }
        } catch {}
        return false
    }

    func resetLlamaServer() {
        guard !isResettingServer else { return }
        isResettingServer = true
        isServerOnline = false
        statusText = "Reiniciando..."

        Task {
            serverProcess?.terminate()
            serverProcess = nil

            let killProc = Process()
            killProc.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
            killProc.arguments = ["-f", "llama-server"]
            try? killProc.run()
            killProc.waitUntilExit()

            try? await Task.sleep(nanoseconds: 1_000_000_000)
            isResettingServer = false
            startLlamaServerIfNeeded(forceRestart: true)
        }
    }

        func syncLocalModelsList() {
        let modelsDir = "\(FileManager.default.homeDirectoryForCurrentUser.path)/ModelosIA"
        try? FileManager.default.createDirectory(atPath: modelsDir, withIntermediateDirectories: true)
        if let files = try? FileManager.default.contentsOfDirectory(atPath: modelsDir) {
            let ggufs = files.filter { $0.hasSuffix(".gguf") }
                .map { $0.replacingOccurrences(of: ".gguf", with: "") }
                .sorted()
            if !ggufs.isEmpty {
                self.availableModels = ggufs.map { ModelOption(id: $0) }
                if !ggufs.contains(self.selectedModel) {
                    self.selectedModel = ggufs.first ?? "Qwen2.5-Coder-7B-Instruct-Q4_K_M"
                }
            }
        }
    }

    func switchModel(to newModel: String) {
        guard newModel != selectedModel || !isServerOnline else { return }
        selectedModel = newModel
        resetLlamaServer()
    }

    func startLlamaServerIfNeeded(forceRestart: Bool = false) {
        syncLocalModelsList()
        let cleanModelName = URL(fileURLWithPath: selectedModel).lastPathComponent.replacingOccurrences(of: ".gguf", with: "")
        if selectedModel != cleanModelName { selectedModel = cleanModelName }
        let serverBin = "\(FileManager.default.homeDirectoryForCurrentUser.path)/llama.cpp/build/bin/llama-server"
        let modelPath = "\(FileManager.default.homeDirectoryForCurrentUser.path)/ModelosIA/\(cleanModelName).gguf"
        let icdPath = "/Volumes/Hd Servidor/Documentos/macOS/share/vulkan/icd.d/MoltenVK_icd.json"
        let vulkanLibDir = "/Volumes/Hd Servidor/Documentos/macOS/lib"

        guard FileManager.default.fileExists(atPath: serverBin) else {
            isServerOnline = false
            statusText = "Binário não encontrado"
            return
        }
        guard FileManager.default.fileExists(atPath: modelPath) else {
            isServerOnline = false
            statusText = "Modelo não encontrado"
            return
        }

        Task {
            if !forceRestart, await checkServerHealth() {
                isServerOnline = true
                statusText = "Online"
                return
            }

            var serverArgs: [String] = [
                "-m", modelPath,
                
                "--device", "Vulkan0",
                "-ngl", "99",
                "-c", "16384",
                "-ctk", "q8_0",
                "-ctv", "q8_0",
                "-b", "512",
                "-ub", "512",
                "--cache-prompt",
                "--cache-reuse", "256",
                
                "--port", "\(serverPort)"
            ]
            let mmprojPath = "\(FileManager.default.homeDirectoryForCurrentUser.path)/ModelosIA/Qwen3.5-9B-mmproj.gguf"
            if cleanModelName.lowercased().contains("qwen3.5") && FileManager.default.fileExists(atPath: mmprojPath) {
                serverArgs.append(contentsOf: ["--mmproj", mmprojPath])
            }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: serverBin)
            process.arguments = serverArgs

            var env = ProcessInfo.processInfo.environment
            if FileManager.default.fileExists(atPath: icdPath) {
                env["VK_ICD_FILENAMES"] = icdPath
            }
            if FileManager.default.fileExists(atPath: vulkanLibDir) {
                let existingDyld = env["DYLD_LIBRARY_PATH"] ?? ""
                env["DYLD_LIBRARY_PATH"] = existingDyld.isEmpty ? vulkanLibDir : "\(vulkanLibDir):\(existingDyld)"
            }
            process.environment = env
            process.standardOutput = Pipe()
            process.standardError = Pipe()

            do {
                try process.run()
                self.serverProcess = process

                statusText = "Carregando..."
                for _ in 0..<90 {
                    if !process.isRunning {
                        isServerOnline = false
                        statusText = "Falha ao abrir GPU"
                        return
                    }
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    if await checkServerHealth() {
                        withAnimation(.snappy(duration: 0.2)) {
                            self.isServerOnline = true
                            self.statusText = "Online"
                        }
                        return
                    }
                }
                isServerOnline = false
                statusText = "Offline (Timeout)"
            } catch {
                isServerOnline = false
                statusText = "Offline"
            }
        }
    }



    func syncOllamaAndReloadModels() async {
        statusText = "Buscando..."
        let script = [
            "import os, json, glob",
            "base = '/Volumes/Hd Servidor/OllamaModels'",
            "out = os.path.expanduser('~/ModelosIA')",
            "os.makedirs(out, exist_ok=True)",
            "added = 0",
            "if os.path.exists(base):",
            "    for m in glob.glob(base + '/manifests/**/*', recursive=True):",
            "        if os.path.isfile(m):",
            "            parts = m.split('/')",
            "            name = parts[-2] + '-' + parts[-1] + '.gguf'",
            "            try:",
            "                data = json.load(open(m))",
            "                for layer in data.get('layers', []):",
            "                    if 'model' in layer.get('mediaType', ''):",
            "                        blob = os.path.join(base, 'blobs', layer['digest'].replace(':', '-'))",
            "                        if os.path.exists(blob):",
            "                            dst = os.path.join(out, name)",
            "                            if not os.path.exists(dst):",
            "                                os.symlink(blob, dst)",
            "                                added += 1",
            "            except Exception:",
            "                pass",
            "    cache_dir = os.path.join(base, 'llamacpp-cache')",
            "    for gguf in glob.glob(cache_dir + '/**/snapshots/**/*.gguf', recursive=True):",
            "        fname = os.path.basename(gguf)",
            "        if 'mmproj' in fname.lower(): continue",
            "        real_blob = os.path.realpath(gguf)",
            "        if os.path.exists(real_blob):",
            "            dst = os.path.join(out, fname)",
            "            if not os.path.exists(dst):",
            "                os.symlink(real_blob, dst)",
            "                added += 1",
            "ggufs = [f for f in os.listdir(out) if f.endswith('.gguf')]",
            "print(f'{added}:{len(ggufs)}')"
        ].joined(separator: "\n")

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        proc.arguments = ["-c", script]
        let pipe = Pipe()
        proc.standardOutput = pipe
        try? proc.run()
        proc.waitUntilExit()
        let outStr = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "0:0"
        let parts = outStr.split(separator: ":")
        let added = Int(parts.first ?? "0") ?? 0
        let totalDisk = Int(parts.last ?? "0") ?? 0
        if added > 0 || totalDisk != availableModels.count {
            resetLlamaServer()
        } else {
            _ = await fetchAvailableModels()
            statusText = isServerOnline ? "Online" : "Offline"
        }
    }


    @discardableResult
    func fetchAvailableModels() async -> Bool {
        guard let url = URL(string: "http://localhost:\(serverPort)/v1/models") else { return false }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let list = json["data"] as? [[String: Any]] {
                let names = list.compactMap { ($0["id"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent.replacingOccurrences(of: ".gguf", with: "") } }.sorted()
                if !names.isEmpty {
                    self.availableModels = names.map { ModelOption(id: $0) }
                    if !names.contains(self.selectedModel) {
                        self.selectedModel = names.first ?? "Qwen2.5-Coder-7B-Instruct-Q4_K_M"
                    }
                    return true
                }
            }
        } catch {}
        return false
    }

    func selectProjectFolder() {
        let panel = NSOpenPanel()
        panel.title = "Selecione a pasta raiz do projeto"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
panel.directoryURL = projectRootURL.deletingLastPathComponent()
if panel.runModal() == .OK, let url = panel.url {
withAnimation(.snappy(duration: 0.2)) {
self.projectRootURL = url
UserDefaults.standard.set(url.path, forKey: self.savedProjectKey)
self.attachedFileURL = nil
self.lastExecutionOutput = nil
self.messages.removeAll()
DispatchQueue.main.async { self.loadProjectContextFiles() }
}
}
}
func loadProjectContextFiles() {
if let soul = try? String(contentsOf: soulFileURL, encoding: .utf8) {
self.soulText = soul
self.hasSoulFile = true
} else {
self.soulText = ""
self.hasSoulFile = false
}
if let agent = try? String(contentsOf: agentFileURL, encoding: .utf8) {
self.agentText = agent
self.hasAgentFile = true
} else {
self.agentText = ""
            self.hasAgentFile = false
        }
        if let mem = try? String(contentsOf: memoryFileURL, encoding: .utf8) {
            self.memoryText = mem
            self.hasMemoryFile = true
        } else {
            self.memoryText = ""
            self.hasMemoryFile = false
        }
        self.restoreProjectContextFiles()
    }

    func saveMemoryFile() {
        let trimmed = memoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            try? FileManager.default.removeItem(at: memoryFileURL)
            hasMemoryFile = false
        } else {
            try? memoryText.write(to: memoryFileURL, atomically: true, encoding: .utf8)
            hasMemoryFile = true
        }
    }

    func memorizeEntry(_ text: String) {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM HH:mm"
        let stamp = formatter.string(from: Date())
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let snippet = String(clean.prefix(600))
        let entry = "\n- [\(stamp)] \(snippet)\n"
        memoryText += entry
        saveMemoryFile()
        withAnimation(.snappy(duration: 0.2)) {
            memoryNotification = "🧠 Informação aprendida e guardada na memória: \(String(clean.prefix(75)))..."
        }
        Task {
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            await MainActor.run {
                withAnimation(.snappy(duration: 0.2)) {
                    self.memoryNotification = nil
                }
            }
        }
    }
func saveSoulFile() {
let trimmed = soulText.trimmingCharacters(in: .whitespacesAndNewlines)
if trimmed.isEmpty {
try? FileManager.default.removeItem(at: soulFileURL)
hasSoulFile = false
} else {
try? soulText.write(to: soulFileURL, atomically: true, encoding: .utf8)
hasSoulFile = true
}
}
func saveAgentFile() {
let trimmed = agentText.trimmingCharacters(in: .whitespacesAndNewlines)
if trimmed.isEmpty {
try? FileManager.default.removeItem(at: agentFileURL)
hasAgentFile = false
} else {
try? agentText.write(to: agentFileURL, atomically: true, encoding: .utf8)
hasAgentFile = true
}
}
func persistActiveBotState() {
    guard var bot = workspaceManager.activeBot else { return }
    bot.attachedFilePaths = projectContextFiles.map { $0.path }
    workspaceManager.updateBot(bot)
    let items = messages.map { PersistedChatItem(role: $0.role, content: $0.content, thinking: $0.thinking, toolSteps: $0.toolSteps) }
    workspaceManager.saveChatHistory(for: bot.id, items: items)
}

func openBotWorkspace(_ bot: TaylorBotWorkspace) {
    persistActiveBotState()
    withAnimation(.snappy(duration: 0.22)) {
        workspaceManager.activeBotID = bot.id
        if FileManager.default.fileExists(atPath: bot.projectPath) {
            self.projectRootURL = URL(fileURLWithPath: bot.projectPath)
            UserDefaults.standard.set(bot.projectPath, forKey: self.savedProjectKey)
            self.loadProjectContextFiles()
        }
        self.projectContextFiles = bot.attachedFilePaths.compactMap { FileManager.default.fileExists(atPath: $0) ? URL(fileURLWithPath: $0) : nil }
        self.messages = workspaceManager.loadChatHistory(for: bot.id).map {
            ChatMessage(role: $0.role, content: $0.content, thinking: $0.thinking, toolSteps: $0.toolSteps, attachedFileName: nil)
        }
        self.attachedFileURL = nil
        self.lastExecutionOutput = nil
    }
}

func closeActiveBotWorkspace() {
    persistActiveBotState()
    withAnimation(.snappy(duration: 0.22)) { workspaceManager.activeBotID = nil }
}

func createBotWithFolderPicker(name: String) {
    let panel = NSOpenPanel()
    panel.title = "Selecione a pasta do projeto para este Bot"
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    panel.directoryURL = projectRootURL.deletingLastPathComponent()
    if panel.runModal() == .OK, let url = panel.url {
        persistActiveBotState()
        openBotWorkspace(workspaceManager.createBot(name: name, folderURL: url))
    }
}

func persistProjectContextFiles() {
        let key = "SwiftCoderChat_ContextFiles_" + projectRootURL.path
        let paths = projectContextFiles.map { $0.path }
        UserDefaults.standard.set(paths, forKey: key)
        if var bot = workspaceManager.activeBot { bot.attachedFilePaths = paths; workspaceManager.updateBot(bot) }
    }

    func restoreProjectContextFiles() {
        let key = "SwiftCoderChat_ContextFiles_" + projectRootURL.path
        let paths = UserDefaults.standard.stringArray(forKey: key) ?? []
        let validURLs = paths.compactMap { path -> URL? in
            FileManager.default.fileExists(atPath: path) ? URL(fileURLWithPath: path) : nil
        }
        self.projectContextFiles = validURLs
    }

    func addProjectContextFiles() {
let panel = NSOpenPanel()
panel.title = "Adicionar arquivos do projeto ao contexto"
panel.canChooseFiles = true
panel.canChooseDirectories = false
panel.allowsMultipleSelection = true
panel.directoryURL = projectRootURL
if panel.runModal() == .OK { addProjectContextURLs(panel.urls) }
}
func addProjectContextURLs(_ urls: [URL]) {
withAnimation(.snappy(duration: 0.2)) {
for url in urls where url.isFileURL && !projectContextFiles.contains(url) { projectContextFiles.append(url) }
}
}
func removeProjectContextFile(_ url: URL) {
withAnimation(.snappy(duration: 0.2)) { projectContextFiles.removeAll { $0 == url } }
}
func importMarkdownFile(isSoul: Bool) {
let panel = NSOpenPanel()
panel.title = isSoul ? "Importar arquivo SOUL.md" : "Importar arquivo AGENT.md"
panel.canChooseFiles = true
panel.canChooseDirectories = false
panel.allowsMultipleSelection = false
if panel.runModal() == .OK, let url = panel.url,
let content = try? String(contentsOf: url, encoding: .utf8) {
if isSoul {
self.soulText = content
saveSoulFile()
} else {
self.agentText = content
saveAgentFile()
}
}
}
func clearChat() {
withAnimation(.snappy(duration: 0.22)) {
self.messages.removeAll()
self.attachedFileURL = nil
self.lastExecutionOutput = nil
}
}
func deleteMessage(_ id: UUID) {
withAnimation(.snappy(duration: 0.2)) {
messages.removeAll { $0.id == id }
}
}
    func startTelegramPolling() {
        telegramTask?.cancel()
        let token = telegramBotToken.components(separatedBy: .whitespacesAndNewlines).joined()
        guard !token.isEmpty else {
            telegramStatus = "Informe o Token"
            return
        }
        SFSpeechRecognizer.requestAuthorization { _ in }
        telegramStatus = "Conectado"
        telegramTask = Task {
            while !Task.isCancelled && isTelegramEnabled {
                await pollTelegramOnce(token: token)
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
            await MainActor.run { self.telegramStatus = "Desativado" }
        }
    }

    private func pollTelegramOnce(token: String) async {
        let offset = telegramLastUpdateId > 0 ? "?offset=\(telegramLastUpdateId + 1)&timeout=5" : "?timeout=5"
        guard let url = URL(string: "https://api." + "telegram.org/bot\(token)/getUpdates\(offset)") else {
            telegramStatus = "URL inválida"
            return
        }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                let raw = String(data: data, encoding: .utf8) ?? ""; telegramStatus = "HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0): \(String(raw.prefix(45)))"
                return
            }
            if let ok = json["ok"] as? Bool, !ok {
                let desc = json["description"] as? String ?? "Erro API"
                telegramStatus = "Erro: \(desc)"
                return
            }
            telegramStatus = "Conectado e ouvindo"
            guard let results = json["result"] as? [[String: Any]] else { return }
            for update in results {
                if let updateId = update["update_id"] as? Int {
                    telegramLastUpdateId = updateId
                    UserDefaults.standard.set(updateId, forKey: "SwiftCoderChat_TGLastUpdate")
                }
                guard let msg = update["message"] as? [String: Any],
                      let chat = msg["chat"] as? [String: Any],
                      let chatIdNum = chat["id"] as? Int64 else { continue }
                let chatIdStr = String(chatIdNum)
                let allowedId = telegramAllowedChatId.trimmingCharacters(in: .whitespacesAndNewlines)
                if !allowedId.isEmpty && chatIdStr != allowedId { continue }

                if let text = msg["text"] as? String, !text.isEmpty {
                    if text.trimmingCharacters(in: .whitespacesAndNewlines) == "/start" {
                        await sendTelegramReply(text: "🤖 Taylor conectado ao projeto: \(projectName)", chatId: chatIdStr, token: token)
                        continue
                    }
                    await handleIncomingTelegramPrompt(text: text, chatId: chatIdStr, token: token, isVoice: false)
                } else if let media = (msg["voice"] as? [String: Any]) ?? (msg["audio"] as? [String: Any]), let fileId = media["file_id"] as? String {
                    if let transcribed = await downloadAndTranscribeTelegramVoice(fileId: fileId, token: token), !transcribed.isEmpty {
                        if transcribed.hasPrefix("ERRO_INTERNO:") {
                            await sendTelegramReply(text: "⚠️ \(transcribed)", chatId: chatIdStr, token: token)
                        } else {
                            await handleIncomingTelegramPrompt(text: transcribed, chatId: chatIdStr, token: token, isVoice: true)
                        }
                    } else {
                        await sendTelegramReply(text: "⚠️ Falha na voz (verifique Ajustes > Teclado > Ditado em pt-BR no Mac).", chatId: chatIdStr, token: token)
                    }
                }
            }
        } catch {}
    }

                private func downloadAndTranscribeTelegramVoice(fileId: String, token: String) async -> String? {
        let cleanToken = token.components(separatedBy: .whitespacesAndNewlines).joined()
        let baseApi = "https://api." + "telegram.org"
        guard let infoURL = URL(string: "\(baseApi)/bot\(cleanToken)/getFile") else {
            return "ERRO_INTERNO: URL getFile inválida"
        }
        var infoReq = URLRequest(url: infoURL)
        infoReq.httpMethod = "POST"
        infoReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        infoReq.httpBody = try? JSONSerialization.data(withJSONObject: ["file_id": fileId])

        do {
            let (infoData, _) = try await URLSession.shared.data(for: infoReq)
            guard let infoJson = try? JSONSerialization.jsonObject(with: infoData) as? [String: Any],
                  let result = infoJson["result"] as? [String: Any],
                  let filePath = result["file_path"] as? String else {
                let rawResp = String(data: infoData, encoding: .utf8) ?? "vazio"
                return "ERRO_INTERNO: getFile retornou: \(String(rawResp.prefix(140)))"
            }

            guard let fileURL = URL(string: "\(baseApi)/file/bot\(cleanToken)/\(filePath)") else {
                return "ERRO_INTERNO: URL de download inválida: \(filePath)"
            }
            let (audioData, _) = try await URLSession.shared.data(from: fileURL)
            guard !audioData.isEmpty else {
                return "ERRO_INTERNO: Áudio baixado veio com 0 bytes"
            }

            let tmpDir = FileManager.default.temporaryDirectory
            let uid = UUID().uuidString
            let oggURL = tmpDir.appendingPathComponent("tg_\(uid).ogg")
            let wavURL = tmpDir.appendingPathComponent("tg_\(uid).wav")
            defer {
                try? FileManager.default.removeItem(at: oggURL)
                try? FileManager.default.removeItem(at: wavURL)
            }
            try audioData.write(to: oggURL)

            let conv = Process()
            conv.executableURL = URL(fileURLWithPath: "/usr/local/bin/ffmpeg")
            conv.arguments = ["-y", "-i", oggURL.path, "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", wavURL.path]
            let ffErr = Pipe()
            conv.standardError = ffErr
            try conv.run()
            conv.waitUntilExit()

            guard FileManager.default.fileExists(atPath: wavURL.path) else {
                let errStr = String(data: ffErr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                return "ERRO_INTERNO: ffmpeg falhou: \(String(errStr.suffix(120)))"
            }

            let whisperBin = "\(FileManager.default.homeDirectoryForCurrentUser.path)/whisper.cpp/build/bin/whisper-cli"
            let whisperModel = "\(FileManager.default.homeDirectoryForCurrentUser.path)/ModelosIA/ggml-base.bin"
            let wProc = Process()
            wProc.executableURL = URL(fileURLWithPath: whisperBin)
            wProc.arguments = ["-m", whisperModel, "-l", "pt", "-t", "8", "-nt", "-f", wavURL.path]
            let pipe = Pipe()
            let wErr = Pipe()
            wProc.standardOutput = pipe
            wProc.standardError = wErr
            try wProc.run()
            wProc.waitUntilExit()
            let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !text.isEmpty {
                return text
            }
            let errW = String(data: wErr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            return "ERRO_INTERNO: Whisper vazio: \(String(errW.suffix(120)))"
        } catch {
            return "ERRO_INTERNO: Exceção rede/processo: \(error.localizedDescription)"
        }
    }







    private func handleIncomingTelegramPrompt(text: String, chatId: String, token: String, isVoice: Bool) async {
        while isGenerating {
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        let prefix = isVoice ? "🎙️ [Android]: " : "📱 [Android]: "
        sendMessage(overrideText: prefix + text)
        try? await Task.sleep(nanoseconds: 500_000_000)
        while isGenerating {
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
        if let lastAnswer = messages.last(where: { $0.role == "assistant" })?.content, !lastAnswer.isEmpty {
            let cleanReply = String(lastAnswer.prefix(3900))
            await sendTelegramReply(text: cleanReply, chatId: chatId, token: token)
        }
    }

    private func sendTelegramReply(text: String, chatId: String, token: String) async {
        guard let url = URL(string: "https://api." + "telegram.org/bot\(token)") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 300
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let payload: [String: Any] = ["chat_id": chatId, "text": text]
        req.httpBody = try? JSONSerialization.data(withJSONObject: payload)
        _ = try? await URLSession.shared.data(for: req)
    }

        func stopGeneration() {
        generationTask?.cancel()
        generationTask = nil
        if isGenerating {
            if let lastIdx = messages.indices.last, messages[lastIdx].role == "assistant" {
                var msg = messages[lastIdx]
                msg.isThinkingPhase = false
                msg.content = msg.content.isEmpty ? "⏹️ Raciocínio interrompido." : msg.content + "\n\n⏹️ *[Interrompido]*"
                messages[lastIdx] = msg
            }
            isGenerating = false
        }
    }

    func sendMessage(overrideText: String? = nil) {
        self.autoHealAttempts = 0
        self.thinkingRecoveryAttempts = 0
        self.toolLoopRounds = 0
        self.executedToolTagsInTurn.removeAll()
let rawText = overrideText ?? inputText
let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
guard !trimmed.isEmpty, !isGenerating else { return }
var fullUserPrompt = trimmed
let fileName = attachedFileURL?.lastPathComponent
let fence = String(repeating: Character(UnicodeScalar(96)), count: 3)
let lowerTrimmed = trimmed.lowercased()
let isQuickChat = trimmed.count <= 25 && attachedFileURL == nil && !["arquivo", "codigo", "código", "swift", "erro", "bug", "revise", "analise", "crie", "altere", "mude", "script"].contains(where: { lowerTrimmed.contains($0) })
if !projectContextFiles.isEmpty && !isQuickChat {
for ctxURL in projectContextFiles {
if let ctxContent = try? String(contentsOf: ctxURL, encoding: .utf8) {
let ext = ctxURL.pathExtension.isEmpty ? "text" : ctxURL.pathExtension
fullUserPrompt += "\n\n--- ARQUIVO DO PROJETO: \(ctxURL.lastPathComponent) (\(ctxURL.path)) ---\n\(fence)\(ext)\n\(ctxContent)\n\(fence)"
}
}
}
var attachedImageBase64: String? = nil
if let fileURL = attachedFileURL {
    let ext = fileURL.pathExtension.lowercased()
    if ["png", "jpg", "jpeg", "webp"].contains(ext),
       let imgData = try? Data(contentsOf: fileURL) {
        let mime = ext == "png" ? "image/png" : (ext == "webp" ? "image/webp" : "image/jpeg")
        attachedImageBase64 = "data:\(mime);base64," + imgData.base64EncodedString()
    } else if let fileContent = try? String(contentsOf: fileURL, encoding: .utf8) {
        fullUserPrompt += "\n\n--- ARQUIVO ANEXADO: \(fileURL.lastPathComponent) (\(fileURL.path)) ---\n\(fence)\(ext.isEmpty ? "text" : ext)\n\(fileContent)\n\(fence)"
    }
}
let approxUserTokens = max(1, trimmed.count / 4)
let userMsg = ChatMessage(
role: "user",
content: trimmed,
attachedFileName: fileName,
tokenCount: approxUserTokens,
elapsedSeconds: 0.1,
tokensPerSecond: Double(approxUserTokens) / 0.1
)
withAnimation(.snappy(duration: 0.22)) {
self.messages.append(userMsg)
if overrideText == nil { self.inputText = "" }
self.attachedFileURL = nil
self.isGenerating = true
}
self.autoCleanContextIfNeeded()
self.autoCleanContextIfNeeded()
Task {
await self.streamLlamaResponse(latestFullPrompt: fullUserPrompt, imageDataURL: attachedImageBase64)
}
}
private func parseStreamText(_ raw: String) -> (thinking: String, answer: String, isStillThinking: Bool) {
let openTag = "<" + "think" + ">"
let closeTag = "</" + "think" + ">"
if let startRange = raw.range(of: openTag) {
let afterStart = raw[startRange.upperBound...]
if let endRange = afterStart.range(of: closeTag) {
let thinkPart = String(afterStart[..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
let answerPart = String(afterStart[endRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
return (thinkPart, answerPart, false)
} else {
let thinkPart = String(afterStart).trimmingCharacters(in: .whitespacesAndNewlines)
return (thinkPart, "", true)
}
}
return ("", raw.trimmingCharacters(in: .whitespacesAndNewlines), false)
}
private func autoCleanContextIfNeeded() {
    let maxKeptMessages = 8
    if messages.count > maxKeptMessages {
        let excess = messages.count - maxKeptMessages
        let removedSlice = Array(messages.prefix(excess))
        let summaryLines = removedSlice.compactMap { msg -> String? in
            let clean = msg.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { return nil }
            let prefix = msg.role == "user" ? "Usuário" : "Taylor"
            return "\(prefix): \(String(clean.prefix(120)))"
        }
        if !summaryLines.isEmpty {
            let compactSession = "Resumo de sessão limpa: " + summaryLines.joined(separator: " | ")
            memorizeEntry(compactSession)
        }
        withAnimation(.snappy(duration: 0.2)) {
            messages.removeFirst(excess)
            memoryNotification = "🧹 Sessão resumida no MEMORY.md e \(excess) mensagens antigas limpas."
        }
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await MainActor.run {
                withAnimation(.snappy(duration: 0.2)) {
                    if self.memoryNotification?.hasPrefix("🧹") == true {
                        self.memoryNotification = nil
                    }
                }
            }
        }
    }
}



private func streamLlamaResponse(latestFullPrompt: String, imageDataURL: String? = nil, existingAssistantIndex: Int? = nil) async {
guard let url = URL(string: "http://localhost:\(serverPort)/v1/chat/completions") else {
isGenerating = false
return
}
var apiMessages: [[String: Any]] = []
let fence = String(repeating: Character(UnicodeScalar(96)), count: 3)
var systemSections: [String] = [
"""
Você é um engenheiro sênior especialista em Swift e macOS trabalhando no projeto localizado em: \(projectRootURL.path).
Para editar arquivos do próprio Taylor (ContentView.swift, TaylorAgentTools.swift, etc.), use SEMPRE a tag [TOOL: self_evolve | file="ContentView.swift" | find="trecho_exato" | replace="novo_trecho"] em vez de blocos bash.
Para projetos externos, use [TOOL: patch_file | path="..." | find="..." | replace="..."] ou um bloco \(fence)bash com python3 validando apenas assert content.count(alvo) == 1 e contagem de chaves { == } (nunca valide contagem de linhas).
Se durante a conversa surgir uma decisão arquitetural, preferência importante ou regra permanente deste projeto, inclua no final da sua resposta a tag [MEMORIZAR: resumo curto em 1 frase] para que o sistema salve automaticamente no MEMORY.md.
"""
]
let trimmedSoul = soulText.trimmingCharacters(in: .whitespacesAndNewlines)
if !trimmedSoul.isEmpty {
systemSections.append("=== SOUL.md (Identidade e Estilo deste Projeto) ===\n\(trimmedSoul)")
}
let trimmedAgent = agentText.trimmingCharacters(in: .whitespacesAndNewlines)
if !trimmedAgent.isEmpty {
systemSections.append("=== AGENT.md (Regras Técnicas e Arquitetura deste Projeto) ===\n\(trimmedAgent)")
}
let trimmedMemory = memoryText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedMemory.isEmpty {
            systemSections.append("=== MEMORY.md (Aprendizados e Historico deste Projeto) ===\n\(trimmedMemory)")
        }
        systemSections.append(appLanguage.aiLanguagePrompt)
        let ragContext = TaylorBrainEngine.shared.retrieveRelevantKnowledge(for: latestFullPrompt, projectRoot: projectRootURL)
        if !ragContext.isEmpty {
            systemSections.append(ragContext)
        }
        if let enumerator = FileManager.default.enumerator(at: projectRootURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            var relPaths: [String] = []
            let basePrefix = projectRootURL.path + "/"
            while let fileURL = enumerator.nextObject() as? URL {
                let rel = fileURL.path.replacingOccurrences(of: basePrefix, with: "")
                if rel.hasPrefix(".git") || rel.contains(".xcodeproj/") || rel.contains("Assets.xcassets/") { continue }
                relPaths.append(rel)
                if relPaths.count >= 45 { break }
            }
            if !relPaths.isEmpty {
                systemSections.append("=== CAMINHOS REAIS DO PROJETO (\(projectRootURL.lastPathComponent)) ===\n" + relPaths.sorted().joined(separator: "\n"))
            }
        }
        let toolsPrompt = toolsManager.buildToolsSystemPrompt()
        if !toolsPrompt.isEmpty {
            systemSections.append("REGRA CRÍTICA DE EXECUÇÃO: Você NÃO é apenas um chat passivo. O aplicativo Taylor executa suas tags [TOOL: ...] diretamente no macOS. NUNCA diga que não tem acesso a arquivos, terminal ou compilação. Quando precisar agir, emita imediatamente a tag [TOOL: ...] correspondente.")
        }
        if !toolsPrompt.isEmpty {
            systemSections.append(toolsPrompt)
        }
        let isShortGreeting = latestFullPrompt.count <= 30
if isShortGreeting {
    systemSections.append("Responda em no máximo 2 frases curtas, de forma simpática e imediata, sem raciocínio longo.")
} else {
    systemSections.append("=== Nível de Raciocínio (\(reasoningLevel.rawValue)) ===\n\(reasoningLevel.systemInstruction)")
}
        let systemJoined = systemSections.joined(separator: "\n\n")
        apiMessages.append(["role": "system", "content": systemJoined])

        let totalCharBudget = 44_000
        let maxSafePromptChars = 32_000
        let safeUserPrompt: String
        if latestFullPrompt.count > maxSafePromptChars {
            let head = String(latestFullPrompt.prefix(maxSafePromptChars))
            safeUserPrompt = head + "\n\n[AVISO: O conteúdo anexado foi reduzido automaticamente para caber na janela de contexto.]"
        } else {
            safeUserPrompt = latestFullPrompt
        }

        var remainingHistoryChars = max(0, totalCharBudget - systemJoined.count - safeUserPrompt.count)
        let recentMessages = Array(messages.dropLast().suffix(maxHistoryWindow))
        var selectedHistory: [[String: Any]] = []
        for msg in recentMessages.reversed() {
            let clipped = String(msg.content.prefix(4_000))
            if clipped.count <= remainingHistoryChars {
                selectedHistory.insert(["role": msg.role, "content": clipped], at: 0)
                remainingHistoryChars -= clipped.count
            } else {
                break
            }
        }
        apiMessages.append(contentsOf: selectedHistory)
        if let imgURL = imageDataURL {
    let multiContent: [[String: Any]] = [
        ["type": "text", "text": safeUserPrompt],
        ["type": "image_url", "image_url": ["url": imgURL]]
    ]
    apiMessages.append(["role": "user", "content": multiContent])
} else {
    apiMessages.append(["role": "user", "content": safeUserPrompt])
}
let body: [String: Any] = [
"model": selectedModel,
"messages": apiMessages,
"stream": true,
"temperature": reasoningLevel == .off ? 0.15 : 0.35,
"repeat_penalty": 1.18,
"repeat_last_n": 256,
"presence_penalty": 0.45,
"frequency_penalty": 0.35,
"max_tokens": reasoningLevel == .off ? 1024 : 2048
]
let nativeTools = toolsManager.buildOpenAIToolsSchema(); if !nativeTools.isEmpty { body["tools"] = nativeTools; body["tool_choice"] = "auto" }
var request = URLRequest(url: url)
request.httpMethod = "POST"
request.setValue("application/json", forHTTPHeaderField: "Content-Type")
request.httpBody = try? JSONSerialization.data(withJSONObject: body)
let activeModel = selectedModel
var firstTokenTime: Date? = nil
let assistantIndex: Int
let priorThinking: String
let priorSteps: [String]
if let idx = existingAssistantIndex, messages.indices.contains(idx) {
    assistantIndex = idx
    priorThinking = messages[idx].thinking
    priorSteps = messages[idx].toolSteps
    messages[idx].content = ""
    messages[idx].isThinkingPhase = true
} else {
    let assistantPlaceholder = ChatMessage(
        role: "assistant",
        content: "",
        thinking: "",
        isThinkingPhase: false,
        attachedFileName: nil,
        modelUsed: activeModel
    )
    messages.append(assistantPlaceholder)
    assistantIndex = messages.count - 1
    priorThinking = ""
    priorSteps = []
}
let config = URLSessionConfiguration.default
config.timeoutIntervalForRequest = 600
config.timeoutIntervalForResource = 600
let customSession = URLSession(configuration: config)
do {
let (bytes, response) = try await customSession.bytes(for: request)
if let http = response as? HTTPURLResponse, http.statusCode != 200 {
    var errBody = ""
    for try await line in bytes.lines {
errBody += line }
    messages[assistantIndex] = ChatMessage(role: "assistant", content: "Erro HTTP \(http.statusCode): \(errBody)", thinking: "", isThinkingPhase: false, attachedFileName: nil, modelUsed: activeModel)
    isGenerating = false
    return
}
var accumulatedRaw = ""
var chunkCount = 0; var nativeToolCalls: [Int: (name: String, args: String)] = [:]
for try await line in bytes.lines {
let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
                let cleanLine = trimmedLine.hasPrefix("data: ") ? String(trimmedLine.dropFirst(6)) : trimmedLine
guard cleanLine != "[DONE]",
let data = cleanLine.data(using: .utf8),
let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
let choices = json["choices"] as? [[String: Any]],
let delta = choices.first?["delta"] as? [String: Any] else { continue }
if let tcArray = delta["tool_calls"] as? [[String: Any]] { for tc in tcArray { let i = tc["index"] as? Int ?? 0; var cur = nativeToolCalls[i] ?? (name: "", args: ""); if let fn = tc["function"] as? [String: Any] { if let n = fn["name"] as? String { cur.name += n }; if let a = fn["arguments"] as? String { cur.args += a } }; nativeToolCalls[i] = cur } }
let reasoningChunk = delta["reasoning_content"] as? String ?? ""
let contentChunk = delta["content"] as? String ?? ""
guard !reasoningChunk.isEmpty || !contentChunk.isEmpty else { continue }
chunkCount += 1
if firstTokenTime == nil { firstTokenTime = Date() }

let parsed: (thinking: String, answer: String, isStillThinking: Bool)
if !reasoningChunk.isEmpty || !messages[assistantIndex].thinking.isEmpty && !accumulatedRaw.contains("<think>") {
    let updatedThinking = messages[assistantIndex].thinking + reasoningChunk
    accumulatedRaw += contentChunk
    parsed = (updatedThinking, accumulatedRaw.trimmingCharacters(in: .whitespacesAndNewlines), contentChunk.isEmpty && accumulatedRaw.isEmpty)
} else {
    accumulatedRaw += contentChunk
    parsed = parseStreamText(accumulatedRaw)
}
let elapsed = max(0.1, Date().timeIntervalSince(firstTokenTime ?? Date()))
let tps = Double(chunkCount) / elapsed
let mergedThinking = parsed.thinking.isEmpty ? priorThinking : parsed.thinking
let updatedMsg = ChatMessage(
    role: "assistant",
    content: parsed.answer,
    thinking: mergedThinking,
    isThinkingPhase: parsed.isStillThinking,
    toolSteps: priorSteps,
    attachedFileName: nil,
    modelUsed: activeModel,
    tokenCount: chunkCount,
    elapsedSeconds: elapsed,
    tokensPerSecond: tps
)
messages[assistantIndex] = updatedMsg
}
var finalMsg = messages[assistantIndex]
finalMsg.isThinkingPhase = false
let thinkingTools = extractAllToolTags(from: finalMsg.thinking)
if extractAllToolTags(from: finalMsg.content).isEmpty && !thinkingTools.isEmpty {
    finalMsg.content = thinkingTools.joined(separator: "\n")
} else if finalMsg.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !finalMsg.thinking.isEmpty {
    if toolsManager.isEnabled(.projectFiles) && thinkingRecoveryAttempts < 1 {
        thinkingRecoveryAttempts += 1
        finalMsg.toolSteps.append("Inspecionou projeto automaticamente")
        messages[assistantIndex] = finalMsg
        let filesList = await toolsManager.executeToolCall(rawTag: "[TOOL: list_files | path=\"\"]", projectRoot: projectRootURL)
        let forceActionPrompt = "[SISTEMA]: Você apenas pensou mas não emitiu nenhuma tag [TOOL: ...] nem resposta final.\n\(filesList)\n\nEmita agora [TOOL: read_file | path=\"Taylor/ContentView.swift\" | start=1 | end=120] ou entregue sua resposta final diretamente fora das tags <think>."
        await streamLlamaResponse(latestFullPrompt: forceActionPrompt, existingAssistantIndex: assistantIndex)
        return
    }
    finalMsg.content = "⚠️ O modelo gerou apenas raciocínio interno sem resposta final."
}
if let rangeStart = finalMsg.content.range(of: "[MEMORIZAR:"),
   let rangeEnd = finalMsg.content[rangeStart.upperBound...].range(of: "]") {
    let memContent = String(finalMsg.content[rangeStart.upperBound..<rangeEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    let fullTagRange = rangeStart.lowerBound..<rangeEnd.upperBound
    finalMsg.content.removeSubrange(fullTagRange)
    finalMsg.content = finalMsg.content.trimmingCharacters(in: .whitespacesAndNewlines)
    if !memContent.isEmpty {
        memorizeEntry(memContent)
    }
}
messages[assistantIndex] = finalMsg
isServerOnline = true
statusText = "Online"

let capturedPrompt = latestFullPrompt
let capturedReply = finalMsg.content
let capturedRoot = projectRootURL
let capturedPort = serverPort
let capturedModel = selectedModel
Task.detached(priority: .utility) {
    await TaylorBrainEngine.shared.reflectAndLearn(
        userPrompt: capturedPrompt,
        assistantResponse: capturedReply,
        projectRoot: capturedRoot,
        serverPort: capturedPort,
        modelName: capturedModel
    )
}

let hadEmptyBashBlock = finalMsg.content.range(of: "```bash\\s*```", options: .regularExpression) != nil
finalMsg.content = finalMsg.content.replacingOccurrences(of: "```bash\\s*```", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
let isEmptyNarration = finalMsg.content.lowercased().hasPrefix("vou listar") || finalMsg.content.lowercased().hasPrefix("vou ler") || finalMsg.content.lowercased().hasPrefix("vou analisar")
let hasEmptyBash = hadEmptyBashBlock || (isEmptyNarration && extractAllToolTags(from: finalMsg.content).isEmpty)
if extractAllToolTags(from: finalMsg.content).isEmpty && hasEmptyBash && toolsManager.isEnabled(.projectFiles) {
    finalMsg.content = ""
    finalMsg.toolSteps.append("Listou arquivos automaticamente")
    messages[assistantIndex] = finalMsg
    let autoFiles = await toolsManager.executeToolCall(rawTag: "[TOOL: list_files | path=\"\"]", projectRoot: projectRootURL)
    let retryPrompt = "[ARQUIVOS REAIS DO PROJETO]:\n\(autoFiles)\n\nLeia o arquivo principal usando [TOOL: read_file | path=\"ContentView.swift\" | start=1 | end=120] ou responda diretamente."
    await streamLlamaResponse(latestFullPrompt: retryPrompt, existingAssistantIndex: assistantIndex)
    return
}

let nativeTags = convertNativeToolCallsToTags(nativeToolCalls); let rawTools = nativeTags.isEmpty ? extractAllToolTags(from: finalMsg.content) : nativeTags
let allTools = rawTools.filter { !executedToolTagsInTurn.contains($0) }
if !rawTools.isEmpty && allTools.isEmpty {
    finalMsg.content = stripAllToolTags(from: finalMsg.content)
    if finalMsg.content.isEmpty && !finalMsg.thinking.isEmpty {
        finalMsg.content = finalMsg.thinking
    }
    messages[assistantIndex] = finalMsg
    isGenerating = false
    persistActiveBotChat()
    return
}
if !allTools.isEmpty && toolLoopRounds >= 2 {
    let finalPrompt = "[SISTEMA - LIMITE DE FERRAMENTAS ATINGIDO]: Você já leu os arquivos necessários. NÃO emita nenhuma tag [TOOL: ...]. Escreva AGORA a resposta final completa e objetiva para o usuário."
    await streamLlamaResponse(latestFullPrompt: finalPrompt, existingAssistantIndex: assistantIndex)
    return
}
if !allTools.isEmpty && toolLoopRounds < 2 {
    toolLoopRounds += 1
    for t in allTools { executedToolTagsInTurn.insert(t) }
    finalMsg.content = stripAllToolTags(from: finalMsg.content)

    if let firstDanger = allTools.first(where: { isDangerousTool($0) }), toolsManager.requireConfirmationForDanger {
        finalMsg.pendingToolTag = firstDanger
        messages[assistantIndex] = finalMsg
        isGenerating = false
        return
    }

    var combinedOutputs: [String] = []
    for rawTag in allTools.prefix(5) {
        let stepName = humanStepLabel(for: rawTag)
        finalMsg.toolSteps.append(stepName)
        messages[assistantIndex] = finalMsg

        var activeTag = rawTag
        if activeTag.contains("self_evolve") && autoHealAttempts >= 1 && !activeTag.contains("final_attempt=") {
            activeTag = activeTag.replacingOccurrences(of: "]", with: " | final_attempt=\"true\"]")
        }

        let toolResult = await toolsManager.executeToolCall(rawTag: activeTag, projectRoot: projectRootURL)

        if toolResult.hasPrefix("SELF_EVOLVE_BUILD_ERROR|") {
            autoHealAttempts += 1
            let parts = toolResult.components(separatedBy: "|")
            let failedFile = parts.count > 1 ? parts[1] : "ContentView.swift"
            let errDetails = parts.count > 2 ? parts[2] : toolResult
            let healPrompt = """
            [FALHA NA AUTO-EVOLUÇÃO — Tentativa \(autoHealAttempts)/2]:
            A edição em '\(failedFile)' gerou erro de compilação no Xcode:
            \(errDetails)

            O erro já foi registrado no MEMORY.md para você nunca repeti-lo.
            Leia as linhas afetadas com [TOOL: read_file | ...] e emita um novo [TOOL: self_evolve | file="\(failedFile)" | find="..." | replace="..."] para corrigir.
            """
            await streamLlamaResponse(latestFullPrompt: healPrompt, existingAssistantIndex: assistantIndex)
            return
        }

        if activeTag.contains("self_evolve") && autoHealAttempts >= 1 && toolResult.contains("aplicada e compilada com sucesso") {
            memorizeEntry("[SOLUÇÃO APRENDIDA]: O Taylor corrigiu sozinho um erro de compilação durante a auto-evolução e validou via xcodebuild.")
        }

        var extraBuildCheck = ""
        if activeTag.contains("patch_file") && toolsManager.isEnabled(.autoFixBuild) && autoHealAttempts < 3 {
            autoHealAttempts += 1
            let buildOut = await toolsManager.executeToolCall(rawTag: "[TOOL: check_build]", projectRoot: projectRootURL)
            if buildOut.contains("error:") || buildOut.contains("BUILD FAILED") {
                extraBuildCheck = "\n[AUTO-CORREÇÃO (\(autoHealAttempts)/3)]:\n\(buildOut)"
            }
        }
        combinedOutputs.append("[\(stepName)]:\n\(toolResult)\(extraBuildCheck)")
    }

    let originalGoal = messages.last(where: { $0.role == "user" })?.content ?? ""
    let alreadyDone = executedToolTagsInTurn.joined(separator: ", ")
    let followUp = "[OBJETIVO DO USUÁRIO]: \(String(originalGoal.prefix(500)))\n[FERRAMENTAS JÁ EXECUTADAS - NÃO REPITA]: \(alreadyDone)\n\n" + combinedOutputs.joined(separator: "\n\n") + "\n\nCom base nesses resultados já obtidos, entregue agora a resposta final ao usuário sem repetir análises anteriores."
    await streamLlamaResponse(latestFullPrompt: followUp, existingAssistantIndex: assistantIndex)
    return
}
} catch {
isServerOnline = false
statusText = "Offline"
messages[assistantIndex] = ChatMessage(
role: "assistant",
content: "Erro ao conectar no llama-server: \(error.localizedDescription)",
thinking: "",
isThinkingPhase: false,
attachedFileName: nil,
modelUsed: activeModel
)
}
isGenerating = false
persistActiveBotChat()
}
func refreshTrackedProjects() {
    trackedProjects = TaylorBrainEngine.shared.listTrackedProjects()
}

func switchToTrackedProject(_ name: String) {
    let metaURL = TaylorBrainEngine.shared.projectsStorageRoot
        .appendingPathComponent(name)
        .appendingPathComponent("project_path.txt")
    if let savedPath = try? String(contentsOf: metaURL, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines),
       !savedPath.isEmpty,
       FileManager.default.fileExists(atPath: savedPath) {
        projectRootURL = URL(fileURLWithPath: savedPath)
        loadProjectContextFiles()
    }
}

func persistActiveBotChat() {
    guard let botID = workspaceManager.activeBotID else { return }
    let items = messages.map {
        PersistedChatItem(role: $0.role, content: $0.content, thinking: $0.thinking, toolSteps: $0.toolSteps)
    }
    workspaceManager.saveChatHistory(for: botID, items: items)
}

func activateBotWorkspace(_ bot: TaylorBotWorkspace) {
    persistActiveBotChat()
    workspaceManager.activeBotID = bot.id
    withAnimation(.snappy(duration: 0.2)) {
        if FileManager.default.fileExists(atPath: bot.projectPath) {
            self.projectRootURL = URL(fileURLWithPath: bot.projectPath)
            UserDefaults.standard.set(bot.projectPath, forKey: self.savedProjectKey)
            self.loadProjectContextFiles()
        }
        let savedItems = workspaceManager.loadChatHistory(for: bot.id)
        self.messages = savedItems.map {
            ChatMessage(role: $0.role, content: $0.content, thinking: $0.thinking, toolSteps: $0.toolSteps, attachedFileName: nil)
        }
        self.attachedFileURL = nil
        self.lastExecutionOutput = nil
    }
}

func deleteTrackedProject(_ name: String) {
    TaylorBrainEngine.shared.deleteProjectMemory(projectName: name)
    refreshTrackedProjects()
    if projectRootURL.lastPathComponent == name {
        memoryText = ""
        hasMemoryFile = false
    }
}

func convertNativeToolCallsToTags(_ calls: [Int: (name: String, args: String)]) -> [String] { var r: [String] = []; for idx in calls.keys.sorted() { guard let it = calls[idx], !it.name.isEmpty else { continue }; var p: [String] = []; if let d = it.args.data(using: .utf8), let dict = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { for (k, v) in dict { if let s = v as? String { p.append("\(k)=\"\(s.replacingOccurrences(of: "\"", with: "\\\""))\"") } else { p.append("\(k)=\(v)") } } }; r.append(p.isEmpty ? "[TOOL: \(it.name)]" : "[TOOL: \(it.name) | " + p.joined(separator: " | ") + "]") }; return r }

func extractAllToolTags(from text: String) -> [String] {
    var tags: [String] = []
    var searchStart = text.startIndex
    while searchStart < text.endIndex,
          let start = text.range(of: "[TOOL:", range: searchStart..<text.endIndex),
          let end = text[start.upperBound..<text.endIndex].range(of: "]") {
        let fullRange = start.lowerBound..<end.upperBound
        tags.append(String(text[fullRange]))
        searchStart = end.upperBound
    }
    return tags
}

func stripAllToolTags(from text: String) -> String {
    var result = text
    for tag in extractAllToolTags(from: text) {
        result = result.replacingOccurrences(of: tag, with: "")
    }
    return result.trimmingCharacters(in: .whitespacesAndNewlines)
}

func isDangerousTool(_ tag: String) -> Bool {
    return tag.contains("patch_file") || tag.contains("terminal") || tag.contains("save_skill") || tag.contains("self_evolve")
}

func humanStepLabel(for tag: String) -> String {
    if tag.contains("list_files") { return "Listou arquivos do projeto" }
    if tag.contains("read_file") { return "Leu trecho de arquivo" }
    if tag.contains("search_code") { return "Buscou no código" }
    if tag.contains("patch_file") { return "Aplicou edição cirúrgica" }
    if tag.contains("terminal") { return "Executou comando no terminal" }
    if tag.contains("web_search") { return "Pesquisou na web" }
    if tag.contains("save_skill") { return "Salvou nova Skill" }
    if tag.contains("list_skills") { return "Consultou Skills" }
    if tag.contains("check_build") { return "Verificou compilação (xcodebuild)" }
    if tag.contains("memory") { return "Memorizou aprendizado" }
    if tag.contains("self_evolve") { return "Auto-evoluiu próprio código" }
    return "Executou ferramenta"
}

func approvePendingTool(messageId: UUID) {
    guard let idx = messages.firstIndex(where: { $0.id == messageId }),
          let tag = messages[idx].pendingToolTag else { return }
    messages[idx].pendingToolTag = nil
    isGenerating = true
    Task {
        let output = await toolsManager.executeToolCall(rawTag: tag, projectRoot: projectRootURL)
        await MainActor.run {
            if let currentIdx = self.messages.firstIndex(where: { $0.id == messageId }) {
                self.messages[currentIdx].toolSteps.append(self.humanStepLabel(for: tag))
            }
        }
        let followPrompt = "[RESULTADO DA FERRAMENTA APROVADA]:\n\(output)\n\nContinue sua resposta com base nesse resultado."
        await self.streamLlamaResponse(latestFullPrompt: followPrompt)
    }
}

func rejectPendingTool(messageId: UUID) {
    guard let idx = messages.firstIndex(where: { $0.id == messageId }) else { return }
    withAnimation(.snappy(duration: 0.18)) {
        messages[idx].pendingToolTag = nil
        messages[idx].content += "\n\n⛔ *Ação recusada pelo usuário.*"
    }
}

func extractBashScript(from text: String) -> String? {
let fence = String(repeating: Character(UnicodeScalar(96)), count: 3)
for lang in ["bash", "sh", "zsh"] {
if let startRange = text.range(of: fence + lang + "\n") {
let afterStart = text[startRange.upperBound...]
if let endRange = afterStart.range(of: "\n" + fence) {
let script = String(afterStart[..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
if !script.isEmpty { return script }
}
}
}
return nil
}
func runBashScript(_ script: String) {
guard !isRunningScript else { return }
isRunningScript = true
lastExecutionOutput = "Aplicando alterações em \(projectName)..."
let rootDir = projectRootURL.path
Task.detached(priority: .userInitiated) {
let process = Process()
process.executableURL = URL(fileURLWithPath: "/bin/zsh")
process.currentDirectoryURL = URL(fileURLWithPath: rootDir)
process.arguments = ["-c", script]
let pipe = Pipe()
process.standardOutput = pipe
process.standardError = pipe
do {
try process.run()
process.waitUntilExit()
let data = pipe.fileHandleForReading.readDataToEndOfFile()
let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
let status = process.terminationStatus
let fallbackMsg = output.isEmpty ? "Alteração aplicada." : output
await MainActor.run {
self.isRunningScript = false
withAnimation(.snappy(duration: 0.22)) {
self.lastExecutionOutput = status == 0 ? "✅ Sucesso:\n\(fallbackMsg)" : "❌ Erro (\(status)):\n\(output)"
if status != 0 && self.autoHealAttempts < 2 {
    self.autoHealAttempts += 1
    self.sendMessage(overrideText: "O script falhou ao executar com o seguinte erro:\n\(output)\n\nCorrija o script ou aplique a alteração diretamente usando [TOOL: self_evolve | ...].")
}
if status == 0 && self.toolsManager.isEnabled(.autoFixBuild) {
    Task {
        let buildOut = await self.toolsManager.executeToolCall(rawTag: "[TOOL: check_build]", projectRoot: self.projectRootURL)
        if buildOut.contains("error:") || buildOut.contains("BUILD FAILED") {
            self.sendMessage(overrideText: "O script foi aplicado, mas a auto-verificação de compilação encontrou erros:\n\(buildOut)\nCorrija esses erros agora.")
        }
    }
}
}
}
} catch {
await MainActor.run {
self.isRunningScript = false
self.lastExecutionOutput = "❌ Falha: \(error.localizedDescription)"
}
}
}
}
}
struct ContentView: View {
    @State private var lastAutoCollapsedWidth: CGFloat = 1000
@StateObject private var vm = LocalCoderViewModel()
@FocusState private var isInputFocused: Bool
@State private var showToolsSheet: Bool = false
@Environment(\.colorScheme) private var systemScheme
private var isDarkEffective: Bool {
switch vm.themeMode {
case .black: return true
case .white, .pastel: return false
case .system: return systemScheme == .dark
}
}
private var bgCanvas: Color {
if vm.isGlassEnabled { return Color.clear }
switch vm.themeMode {
case .pastel: return Color(red: 0.976, green: 0.973, blue: 0.965)
case .white: return Color.white
case .black: return Color(red: 0.07, green: 0.07, blue: 0.08)
case .system: return Color(nsColor: .windowBackgroundColor)
}
}
private var sidebarBg: Color {
if vm.isGlassEnabled { return isDarkEffective ? Color.black.opacity(0.22) : Color.white.opacity(0.28) }
switch vm.themeMode {
case .pastel: return Color(red: 0.953, green: 0.948, blue: 0.937)
case .white: return Color(red: 0.97, green: 0.97, blue: 0.98)
case .black: return Color(red: 0.11, green: 0.11, blue: 0.12)
case .system: return Color(nsColor: .controlBackgroundColor)
}
}
private var pastelUserBubble: Color {
if vm.isGlassEnabled { return isDarkEffective ? Color.white.opacity(0.14) : Color.black.opacity(0.07) }
switch vm.themeMode {
case .pastel: return Color(red: 0.925, green: 0.918, blue: 0.898)
case .white: return Color(red: 0.93, green: 0.94, blue: 0.96)
case .black: return Color(red: 0.18, green: 0.18, blue: 0.20)
case .system: return Color(nsColor: .selectedContentBackgroundColor).opacity(0.22)
}
}
private var pastelBadge: Color {
if vm.isGlassEnabled { return isDarkEffective ? Color.white.opacity(0.12) : Color.black.opacity(0.06) }
switch vm.themeMode {
case .pastel: return Color(red: 0.910, green: 0.925, blue: 0.945)
case .white: return Color(red: 0.94, green: 0.95, blue: 0.97)
case .black: return Color(red: 0.16, green: 0.17, blue: 0.19)
case .system: return Color(nsColor: .quaternaryLabelColor).opacity(0.25)
}
}
private var pastelMint: Color {
isDarkEffective ? Color(red: 0.16, green: 0.36, blue: 0.26) : Color(red: 0.855, green: 0.935, blue: 0.890)
}
private var pastelLavender: Color {
isDarkEffective ? Color(red: 0.26, green: 0.22, blue: 0.36) : Color(red: 0.925, green: 0.905, blue: 0.955)
}
private var borderSoft: Color {
isDarkEffective ? Color.white.opacity(0.12) : Color.black.opacity(0.08)
}
private var cardSurface: Color {
if vm.isGlassEnabled { return isDarkEffective ? Color.white.opacity(0.09) : Color.white.opacity(0.65) }
switch vm.themeMode {
case .pastel, .white: return Color.white
case .black: return Color(red: 0.13, green: 0.13, blue: 0.15)
case .system: return Color(nsColor: .textBackgroundColor)
}
}
private var primaryText: Color {
isDarkEffective ? Color(red: 0.94, green: 0.94, blue: 0.96) : Color(red: 0.15, green: 0.16, blue: 0.18)
}
var body: some View {
HStack(spacing: 0) {
if vm.isSidebarOpen {
ProjectContextSidebar(
vm: vm,
sidebarBg: sidebarBg,
cardSurface: cardSurface,
primaryText: primaryText,
pastelLavender: pastelLavender,
pastelMint: pastelMint,
pastelBadge: pastelBadge,
borderSoft: borderSoft
)
.frame(width: 268)
.transition(.move(edge: .leading).combined(with: .opacity))
Rectangle()
.fill(borderSoft)
.frame(width: 1)
}
VStack(spacing: 0) {
HStack(spacing: 8) {
                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            vm.isSidebarOpen.toggle()
                        }
                    } label: {
                        Image(systemName: "sidebar.left")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(primaryText)
                            .frame(width: 28, height: 28)
                            .background(cardSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(borderSoft, lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .help("Mostrar/ocultar barra lateral")

                    Button {
                        vm.selectProjectFolder()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.fill")
                                .font(.system(size: 10.5))
                                .foregroundColor(Color(red: 0.36, green: 0.52, blue: 0.72))
                            Text(vm.workspaceManager.activeBot?.name ?? vm.projectName).font(.system(size: 12, weight: .semibold)).foregroundColor(primaryText).lineLimit(1).fixedSize(horizontal: true, vertical: false)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5.5)
                        .background(cardSurface, in: Capsule())
                        .overlay(Capsule().strokeBorder(borderSoft, lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .lineLimit(1).truncationMode(.tail)
                    .help("Trocar pasta do projeto (\(vm.projectRootURL.path))")

                    HStack(spacing: 6) {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(vm.isServerOnline ? Color(red: 0.18, green: 0.68, blue: 0.42) : Color(red: 0.86, green: 0.26, blue: 0.26))
                                .frame(width: 6.5, height: 6.5)
                            Text(vm.statusText)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(vm.isServerOnline ? (isDarkEffective ? Color(red: 0.55, green: 0.92, blue: 0.72) : Color(red: 0.15, green: 0.44, blue: 0.28)) : Color(red: 0.84, green: 0.24, blue: 0.24))
                                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        }

                        Divider()
                            .frame(height: 11)
                            .opacity(0.45)

                        Button {
                            vm.resetLlamaServer()
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: vm.isResettingServer ? "hourglass" : "arrow.clockwise")
                                    .font(.system(size: 10, weight: .bold))
                                if !vm.isServerOnline {
                                    Text(vm.isResettingServer ? "Reiniciando" : "Reset")
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                            }
                            .foregroundColor(vm.isServerOnline ? .secondary : Color(red: 0.84, green: 0.24, blue: 0.24))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(vm.isResettingServer)
                        .help("Reiniciar servidor GPU (limpar VRAM)")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(vm.isServerOnline ? pastelMint.opacity(0.85) : Color.red.opacity(0.12), in: Capsule())
                    .overlay(Capsule().strokeBorder(vm.isServerOnline ? Color.green.opacity(0.22) : Color.red.opacity(0.25), lineWidth: 0.8))
                    .lineLimit(1).truncationMode(.tail)

                    Spacer(minLength: 8)
Menu {
ForEach(vm.availableModels) { option in
Button { vm.switchModel(to: option.id) } label: {
HStack {
Text("\(option.baseName) (\(option.sizeBadge))")
if vm.selectedModel == option.id { Image(systemName: "checkmark") }
}
}
}
Divider()
Button(L10n.t("Recarregar modelos", "Reload models", "Recargar modelos")) { Task { await vm.syncOllamaAndReloadModels() } }
} label: {
HStack(spacing: 5) {
Image(systemName: "cpu").font(.system(size: 10.5, weight: .semibold))
Text(vm.currentModelOption.baseName).font(.system(size: 11, weight: .semibold)).lineLimit(1)
Text(vm.currentModelOption.sizeBadge).font(.system(size: 9, weight: .bold)).foregroundColor(.secondary).padding(.horizontal, 5).padding(.vertical, 1.5).background(pastelBadge, in: RoundedRectangle(cornerRadius: 4))
}
.foregroundColor(primaryText).padding(.horizontal, 9).padding(.vertical, 5).background(cardSurface, in: Capsule()).overlay(Capsule().strokeBorder(borderSoft, lineWidth: 0.8))
}.menuStyle(.borderlessButton).lineLimit(1).truncationMode(.tail).help("Selecionar modelo de IA")

Menu {
ForEach(ReasoningLevel.allCases) { level in
Button {
DispatchQueue.main.async {
withAnimation(.snappy(duration: 0.2)) {
vm.reasoningLevel = level
}
}
} label: {
HStack {
Text(level.rawValue)
if vm.reasoningLevel == level {
Image(systemName: "checkmark")
}
}
}
}
} label: {
HStack(spacing: 5) {
Image(systemName: vm.reasoningLevel == .off ? "bolt.fill" : (vm.reasoningLevel == .genius ? "sparkles" : "brain.head.profile"))
.font(.system(size: 10.5, weight: .semibold))
.foregroundColor(vm.reasoningLevel == .off ? .secondary : (vm.reasoningLevel == .genius ? .purple : primaryText))
Text(vm.reasoningLevel.rawValue)
.font(.system(size: 11, weight: .medium))
}
.foregroundColor(primaryText)
.padding(.horizontal, 9)
.padding(.vertical, 5)
.background(vm.reasoningLevel == .genius ? pastelLavender : cardSurface, in: Capsule())
.overlay(Capsule().strokeBorder(vm.reasoningLevel == .genius ? Color.purple.opacity(0.35) : borderSoft, lineWidth: 0.8))
}
.menuStyle(.borderlessButton)
.lineLimit(1).truncationMode(.tail)
.help("Nível de raciocínio da IA")

Button {
showToolsSheet = true
} label: {
Image(systemName: "gearshape.fill")
.font(.system(size: 12, weight: .semibold))
.foregroundColor(primaryText)
.frame(width: 28, height: 28)
.background(cardSurface, in: Circle())
.overlay(Circle().strokeBorder(borderSoft, lineWidth: 0.8))
}
.buttonStyle(.plain)
.help("Configurações e Ferramentas do Agente (\(vm.toolsManager.enabledTools.count) ativas)")
.sheet(isPresented: $showToolsSheet) {
TaylorToolsSheet(manager: vm.toolsManager)
}
if vm.canRebuildSelf {
    Button { vm.rebuildAndRestartSelf() } label: {
        Image(systemName: vm.isRebuildingApp ? "hourglass" : "hammer.fill")
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(vm.isRebuildingApp ? .orange : primaryText)
            .frame(width: 28, height: 28)
            .background(cardSurface, in: Circle())
            .overlay(Circle().strokeBorder(borderSoft, lineWidth: 0.8))
    }
    .buttonStyle(.plain)
    .disabled(vm.isRebuildingApp)
    .help("Recompilar e reiniciar o Taylor sem abrir o Xcode")
}

Menu {
ForEach(AppThemeMode.allCases) { mode in
Button {
DispatchQueue.main.async {
withAnimation(.snappy(duration: 0.2)) {
vm.themeMode = mode
}
}
} label: {
HStack {
Text(mode.rawValue)
if vm.themeMode == mode {
Image(systemName: "checkmark")
}
}
}
}
} label: {
HStack(spacing: 5) {
Image(systemName: "paintpalette")
.font(.system(size: 11, weight: .semibold))
Text(vm.themeMode.rawValue)
.font(.system(size: 11, weight: .medium))
}
.foregroundColor(primaryText)
.padding(.horizontal, 9)
.padding(.vertical, 5)
.background(cardSurface, in: Capsule())
.overlay(Capsule().strokeBorder(borderSoft, lineWidth: 0.8))
}
.menuStyle(.borderlessButton)
.lineLimit(1).truncationMode(.tail)
.help("Alterar tema de cores")

if !vm.messages.isEmpty {
Button {
vm.clearChat()
} label: {
Image(systemName: "trash")
.font(.system(size: 11.5))
.foregroundColor(.secondary)
.frame(width: 28, height: 28)
.background(cardSurface, in: Circle())
.overlay(Circle().strokeBorder(borderSoft, lineWidth: 0.8))
}
.buttonStyle(.plain)
.help("Limpar conversa")
}
}
.padding(.horizontal, 18)
.padding(.top, 14)
.padding(.bottom, 10)
ScrollViewReader { proxy in
ScrollView(showsIndicators: false) {
if vm.messages.isEmpty {
VStack(spacing: 10) {
Spacer().frame(height: 100)
Image(systemName: "sparkles").font(.system(size: 24)).foregroundColor(.secondary).frame(width: 52, height: 52).background(pastelBadge, in: Circle())
Text(vm.workspaceManager.activeBot?.name ?? vm.projectName).font(.system(size: 16, weight: .semibold)).foregroundColor(primaryText)
Text(vm.projectName).font(.system(size: 11.5)).foregroundColor(.secondary)
}.frame(maxWidth: .infinity).padding(.horizontal, 24)
} else {
LazyVStack(alignment: .leading, spacing: 20) {
ForEach(vm.messages) { msg in
PastelChatRow(
message: msg,
projectName: vm.projectName,
userBubbleColor: pastelUserBubble,
badgeColor: pastelBadge,
cardSurface: cardSurface,
primaryText: primaryText,
isActivelyStreaming: vm.isGenerating && msg.id == vm.messages.last?.id,
extractedScript: msg.role == "assistant" && !vm.isGenerating ? vm.extractBashScript(from: msg.content) : nil,
isRunningScript: vm.isRunningScript,
isAutoMemorizing: vm.memoryNotification != nil && msg.id == vm.messages.last?.id,
onRunScript: { script in vm.runBashScript(script) },
onApproveTool: { vm.approvePendingTool(messageId: msg.id) },
onRejectTool: { vm.rejectPendingTool(messageId: msg.id) },
onMemorize: { text in vm.memorizeEntry(text) },
                                        onRestore: { text in
                                            withAnimation(.snappy(duration: 0.18)) {
                                                vm.inputText = text
                                            }
                                            isInputFocused = true
                                        },
                                        onDelete: { vm.deleteMessage(msg.id) }
)
.id(msg.id)
}
}
.frame(maxWidth: 780)
.frame(maxWidth: .infinity)
.padding(.horizontal, 28)
.padding(.vertical, 16)
}
}
.onChange(of: vm.messages.count) { _, _ in
                        if let lastID = vm.messages.last?.id {
                            withAnimation(.snappy(duration: 0.2)) {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            }
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if vm.isGenerating, let lastID = vm.messages.last?.id {
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    proxy.scrollTo(lastID, anchor: .bottom)
                                }
                            } label: {
                                Image(systemName: "arrow.down")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(primaryText)
                                    .frame(width: 28, height: 28)
                                    .background(cardSurface, in: Circle())
                                    .overlay(Circle().strokeBorder(borderSoft, lineWidth: 0.8))
                                    .shadow(color: Color.black.opacity(0.08), radius: 4, y: 2)
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 18)
                            .padding(.bottom, 10)
                            .help("Ir para o final da resposta")
                        }
                    }
}
if let memNotice = vm.memoryNotification {
HStack(spacing: 8) {
Text(memNotice)
.font(.system(size: 11.5, weight: .medium))
.foregroundColor(primaryText)
.lineLimit(1)
Spacer()
Button {
withAnimation(.snappy(duration: 0.2)) { vm.memoryNotification = nil }
} label: {
Image(systemName: "xmark.circle.fill")
.foregroundColor(.secondary)
}
.buttonStyle(.plain)
}
.padding(.horizontal, 12)
.padding(.vertical, 8)
.background(pastelLavender, in: RoundedRectangle(cornerRadius: 12))
.padding(.horizontal, 24)
.padding(.bottom, 6)
}
if let execOutput = vm.lastExecutionOutput {
HStack(alignment: .top, spacing: 8) {
Text(execOutput)
.font(.system(size: 11, design: .monospaced))
.foregroundColor(primaryText)
.textSelection(.enabled)
.frame(maxWidth: .infinity, alignment: .leading)
Button {
withAnimation(.snappy(duration: 0.2)) { vm.lastExecutionOutput = nil }
} label: {
Image(systemName: "xmark.circle.fill")
.foregroundColor(.secondary)
}
.buttonStyle(.plain)
}
.padding(10)
.background(execOutput.hasPrefix("❌") ? Color.red.opacity(0.14) : pastelMint, in: RoundedRectangle(cornerRadius: 12))
.padding(.horizontal, 24)
.padding(.bottom, 6)
}
VStack(alignment: .leading, spacing: 6) {
if let file = vm.attachedFileURL {
HStack(spacing: 6) {
Image(systemName: ["png", "jpg", "jpeg", "webp"].contains(file.pathExtension.lowercased()) ? "photo.fill" : "swift")
.font(.system(size: 10))
.foregroundColor(["png", "jpg", "jpeg", "webp"].contains(file.pathExtension.lowercased()) ? .purple : .orange)
Text(file.lastPathComponent)
.font(.system(size: 11, weight: .medium))
.foregroundColor(primaryText)
Button {
withAnimation(.snappy(duration: 0.18)) { vm.attachedFileURL = nil }
} label: {
Image(systemName: "xmark.circle.fill")
.font(.system(size: 11))
.foregroundColor(.secondary)
}
.buttonStyle(.plain)
}
.padding(.horizontal, 10)
.padding(.vertical, 4)
.background(pastelBadge, in: Capsule())
.padding(.leading, 8)
}
HStack(spacing: 10) {
Button {
pickFileInProject()
} label: {
Image(systemName: "plus")
.font(.system(size: 13, weight: .semibold))
.foregroundColor(primaryText)
.frame(width: 28, height: 28)
.background(pastelBadge, in: Circle())
.overlay(Circle().strokeBorder(borderSoft, lineWidth: 0.8))
}
.buttonStyle(.plain)
.help("Anexar arquivo Swift")
TextField(L10n.t("Digite uma mensagem...", "Type a message...", "Escribe un mensaje..."), text: $vm.inputText, axis: .vertical)
.textFieldStyle(.plain)
.font(.system(size: 13))
.foregroundColor(primaryText)
.lineLimit(1...8)
.fixedSize(horizontal: false, vertical: true)
.frame(maxWidth: .infinity, alignment: .leading)
.focused($isInputFocused)
.onKeyPress(keys: [.return]) { press in
if press.modifiers.contains(.shift) {
    DispatchQueue.main.async {
        vm.inputText += "\n"
    }
    return .handled
}
DispatchQueue.main.async {
    vm.sendMessage()
}
return .handled
}

Button {
if vm.isGenerating {
    vm.stopGeneration()
} else {
    vm.sendMessage()
}
} label: {
Image(systemName: vm.isGenerating ? "stop.fill" : "arrow.up")
.font(.system(size: vm.isGenerating ? 10 : 12, weight: .bold))
.foregroundColor(.white)
.frame(width: 30, height: 30)
.background(
Circle().fill(
vm.isGenerating
? Color(red: 0.82, green: 0.28, blue: 0.28)
: (vm.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    ? Color(red: 0.65, green: 0.67, blue: 0.70)
    : Color(red: 0.32, green: 0.36, blue: 0.42))
)
)
}
.buttonStyle(.plain)
.disabled(!vm.isGenerating && vm.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
.help(vm.isGenerating ? "Parar geração" : "Enviar mensagem")
}
.padding(.horizontal, 12)
.padding(.vertical, 8)
.background(cardSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
.overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(borderSoft, lineWidth: 1))
.shadow(color: Color.black.opacity(0.04), radius: 10, y: 3)
}
.frame(maxWidth: 740)
.padding(.horizontal, 28)
.padding(.bottom, 18)
.padding(.top, 6)
}
.background(
ZStack {
if vm.isGlassEnabled {
VisualEffectBackground(material: .hudWindow)
}
bgCanvas
}
)
}
.frame(minWidth: 780, idealWidth: 960, minHeight: 540, idealHeight: 660)
.preferredColorScheme(vm.themeMode == .system ? nil : (isDarkEffective ? .dark : .light))
.onAppear { isInputFocused = true }
}
private func pickFileInProject() {
let panel = NSOpenPanel()
panel.title = "Selecione um arquivo em \(vm.projectName)"
panel.canChooseFiles = true
panel.canChooseDirectories = false
panel.allowsMultipleSelection = false
panel.directoryURL = vm.projectRootURL
if panel.runModal() == .OK, let url = panel.url {
withAnimation(.snappy(duration: 0.2)) { vm.attachedFileURL = url }
self.isInputFocused = true
}
}
}
struct ProjectContextSidebar: View {
    @ObservedObject var vm: LocalCoderViewModel
    let sidebarBg: Color; let cardSurface: Color; let primaryText: Color
    let pastelLavender: Color; let pastelMint: Color; let pastelBadge: Color; let borderSoft: Color
    @State private var selectedTab: Int = 0
    @State private var savedToast: Bool = false
    @State private var isCreatingBot: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            if let activeBot = vm.workspaceManager.activeBot {
                botWorkspaceView(bot: activeBot).transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                botListHomeView.transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .frame(width: 268).clipped().background(sidebarBg)
    }

    private var botListHomeView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("MEUS BOTS").font(.system(size: 10.5, weight: .bold)).foregroundColor(.secondary).tracking(0.8)
                Spacer()
                Button { withAnimation(.snappy(duration: 0.2)) { isCreatingBot.toggle() } } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isCreatingBot ? "xmark" : "plus").font(.system(size: 10, weight: .bold))
                        Text(isCreatingBot ? "Cancelar" : "Novo Bot").font(.system(size: 11, weight: .semibold))
                    }.foregroundColor(primaryText).padding(.horizontal, 9).padding(.vertical, 4.5).background(pastelLavender, in: Capsule())
                }.buttonStyle(.plain)
            }.padding(.horizontal, 14).padding(.top, 16)

            if isCreatingBot {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Nome do Bot...", text: $vm.newBotName).textFieldStyle(.plain).font(.system(size: 11.5)).padding(.horizontal, 10).padding(.vertical, 7).background(cardSurface, in: RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(borderSoft, lineWidth: 0.8))
                    Button {
                        let name = vm.newBotName; vm.newBotName = ""; isCreatingBot = false
                        vm.createBotWithFolderPicker(name: name)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder.badge.plus").font(.system(size: 11))
                            Text("Escolher Pasta e Criar").font(.system(size: 11, weight: .semibold))
                        }.foregroundColor(primaryText).frame(maxWidth: .infinity).padding(.vertical, 7).background(pastelMint, in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain)
                }.padding(10).background(cardSurface.opacity(0.6), in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(borderSoft, lineWidth: 0.8)).padding(.horizontal, 14)
            }

            ScrollView(showsIndicators: false) {
                VStack(spacing: 8) {
                    if vm.workspaceManager.bots.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "cpu").font(.system(size: 20)).foregroundColor(.secondary.opacity(0.7))
                            Text("Nenhum bot criado ainda").font(.system(size: 11.5, weight: .medium)).foregroundColor(.secondary)
                            Text("Crie um bot para cada projeto com arquivos e histórico isolados.").font(.system(size: 10.5)).foregroundColor(.secondary.opacity(0.8)).multilineTextAlignment(.center)
                        }.padding(.vertical, 28).padding(.horizontal, 14).frame(maxWidth: .infinity).background(cardSurface.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
                    } else {
                        ForEach(vm.workspaceManager.bots) { bot in
                            HStack(spacing: 10) {
                                Button { vm.openBotWorkspace(bot) } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundColor(.purple).frame(width: 28, height: 28).background(pastelLavender.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(bot.name).font(.system(size: 12, weight: .semibold)).foregroundColor(primaryText).lineLimit(1)
                                            HStack(spacing: 4) {
                                                Image(systemName: "folder").font(.system(size: 9))
                                                Text(URL(fileURLWithPath: bot.projectPath).lastPathComponent).lineLimit(1)
                                                if !bot.attachedFilePaths.isEmpty { Text("• \(bot.attachedFilePaths.count) arq.") }
                                            }.font(.system(size: 10)).foregroundColor(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary.opacity(0.7))
                                    }.contentShape(Rectangle())
                                }.buttonStyle(.plain)
                                Button { withAnimation(.snappy(duration: 0.2)) { vm.workspaceManager.deleteBot(bot); vm.refreshTrackedProjects() } } label: {
                                    Image(systemName: "trash").font(.system(size: 10.5)).foregroundColor(.red.opacity(0.75)).padding(5)
                                }.buttonStyle(.plain)
                            }.padding(10).background(cardSurface, in: RoundedRectangle(cornerRadius: 11)).overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(borderSoft, lineWidth: 0.8))
                        }
                    }
                }.padding(.horizontal, 14)
            }
            Spacer()
            Divider().padding(.horizontal, 14)
            telegramFooterSection
        }
    }

    private func botWorkspaceView(bot: TaylorBotWorkspace) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Button { vm.closeActiveBotWorkspace() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "chevron.left").font(.system(size: 10, weight: .bold))
                            Text("Bots").font(.system(size: 11, weight: .semibold))
                        }.foregroundColor(primaryText).padding(.horizontal, 9).padding(.vertical, 5).background(cardSurface, in: Capsule()).overlay(Capsule().strokeBorder(borderSoft, lineWidth: 0.8))
                    }.buttonStyle(.plain)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(bot.name).font(.system(size: 12.5, weight: .bold)).foregroundColor(primaryText).lineLimit(1)
                        Text(vm.projectName).font(.system(size: 10)).foregroundColor(.secondary).lineLimit(1)
                    }
                    Spacer()
                }.padding(.horizontal, 14).padding(.top, 16)

                HStack(spacing: 6) {
                    Button { selectedTab = 0 } label: {
                        HStack(spacing: 4) {
                            Circle().fill(vm.hasSoulFile ? Color.purple : Color.gray.opacity(0.35)).frame(width: 6, height: 6)
                            Text("SOUL").font(.system(size: 10.5, weight: .semibold)).foregroundColor(primaryText)
                        }.frame(maxWidth: .infinity).padding(.vertical, 6).background(selectedTab == 0 ? pastelLavender : cardSurface.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain)
                    Button { selectedTab = 1 } label: {
                        HStack(spacing: 4) {
                            Circle().fill(vm.hasAgentFile ? Color.green : Color.gray.opacity(0.35)).frame(width: 6, height: 6)
                            Text("AGENT").font(.system(size: 10.5, weight: .semibold)).foregroundColor(primaryText)
                        }.frame(maxWidth: .infinity).padding(.vertical, 6).background(selectedTab == 1 ? pastelMint : cardSurface.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain)
                    Button { selectedTab = 2 } label: {
                        HStack(spacing: 4) {
                            Circle().fill(vm.hasMemoryFile ? Color.orange : Color.gray.opacity(0.35)).frame(width: 6, height: 6)
                            Text("MEMORY").font(.system(size: 10.5, weight: .semibold)).foregroundColor(primaryText)
                        }.frame(maxWidth: .infinity).padding(.vertical, 6).background(selectedTab == 2 ? pastelBadge : cardSurface.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain)
                }.padding(.horizontal, 14)

                TextEditor(text: selectedTab == 0 ? $vm.soulText : (selectedTab == 1 ? $vm.agentText : $vm.memoryText))
                    .font(.system(size: 11.5, design: .monospaced)).foregroundColor(primaryText).scrollContentBackground(.hidden)
                    .padding(8).background(cardSurface, in: RoundedRectangle(cornerRadius: 12)).overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(borderSoft, lineWidth: 0.8))
.frame(height: 170).padding(.horizontal, 14)
Button {
if selectedTab == 0 { vm.saveSoulFile() } else if selectedTab == 1 { vm.saveAgentFile() } else { vm.saveMemoryFile() }
withAnimation { savedToast = true }
DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { withAnimation { savedToast = false } }
} label: {
HStack(spacing: 5) {
Image(systemName: savedToast ? "checkmark" : "tray.and.arrow.down.fill").font(.system(size: 10.5))
Text(savedToast ? "Salvo!" : (selectedTab == 0 ? "Salvar SOUL.md" : (selectedTab == 1 ? "Salvar AGENT.md" : "Salvar MEMORY.md"))).font(.system(size: 11, weight: .semibold))
}.foregroundColor(primaryText).frame(maxWidth: .infinity).padding(.vertical, 7).background(pastelMint, in: RoundedRectangle(cornerRadius: 9))
}.buttonStyle(.plain).padding(.horizontal, 14)
Divider().padding(.horizontal, 14)
VStack(alignment: .leading, spacing: 8) {
HStack {
Text("ARQUIVOS DO BOT").font(.system(size: 9.5, weight: .bold)).foregroundColor(.secondary)
Spacer()
Button { vm.addProjectContextFiles() } label: {
Label("Anexar", systemImage: "plus.circle.fill").font(.system(size: 10.5, weight: .semibold)).foregroundColor(primaryText).padding(.horizontal, 8).padding(.vertical, 3).background(pastelBadge, in: Capsule())
}.buttonStyle(.plain)
}
if vm.projectContextFiles.isEmpty {
Button { vm.addProjectContextFiles() } label: {
HStack(spacing: 6) {
Image(systemName: "arrow.up.doc").font(.system(size: 11))
Text("Clique ou arraste arquivos do projeto").font(.system(size: 10.5))
}.foregroundColor(.secondary).frame(maxWidth: .infinity).padding(.vertical, 12).background(cardSurface, in: RoundedRectangle(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(borderSoft, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
}.buttonStyle(.plain)
} else {
VStack(spacing: 5) {
ForEach(vm.projectContextFiles, id: \.path) { f in
HStack(spacing: 6) {
Image(systemName: f.pathExtension == "swift" ? "swift" : "doc.text").font(.system(size: 10)).foregroundColor(f.pathExtension == "swift" ? .orange : .secondary)
Text(f.lastPathComponent).font(.system(size: 11, weight: .medium)).foregroundColor(primaryText).lineLimit(1)
Spacer()
Button { vm.removeProjectContextFile(f) } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundColor(.secondary) }.buttonStyle(.plain)
}.padding(.horizontal, 9).padding(.vertical, 6).background(cardSurface, in: RoundedRectangle(cornerRadius: 8))
}
}
}
}.padding(.horizontal, 14).padding(.bottom, 10).onDrop(of: [.fileURL], isTargeted: nil) { providers in
for pr in providers { _ = pr.loadObject(ofClass: URL.self) { u, _ in if let u = u { DispatchQueue.main.async { vm.addProjectContextURLs([u]) } } } }
return true
}
Divider().padding(.horizontal, 14)
telegramFooterSection
}
}
}
private var telegramFooterSection: some View {
VStack(alignment: .leading, spacing: 7) {
HStack {
Image(systemName: "paperplane.fill").font(.system(size: 10)).foregroundColor(.blue)
Text("TELEGRAM").font(.system(size: 9.5, weight: .bold)).foregroundColor(.secondary)
Spacer()
Toggle("", isOn: $vm.isTelegramEnabled.animation(.snappy(duration: 0.2))).toggleStyle(.switch).controlSize(.mini).labelsHidden()
}
if !vm.isTelegramEnabled {
SecureField("Bot Token (@BotFather)", text: $vm.telegramBotToken).textFieldStyle(.plain).font(.system(size: 10.5, design: .monospaced)).padding(.horizontal, 8).padding(.vertical, 5).background(cardSurface, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(borderSoft, lineWidth: 0.7))
TextField("Seu Chat ID (@userinfobot)", text: $vm.telegramAllowedChatId).textFieldStyle(.plain).font(.system(size: 10.5, design: .monospaced)).padding(.horizontal, 8).padding(.vertical, 5).background(cardSurface, in: RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(borderSoft, lineWidth: 0.7))
}
Text("Status: \(vm.telegramStatus)").font(.system(size: 9.5)).foregroundColor(vm.isTelegramEnabled ? .green : .secondary)
}.padding(.horizontal, 14).padding(.bottom, 14)
}
}
struct PastelPillAction: View {
let icon: String
let title: String
let bg: Color
let textColor: Color
let action: () -> Void
var body: some View {
Button(action: action) {
HStack(spacing: 6) {
Image(systemName: icon)
.font(.system(size: 11, weight: .semibold))
Text(title)
.font(.system(size: 11.5, weight: .medium))
}
.foregroundColor(textColor)
.padding(.horizontal, 12)
.padding(.vertical, 7)
.background(bg, in: Capsule())
}
.buttonStyle(.plain)
}
}
struct PastelChatRow: View {
let message: ChatMessage
let projectName: String
let userBubbleColor: Color
let badgeColor: Color
let cardSurface: Color
let primaryText: Color
var isActivelyStreaming: Bool = false
let extractedScript: String?
let isRunningScript: Bool
var isAutoMemorizing: Bool = false
let onRunScript: (String) -> Void
var onApproveTool: (() -> Void)? = nil
var onRejectTool: (() -> Void)? = nil
let onMemorize: (String) -> Void
let onRestore: (String) -> Void
    let onDelete: () -> Void
@State private var isThinkingExpanded = true
@State private var isMemorizedAnim = false
var isUser: Bool { message.role == "user" }
var body: some View {
VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
if isUser {
Text(message.content)
.font(.system(size: 13))
.foregroundColor(primaryText)
.textSelection(.enabled)
.padding(.horizontal, 15)
.padding(.vertical, 10)
.background(userBubbleColor, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
HStack(spacing: 10) {
Label("\(message.tokenCount) fichas", systemImage: "square.stack.3d.up")
Label(String(format: "%.1fs", message.elapsedSeconds), systemImage: "clock")
Label(String(format: "%.2f tk/s", message.tokensPerSecond), systemImage: "gauge.medium")
}
.font(.system(size: 10.5))
.foregroundColor(.secondary)
HStack(spacing: 10) {
Button { copyToClipboard(message.content) } label: { Image(systemName: "doc.on.doc") }.help("Copiar mensagem")
Button { onRestore(message.content) } label: { Image(systemName: "arrow.uturn.backward") }.help("Restaurar para a barra de texto")
                    Button {
                        onMemorize(message.content)
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { isMemorizedAnim = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            withAnimation(.easeOut(duration: 0.25)) { isMemorizedAnim = false }
                        }
                    } label: {
                        Image(systemName: "brain.fill")
                            .foregroundColor((isMemorizedAnim || isAutoMemorizing) ? .purple : .secondary)
                            .scaleEffect((isMemorizedAnim || isAutoMemorizing) ? 1.28 : 1.0)
                            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: isAutoMemorizing)
                    }.help("Salvar na memória do projeto (MEMORY.md)")
Button { onDelete() } label: { Image(systemName: "trash") }.help("Apagar mensagem")
}
.buttonStyle(.plain)
.font(.system(size: 11))
.foregroundColor(.secondary)
} else {
if !message.toolSteps.isEmpty {
ScrollView(.horizontal, showsIndicators: false) {
HStack(spacing: 6) {
ForEach(message.toolSteps, id: \.self) { step in
HStack(spacing: 4) {
Image(systemName: "checkmark.circle.fill")
.font(.system(size: 9))
.foregroundColor(.purple)
Text(step)
.font(.system(size: 10.5, weight: .medium))
.foregroundColor(primaryText)
}
.padding(.horizontal, 8)
.padding(.vertical, 3.5)
.background(badgeColor.opacity(0.8), in: Capsule())
}
}
}
}
if !message.thinking.isEmpty || message.isThinkingPhase {
HStack(spacing: 5) {
Image(systemName: "chevron.right")
.font(.system(size: 9, weight: .bold))
.rotationEffect(.degrees(isThinkingExpanded ? 90 : 0))
Text(message.isThinkingPhase ? "Pensando na GPU..." : "Ver raciocínio")
.font(.system(size: 11, weight: .medium))
}
.foregroundColor(.secondary)
.padding(.horizontal, 10)
.padding(.vertical, 4)
.background(badgeColor.opacity(0.75), in: Capsule())
.contentShape(Capsule())
.highPriorityGesture(
TapGesture().onEnded {
withAnimation(.snappy(duration: 0.18)) {
isThinkingExpanded.toggle()
}
}
)
.help(isThinkingExpanded ? "Recolher raciocínio" : "Ver raciocínio")
if isThinkingExpanded {
Text(message.thinking)
.font(.system(size: 11.5, design: .monospaced))
.foregroundColor(.secondary)
.textSelection(.enabled)
.padding(10)
.background(cardSurface, in: RoundedRectangle(cornerRadius: 10))
}
}
let cleanDisplay = message.content.replacingOccurrences(of: "```bash\\s*```", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
if cleanDisplay.isEmpty {
    if isActivelyStreaming {
        ProgressView()
            .controlSize(.small)
            .padding(.vertical, 6)
    }
} else {
    let displayContent = message.content.replacingOccurrences(of: "```bash\\s*```", with: "", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
    if !displayContent.isEmpty {
        Text(displayContent)
            .font(.system(size: 13))
            .foregroundColor(primaryText)
            .textSelection(.enabled)
            .padding(.vertical, 2)
    }
    if let pending = message.pendingToolTag {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "shield.lefthalf.filled")
                    .foregroundColor(.orange)
                Text("Aprovação de Segurança Necessária")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(primaryText)
            }
            Text(pending)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundColor(.secondary)
                .lineLimit(4)
            HStack(spacing: 8) {
                Button("Aprovar e Executar") { onApproveTool?() }
                    .font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.green.opacity(0.22), in: Capsule())
                    .buttonStyle(.plain)
                Button("Recusar") { onRejectTool?() }
                    .font(.system(size: 11, weight: .medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.red.opacity(0.16), in: Capsule())
                    .buttonStyle(.plain)
            }
        }
        .padding(10)
        .background(cardSurface, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.orange.opacity(0.4), lineWidth: 1))
    }
}
if message.tokenCount > 0 {
HStack(spacing: 10) {
Label("\(message.tokenCount) fichas", systemImage: "square.stack.3d.up")
Label(String(format: "%.1fs", message.elapsedSeconds), systemImage: "clock")
Label(String(format: "%.2f tk/s", message.tokensPerSecond), systemImage: "gauge.medium")
.foregroundColor(message.tokensPerSecond > 15 ? Color(red: 0.22, green: 0.68, blue: 0.44) : .secondary)
}
.font(.system(size: 10.5))
.foregroundColor(.secondary)
}
HStack(spacing: 12) {
Button { copyToClipboard(message.content) } label: { Image(systemName: "doc.on.doc") }.help("Copiar resposta")
Button { onRestore(message.content) } label: { Image(systemName: "arrow.uturn.backward") }.help("Restaurar para a barra de texto")
                    Button {
                        onMemorize(message.content)
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { isMemorizedAnim = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            withAnimation(.easeOut(duration: 0.25)) { isMemorizedAnim = false }
                        }
                    } label: {
                        Image(systemName: "brain.fill")
                            .foregroundColor((isMemorizedAnim || isAutoMemorizing) ? .purple : .secondary)
                            .scaleEffect((isMemorizedAnim || isAutoMemorizing) ? 1.28 : 1.0)
                            .animation(.spring(response: 0.3, dampingFraction: 0.5), value: isAutoMemorizing)
                    }.help("Salvar na memória do projeto (MEMORY.md)")
Button { onDelete() } label: { Image(systemName: "trash") }.help("Apagar resposta")
if let script = extractedScript {
Button {
onRunScript(script)
} label: {
HStack(spacing: 5) {
Image(systemName: isRunningScript ? "hourglass" : "play.fill")
.font(.system(size: 9.5))
Text(isRunningScript ? "Aplicando..." : "Aplicar em \(projectName)")
.font(.system(size: 11, weight: .semibold))
}
.foregroundColor(Color(red: 0.16, green: 0.42, blue: 0.28))
.padding(.horizontal, 11)
.padding(.vertical, 5)
.background(Color(red: 0.855, green: 0.935, blue: 0.890), in: Capsule())
}
.buttonStyle(.plain)
.disabled(isRunningScript)
}
}
.buttonStyle(.plain)
.font(.system(size: 11.5))
.foregroundColor(.secondary)
.padding(.top, 2)
}
}
.frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
}
private func copyToClipboard(_ text: String) {
NSPasteboard.general.clearContents()
NSPasteboard.general.setString(text, forType: .string)
}
}
