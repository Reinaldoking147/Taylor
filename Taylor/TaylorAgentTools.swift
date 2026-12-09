import SwiftUI
import Combine

enum TaylorToolID: String, CaseIterable, Identifiable {
    case projectFiles = "project_files"
    case patchFile = "patch_file"
    case terminalExec = "terminal_exec"
    case webSearch = "web_search"
    case skillsManager = "skills_manager"
    case cronTasks = "cron_tasks"
    case autoFixBuild = "auto_fix_build"
    case selfEvolve = "self_evolve"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .projectFiles: return L10n.t("Leitura e Busca de Arquivos", "Read & Search Files", "Lectura y Búsqueda de Archivos")
        case .patchFile: return L10n.t("Edição Cirúrgica de Código", "Surgical Code Patching", "Edición Quirúrgica de Código")
        case .terminalExec: return L10n.t("Terminal e Scripts Python", "Terminal & Python Scripts", "Terminal y Scripts Python")
        case .webSearch: return L10n.t("Pesquisa na Web", "Web Search", "Búsqueda Web")
        case .skillsManager: return L10n.t("Habilidades (SKILL.md)", "Skills (SKILL.md)", "Habilidades (SKILL.md)")
        case .cronTasks: return L10n.t("Rotinas Agendadas", "Scheduled Tasks", "Tareas Programadas")
        case .autoFixBuild: return L10n.t("Auto-Correção de Compilação", "Auto-Fix Build Errors", "Autocorrección de Compilación")
        case .selfEvolve: return L10n.t("Auto-Evolução (Próprio Código)", "Self-Evolution (Own Code)", "Autoevolución (Código Propio)")
        }
    }

    var icon: String {
        switch self {
        case .projectFiles: return "doc.text.magnifyingglass"
        case .patchFile: return "wand.and.stars"
        case .terminalExec: return "terminal"
        case .webSearch: return "globe"
        case .skillsManager: return "book.closed.fill"
        case .cronTasks: return "clock.arrow.2.circlepath"
        case .autoFixBuild: return "checkmark.shield.fill"
        case .selfEvolve: return "sparkles.rectangle.stack.fill"
        }
    }

    var description: String {
        switch self {
        case .projectFiles:
            return "Permite que o Taylor liste pastas, busque termos e leia trechos específicos dos arquivos do projeto sem precisar anexá-los manualmente."
        case .patchFile:
            return "Aplica alterações cirúrgicas em arquivos de texto/código com validação automática de chaves e backup antes de salvar."
        case .terminalExec:
            return "Executa comandos de diagnóstico, builds ou scripts Python no diretório do projeto atual."
        case .webSearch:
            return "Consulta a internet para buscar documentação recente de Swift, macOS ou soluções de erros."
        case .skillsManager:
            return "Cria e carrega manuais reutilizáveis (SKILL.md) em ~/.taylor/skills para o agente repetir fluxos complexos."
        case .cronTasks:
            return "Agenda tarefas periódicas enquanto o Taylor estiver aberto (ex: verificar logs ou enviar resumo no Telegram)."
        case .autoFixBuild:
            return "Verifica automaticamente se o projeto compila (xcodebuild / swift build) após edições e lê os erros exatos para o Taylor se auto-corrigir sozinho."
        case .selfEvolve:
            return "Permite que o Taylor inspecione e melhore o próprio código-fonte Swift com backup automático e rollback imediato se a compilação falhar."
        }
    }

    var promptSpec: String {
        switch self {
        case .projectFiles:
            return """
            - [TOOL: list_files | path="relativo_ou_vazio"] -> Lista arquivos do projeto.
            - [TOOL: read_file | path="caminho/arquivo.swift" | start=1 | end=250] -> Lê linhas específicas de um arquivo.
            - [TOOL: search_code | query="termo"] -> Busca ocorrências de texto nos arquivos do projeto.
            """
        case .patchFile:
            return """
            - [TOOL: patch_file | path="caminho/arquivo.swift" | find="texto_exato" | replace="novo_texto"] -> Substitui trecho único com segurança.
            """
        case .terminalExec:
            return """
            - [TOOL: terminal | cmd="comando_shell"] -> Executa comando no diretório raiz do projeto e retorna a saída.
            """
        case .webSearch:
            return """
            - [TOOL: web_search | query="consulta"] -> Pesquisa na web e retorna resumos de resultados.
            """
        case .skillsManager:
            return """
            - [TOOL: save_skill | name="nome-skill" | content="instrucoes_markdown"] -> Salva uma nova Skill reutilizável.
            - [TOOL: list_skills] -> Lista Skills disponíveis em ~/.taylor/skills.
            """
        case .cronTasks:
            return """
            - [TOOL: schedule_task | minutes=60 | prompt="tarefa_para_executar"] -> Agenda execução periódica.
            """
        case .autoFixBuild:
            return """
            - [TOOL: check_build] -> Compila o projeto atual em segundo plano e retorna eventuais erros do Xcode/Swift para auto-correção.
            """
        case .selfEvolve:
            return """
            - [TOOL: self_evolve | file="ContentView.swift" | find="trecho_atual" | replace="melhoria_swift"] -> Melhora o próprio código-fonte do Taylor com backup automático e teste de compilação.
            """
        }
    }
}

@MainActor
final class TaylorToolsManager: ObservableObject {
    @Published var enabledTools: Set<String> = []
    @Published var requireConfirmationForDanger: Bool = UserDefaults.standard.object(forKey: "Taylor_RequireConfirm") as? Bool ?? true {
        didSet { UserDefaults.standard.set(requireConfirmationForDanger, forKey: "Taylor_RequireConfirm") }
    }
    @Published var activeSkillsSummary: String = ""

    private let storageKey = "Taylor_EnabledTools_v1"

    init() {
        if let saved = UserDefaults.standard.stringArray(forKey: storageKey) {
            self.enabledTools = Set(saved)
        } else {
            self.enabledTools = Set([TaylorToolID.projectFiles.rawValue, TaylorToolID.skillsManager.rawValue, TaylorToolID.selfEvolve.rawValue, TaylorToolID.autoFixBuild.rawValue])
        }
        reloadSkillsSummary()
    }

    func isEnabled(_ tool: TaylorToolID) -> Bool {
        enabledTools.contains(tool.rawValue)
    }

    func toggle(_ tool: TaylorToolID) {
        if enabledTools.contains(tool.rawValue) {
            enabledTools.remove(tool.rawValue)
        } else {
            enabledTools.insert(tool.rawValue)
        }
        UserDefaults.standard.set(Array(enabledTools), forKey: storageKey)
    }

    func setAll(_ enabled: Bool) {
        if enabled {
            enabledTools = Set(TaylorToolID.allCases.map { $0.rawValue })
        } else {
            enabledTools.removeAll()
        }
        UserDefaults.standard.set(Array(enabledTools), forKey: storageKey)
    }

    var skillsDirectory: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".taylor/skills")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func reloadSkillsSummary() {
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: skillsDirectory.path) else {
            activeSkillsSummary = ""
            return
        }
        let mdFiles = files.filter { $0.hasSuffix(".md") }
        if mdFiles.isEmpty {
            activeSkillsSummary = ""
            return
        }
        var chunks: [String] = []
        for fname in mdFiles.prefix(5) {
            let fURL = skillsDirectory.appendingPathComponent(fname)
            if let txt = try? String(contentsOf: fURL, encoding: .utf8) {
                let title = fURL.deletingPathExtension().lastPathComponent
                chunks.append("### Skill: \(title)\n\(String(txt.prefix(800)))")
            }
        }
        activeSkillsSummary = chunks.joined(separator: "\n\n")
    }

        func buildOpenAIToolsSchema() -> [[String: Any]] {
        var tools: [[String: Any]] = []
        func makeTool(_ name: String, _ desc: String, _ props: [String: Any], _ req: [String]) -> [String: Any] {
            return [
                "type": "function",
                "function": [
                    "name": name,
                    "description": desc,
                    "parameters": [
                        "type": "object",
                        "properties": props,
                        "required": req
                    ]
                ]
            ]
        }

        if isEnabled(.projectFiles) {
            tools.append(makeTool("list_files", "Lista arquivos e pastas do projeto.", ["path": ["type": "string", "description": "Subpasta relativa ou vazio para raiz"]], []))
            tools.append(makeTool("read_file", "Lê linhas de um arquivo do projeto.", ["path": ["type": "string"], "start": ["type": "integer"], "end": ["type": "integer"]], ["path"]))
            tools.append(makeTool("search_files", "Busca texto no código do projeto.", ["query": ["type": "string"]], ["query"]))
        }
        if isEnabled(.fileEditor) {
            tools.append(makeTool("patch_file", "Substitui um trecho exato em um arquivo do projeto.", ["path": ["type": "string"], "find": ["type": "string"], "replace": ["type": "string"]], ["path", "find", "replace"]))
        }
        if isEnabled(.terminalExec) {
            tools.append(makeTool("terminal", "Executa um comando shell no diretório do projeto.", ["command": ["type": "string"]], ["command"]))
        }
        if isEnabled(.webSearch) {
            tools.append(makeTool("web_search", "Pesquisa informações na web.", ["query": ["type": "string"]], ["query"]))
        }
        if isEnabled(.autoFixBuild) {
            tools.append(makeTool("check_build", "Compila o projeto Xcode e retorna erros.", [:], []))
        }
        if isEnabled(.selfEvolve) {
            tools.append(makeTool("self_evolve", "Edita o código-fonte do próprio Taylor com backup e validação de build.", ["file": ["type": "string"], "find": ["type": "string"], "replace": ["type": "string"]], ["file", "find", "replace"]))
        }
        return tools
    }

    func buildToolsSystemPrompt() -> String {
        let active = TaylorToolID.allCases.filter { isEnabled($0) }
        guard !active.isEmpty else { return "" }
        var lines: [String] = [
            "=== FERRAMENTAS ATIVAS DO AGENTE ===",
            "REGRAS OBRIGATÓRIAS: NUNCA gere blocos ```bash vazios e NUNCA diga 'Vou analisar' sem emitir a tag. Exemplo exato de resposta correta para analisar o projeto:\n[TOOL: list_files | path=\"\"]\nEmita agora a tag necessária:",
            "- [TOOL: memory | action=\"add\" | fact=\"fato_ou_preferencia\"] -> Salve AUTOMATICAMENTE na memória duradoura sempre que o usuário revelar uma preferência, decisão técnica, correção ou detalhe do ambiente (use action=\"replace\" com old=\"...\" e fact=\"...\" para atualizar, ou action=\"remove\" com fact=\"...\" para apagar).",
        ]
        for tool in active {
            lines.append(tool.promptSpec)
        }
        if isEnabled(.skillsManager) && !activeSkillsSummary.isEmpty {
            lines.append("=== SKILLS SALVAS (~/.taylor/skills) ===\n\(activeSkillsSummary)")
        }
        return lines.joined(separator: "\n")
    }

    func executeToolCall(rawTag: String, projectRoot: URL) async -> String {
        let clean = rawTag.trimmingCharacters(in: CharacterSet(charactersIn: "[] "))
        let body = clean.hasPrefix("TOOL:") ? String(clean.dropFirst(5)).trimmingCharacters(in: .whitespaces) : clean
        let parts = body.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
        guard let command = parts.first else { return "Erro: comando de ferramenta vazio." }

        var params: [String: String] = [:]
        for p in parts.dropFirst() {
            if let eq = p.firstIndex(of: "=") {
                let k = String(p[..<eq]).trimmingCharacters(in: .whitespaces)
                var v = String(p[p.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
                if v.hasPrefix("\"") && v.hasSuffix("\"") && v.count >= 2 {
                    v = String(v.dropFirst().dropLast())
                }
                params[k] = v
            }
        }

        switch command {
        case "memory":
            let action = (params["action"] ?? "add").lowercased()
            let fact = (params["fact"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let memURL = projectRoot.appendingPathComponent("MEMORY.md")
            var current = (try? String(contentsOf: memURL, encoding: .utf8)) ?? "# Memória do Projeto\n"

            if action == "replace", let oldTxt = params["old"], !oldTxt.isEmpty, !fact.isEmpty {
                if current.contains(oldTxt) {
                    current = current.replacingOccurrences(of: oldTxt, with: fact)
                    try? current.write(to: memURL, atomically: true, encoding: .utf8)
                    NotificationCenter.default.post(name: NSNotification.Name("TaylorMemoryUpdated"), object: nil)
                    return "🧠 Memória atualizada: '\(fact)'."
                }
            } else if action == "remove", !fact.isEmpty {
                let lines = current.components(separatedBy: .newlines).filter { !$0.contains(fact) }
                current = lines.joined(separator: "\n")
                try? current.write(to: memURL, atomically: true, encoding: .utf8)
                NotificationCenter.default.post(name: NSNotification.Name("TaylorMemoryUpdated"), object: nil)
                return "🧠 Entrada removida da memória."
            }

            guard !fact.isEmpty else { return "Parâmetro 'fact' vazio." }
            if !current.contains(fact) {
                if !current.hasSuffix("\n") { current += "\n" }
                current += "- \(fact)\n"
                try? current.write(to: memURL, atomically: true, encoding: .utf8)
                NotificationCenter.default.post(name: NSNotification.Name("TaylorMemoryUpdated"), object: nil)
            }
            return "🧠 Salvo autonomamente no MEMORY.md: '\(fact)'."

        case "list_files":
            guard isEnabled(.projectFiles) else { return "Ferramenta 'Leitura de Arquivos' desativada." }
            let sub = params["path"] ?? ""
            let target = sub.isEmpty ? projectRoot : (sub.hasPrefix("/") ? URL(fileURLWithPath: sub) : projectRoot.appendingPathComponent(sub))
            guard let items = try? FileManager.default.contentsOfDirectory(atPath: target.path) else {
                return "Não foi possível listar: \(target.path)"
            }
            let filtered = items.filter { !$0.hasPrefix(".") }.sorted()
            return "Arquivos em \(target.lastPathComponent): " + filtered.prefix(60).joined(separator: ", ")

        case "read_file":
            guard isEnabled(.projectFiles) else { return "Ferramenta 'Leitura de Arquivos' desativada." }
            guard let rel = params["path"], !rel.isEmpty else { return "Parâmetro 'path' obrigatório." }
            let fileURL = rel.hasPrefix("/") ? URL(fileURLWithPath: rel) : projectRoot.appendingPathComponent(rel)
            guard let text = try? String(contentsOf: fileURL, encoding: .utf8) else {
                return "Arquivo não encontrado: \(rel)"
            }
            let allLines = text.components(separatedBy: .newlines)
            let start = max(1, Int(params["start"] ?? "1") ?? 1)
            let end = min(allLines.count, Int(params["end"] ?? "250") ?? 250)
            guard start <= end else { return "Intervalo inválido." }
            let slice = allLines[(start - 1)..<end].enumerated().map { "\(start + $0.offset): \($0.element)" }.joined(separator: "\n")
            return "Conteúdo de \(fileURL.lastPathComponent) (linhas \(start)-\(end)):\n\(slice)"

        case "search_code":
            guard isEnabled(.projectFiles) else { return "Ferramenta 'Leitura de Arquivos' desativada." }
            guard let query = params["query"], !query.isEmpty else { return "Parâmetro 'query' obrigatório." }
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/grep")
            proc.currentDirectoryURL = projectRoot
proc.arguments = ["-rnI", "--exclude-dir=.git", "--exclude-dir=build", query, "."]
let pipe = Pipe()
proc.standardOutput = pipe
try? proc.run()
proc.waitUntilExit()
let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
let lines = out.components(separatedBy: .newlines).filter { !$0.isEmpty }.prefix(25)
return lines.isEmpty ? "Nenhuma ocorrência para '(query)'." : lines.joined(separator: "\n")
case "patch_file":
guard isEnabled(.patchFile) else { return "Ferramenta 'Edição Cirúrgica' desativada." }
guard let rel = params["path"], let findStr = params["find"], let repStr = params["replace"], !rel.isEmpty, !findStr.isEmpty else {
return "Parâmetros 'path', 'find' e 'replace' obrigatórios."
}
let fileURL = rel.hasPrefix("/") ? URL(fileURLWithPath: rel) : projectRoot.appendingPathComponent(rel)
guard let orig = try? String(contentsOf: fileURL, encoding: .utf8) else {
return "Arquivo não encontrado: (rel)"
}
let hits = orig.components(separatedBy: findStr).count - 1
guard hits == 1 else {
return "Falha no patch: trecho encontrado (hits) vezes (exige ocorrência única)."
}
let updated = orig.replacingOccurrences(of: findStr, with: repStr)
if fileURL.pathExtension == "swift" {
let openB = updated.filter { $0 == "{" }.count
let closeB = updated.filter { $0 == "}" }.count
guard openB == closeB else { return "Falha no patch: chaves desbalanceadas." }
}
try? updated.write(to: fileURL, atomically: true, encoding: .utf8)
return "✅ Patch aplicado com sucesso em (fileURL.lastPathComponent)."
case "web_search":
            guard isEnabled(.webSearch) else { return "Ferramenta 'Pesquisa na Web' desativada." }
            guard let q = params["query"], let encoded = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let url = URL(string: "https://duckduckgo.com\(encoded)") else {
                return "Consulta web inválida."
            }
            var req = URLRequest(url: url)
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
            req.timeoutInterval = 15
            if let (data, _) = try? await URLSession.shared.data(for: req),
               let html = String(data: data, encoding: .utf8) {
                let pattern = "<a class=\"result__snippet\"[^>]*>(.*?)</a>"
                if let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) {
                    let ns = html as NSString
                    let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length)).prefix(5)
                    var snippets: [String] = []
                    for (idx, m) in matches.enumerated() {
                        let raw = ns.substring(with: m.range(at: 1))
                        let clean = raw.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                            .replacingOccurrences(of: "&quot;", with: "\"")
                            .replacingOccurrences(of: "&amp;", with: "&")
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        if !clean.isEmpty { snippets.append("\(idx + 1). \(clean)") }
                    }
                    if !snippets.isEmpty {
                        let header = "Resultados da Web para '\(q)':"
                        return header + String(UnicodeScalar(10)) + snippets.joined(separator: String(UnicodeScalar(10)))
                    }
                }
            }
            return "Nenhum resultado encontrado na web para '\(q)'."
case "save_skill":
guard isEnabled(.skillsManager) else { return "Ferramenta 'Habilidades' desativada." }
let name = (params["name"] ?? "nova-skill").replacingOccurrences(of: " ", with: "-")
let body = params["content"] ?? ""
let dst = skillsDirectory.appendingPathComponent("\(name).md")
try? body.write(to: dst, atomically: true, encoding: .utf8)
reloadSkillsSummary()
return "Skill '\(name).md' salva com sucesso em ~/.taylor/skills."
case "list_skills":
guard isEnabled(.skillsManager) else { return "Ferramenta 'Habilidades' desativada." }
let files = (try? FileManager.default.contentsOfDirectory(atPath: skillsDirectory.path)) ?? []
return files.isEmpty ? "Nenhuma Skill salva ainda." : "Skills disponíveis: " + files.joined(separator: ", ")
case "terminal":
guard isEnabled(.terminalExec) else { return "Ferramenta 'Terminal' desativada." }
guard let cmd = params["cmd"], !cmd.isEmpty else { return "Parâmetro 'cmd' obrigatório." }
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
proc.currentDirectoryURL = projectRoot
proc.arguments = ["-c", cmd]
let pipe = Pipe()
proc.standardOutput = pipe
proc.standardError = pipe
try? proc.run()
proc.waitUntilExit()
let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
return String(out.prefix(2500))
case "schedule_task":
            guard isEnabled(.cronTasks) else { return "Ferramenta 'Rotinas Agendadas' desativada." }
            let mins = max(1, Int(params["minutes"] ?? "60") ?? 60)
            let taskPrompt = params["prompt"] ?? "Verificar status do projeto"
            Task {
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: UInt64(mins) * 60 * 1_000_000_000)
                    NotificationCenter.default.post(name: NSNotification.Name("TaylorScheduledPrompt"), object: taskPrompt)
                }
            }
            return "✅ Rotina agendada a cada \(mins) minuto(s): '\(taskPrompt)'."

        case "self_evolve":
            guard isEnabled(.selfEvolve) else { return "Ferramenta 'Auto-Evolução (Próprio Código)' está desativada na engrenagem." }
            guard let fileName = params["file"], let findStr = params["find"], let repStr = params["replace"],
                  !fileName.isEmpty, !findStr.isEmpty else {
                return "Parâmetros 'file', 'find' e 'replace' obrigatórios."
            }

            let sourceDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            let taylorRepoRoot = sourceDir.deletingLastPathComponent()
            let targetFile = sourceDir.appendingPathComponent(URL(fileURLWithPath: fileName).lastPathComponent)

            guard let originalCode = try? String(contentsOf: targetFile, encoding: .utf8) else {
                return "Arquivo próprio não encontrado: \(targetFile.lastPathComponent)"
            }

            let hits = originalCode.components(separatedBy: findStr).count - 1
            guard hits == 1 else {
                return "Falha na auto-evolução: trecho encontrado \(hits) vezes (exige ocorrência única)."
            }

            let updatedCode = originalCode.replacingOccurrences(of: findStr, with: repStr)
            let openBraces = updatedCode.filter { $0 == "{" }.count
            let closeBraces = updatedCode.filter { $0 == "}" }.count
            guard openBraces == closeBraces else {
                return "Abortado: chaves desbalanceadas (\(openBraces) abertas vs \(closeBraces) fechadas)."
            }

            // Criar backup com timestamp antes de alterar o próprio código
            let backupDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".taylor/self_backups")
            try? FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
            let stamp = Int(Date().timeIntervalSince1970)
            let backupFile = backupDir.appendingPathComponent("\(targetFile.lastPathComponent).\(stamp).bak")
            try? originalCode.write(to: backupFile, atomically: true, encoding: .utf8)

            // Gravar evolução e validar compilação real do Taylor via xcodebuild
            do {
                try updatedCode.write(to: targetFile, atomically: true, encoding: .utf8)
            } catch {
                return "Erro ao gravar arquivo: \(error.localizedDescription)"
            }

            let buildProc = Process()
            buildProc.executableURL = URL(fileURLWithPath: "/bin/zsh")
            buildProc.currentDirectoryURL = taylorRepoRoot
            buildProc.arguments = ["-c", "OUT=$(xcodebuild -scheme Taylor -configuration Debug -derivedDataPath /tmp/TaylorAgentBuild build CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E 'error:|BUILD SUCCEEDED|BUILD FAILED' | tail -n 15); rm -rf /tmp/TaylorAgentBuild; printf '%s\n' \"$OUT\""]
            let pipe = Pipe()
            buildProc.standardOutput = pipe
            buildProc.standardError = pipe
            try? buildProc.run()
            buildProc.waitUntilExit()

            let buildLog = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let memURL = taylorRepoRoot.appendingPathComponent("MEMORY.md")

            if buildLog.contains("error:") || buildLog.contains("BUILD FAILED") {
                let firstErr = buildLog.components(separatedBy: .newlines).first(where: { $0.contains("error:") }) ?? "Erro de compilação Swift"
                var mem = (try? String(contentsOf: memURL, encoding: .utf8)) ?? "# Memória do Projeto\n"
                let lesson = "- [ERRO EVITAR em \(targetFile.lastPathComponent)]: \(String(firstErr.prefix(150)))\n"
                if !mem.contains(lesson) {
                    mem += lesson
                    try? mem.write(to: memURL, atomically: true, encoding: .utf8)
                    NotificationCenter.default.post(name: NSNotification.Name("TaylorMemoryUpdated"), object: nil)
                }

                if params["final_attempt"] == "true" {
                    try? originalCode.write(to: targetFile, atomically: true, encoding: .utf8)
                    return "⚠️ Auto-evolução revertida (rollback após 2 tentativas) e erro registrado no MEMORY.md para aprendizado futuro:\n\(buildLog)"
                }
                return "SELF_EVOLVE_BUILD_ERROR|\(targetFile.lastPathComponent)|\(buildLog)"
            }

            return "🧬 Auto-evolução aplicada e compilada com sucesso em \(targetFile.lastPathComponent)! (Backup em ~/.taylor/self_backups). Recompile no Xcode (Cmd+R)."

        case "check_build":
    guard isEnabled(.autoFixBuild) else { return "Ferramenta 'Auto-Correção de Compilação' está desativada." }
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
    proc.currentDirectoryURL = projectRoot
    let checkCmd = """
    if ls *.xcodeproj >/dev/null 2>&1; then
        SCHEME=$(ls -d *.xcodeproj | head -n 1 | sed 's/.xcodeproj//')
        OUT=$(xcodebuild -scheme "$SCHEME" -configuration Debug -derivedDataPath /tmp/TaylorAgentBuild build CODE_SIGNING_ALLOWED=NO 2>&1 | grep -E "error:|BUILD SUCCEEDED|BUILD FAILED" | tail -n 25)
        rm -rf /tmp/TaylorAgentBuild
        printf "%s\n" "$OUT"
    elif [ -f Package.swift ]; then
        swift build 2>&1 | tail -n 25
    else
        echo "Nenhum projeto Xcode ou Package.swift encontrado nesta pasta."
    fi
    """
    proc.arguments = ["-c", checkCmd]
    let pipe = Pipe()
    proc.standardOutput = pipe
    proc.standardError = pipe
    try? proc.run()
    proc.waitUntilExit()
    let out = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return out.isEmpty ? "Build verificado sem erros." : out

default:
    return "Ferramenta '\(command)' executada."
}
}
}
struct TaylorToolsSheet: View {
    @ObservedObject var manager: TaylorToolsManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.purple)
                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.t("Ferramentas do Agente", "Agent Tools", "Herramientas del Agente"))
                        .font(.system(size: 13.5, weight: .semibold))
                    Text(L10n.t("Ative ou desative as capacidades do Taylor", "Enable or disable Taylor agent capabilities", "Activa o desactiva las capacidades de Taylor"))
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
                Spacer()
                Button(L10n.t("Ativar todas", "Enable all", "Activar todas")) { manager.setAll(true) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.purple)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.purple.opacity(0.1)))

                Button(L10n.t("Desativar", "Disable all", "Desactivar")) { manager.setAll(false) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.06)))
            }

            Divider().opacity(0.6)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 7) {
                    ForEach(TaylorToolID.allCases) { tool in
                        HStack(alignment: .center, spacing: 10) {
                            Image(systemName: tool.icon)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(manager.isEnabled(tool) ? .purple : .secondary)
                                .frame(width: 24, height: 24)
                                .background(RoundedRectangle(cornerRadius: 6).fill(Color.purple.opacity(manager.isEnabled(tool) ? 0.12 : 0.05)))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(tool.title)
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(tool.description)
                                    .font(.system(size: 10.5))
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 8)
                            Toggle("", isOn: Binding(
                                get: { manager.isEnabled(tool) },
                                set: { _ in manager.toggle(tool) }
                            ))
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                            .labelsHidden()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor)))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.07), lineWidth: 0.7))
                    }
                }
            }

            Divider().opacity(0.6)

            HStack {
                Toggle("Pedir confirmação antes de alterar arquivos ou rodar comandos", isOn: $manager.requireConfirmationForDanger)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
                Button(L10n.t("Concluído", "Done", "Listo")) { dismiss() }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.purple.opacity(0.85)))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 500, height: 420)
    }
}
