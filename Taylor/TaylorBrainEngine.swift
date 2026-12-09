import Foundation

@MainActor
final class TaylorBrainEngine {
    static let shared = TaylorBrainEngine()
    private init() {}

    var projectsStorageRoot: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".taylor/projects")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    func folderForProject(_ projectRoot: URL) -> URL {
        let safeName = projectRoot.lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
        let dir = projectsStorageRoot.appendingPathComponent(safeName)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func knowledgeBaseURL(for projectRoot: URL) -> URL {
        return folderForProject(projectRoot).appendingPathComponent("knowledge_base.jsonl")
    }

    func deleteProjectMemory(projectName: String) {
        let dir = projectsStorageRoot.appendingPathComponent(projectName)
        try? FileManager.default.removeItem(at: dir)
    }

    func listTrackedProjects() -> [String] {
        guard let items = try? FileManager.default.contentsOfDirectory(atPath: projectsStorageRoot.path) else { return [] }
        return items.filter { !$0.hasPrefix(".") }.sorted()
    }

    func retrieveRelevantKnowledge(for query: String, projectRoot: URL, maxSnippets: Int = 5) -> String {
        let words = Set(
            query.lowercased()
                .components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { $0.count >= 4 }
        )
        let kbURL = knowledgeBaseURL(for: projectRoot)
        guard !words.isEmpty,
              let raw = try? String(contentsOf: kbURL, encoding: .utf8) else { return "" }

        let lines = raw.components(separatedBy: .newlines).filter { !$0.isEmpty }
        var scored: [(score: Int, text: String)] = []

        for line in lines.suffix(2000) {
            guard let data = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: String],
                  let fact = obj["fact"] else { continue }
            let lowFact = fact.lowercased()
            let hits = words.filter { lowFact.contains($0) }.count
            if hits > 0 {
                scored.append((hits, fact))
            }
        }

        let top = scored.sorted { $0.score > $1.score }.prefix(maxSnippets).map { "- \($0.text)" }
        guard !top.isEmpty else { return "" }
        return "=== CONHECIMENTO RECUPERADO (\(projectRoot.lastPathComponent)) ===\n" + top.joined(separator: "\n")
    }

    func reflectAndLearn(
        userPrompt: String,
        assistantResponse: String,
        projectRoot: URL,
        serverPort: Int,
        modelName: String
    ) async {
        let cleanUser = userPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAI = assistantResponse.trimmingCharacters(in: .whitespacesAndNewlines)

        guard cleanUser.count >= 15, cleanAI.count >= 30 else { return }
        let internalPrefixes = ["[RESULTADO", "[Listou", "[Leu", "[Buscou", "[Aplicou", "[Executou", "[Pesquisou", "[Verificou", "[ARQUIVOS", "[SISTEMA]", "[FALHA", "[AUTO-CORREÇÃO", "[ROTINA"]
        if internalPrefixes.contains(where: { cleanUser.hasPrefix($0) }) { return }
        if cleanAI.contains("[TOOL:") || cleanAI.contains("```") { return }

        let reflectionPrompt = """
        Se houver uma decisão técnica importante, regra ou preferência do usuário abaixo, resuma em UMA frase curta (máx 150 caracteres). Se for apenas conversa comum ou leitura de arquivo, responda exatamente: NADA.

        USUÁRIO: \(String(cleanUser.prefix(600)))
        ASSISTENTE: \(String(cleanAI.prefix(800)))
        """

        guard let extracted = await queryQuickLLM(prompt: reflectionPrompt, port: serverPort, model: modelName) else { return }
        let cleaned = extracted.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "-*•\"' "))
        guard cleaned.count >= 12, !cleaned.uppercased().contains("NADA"), !cleaned.contains("[TOOL:"), !cleaned.contains("```") else { return }
        let fact = String(cleaned.prefix(200))

        let kbURL = knowledgeBaseURL(for: projectRoot)
        let entry: [String: String] = [
            "date": ISO8601DateFormatter().string(from: Date()),
            "project": projectRoot.lastPathComponent,
            "path": projectRoot.path,
            "fact": fact
        ]
        if let jsonData = try? JSONSerialization.data(withJSONObject: entry),
           let jsonLine = String(data: jsonData, encoding: .utf8) {
            let lineData = (jsonLine + "\n").data(using: .utf8)!
            if FileManager.default.fileExists(atPath: kbURL.path),
               let handle = try? FileHandle(forWritingTo: kbURL) {
                handle.seekToEndOfFile()
                handle.write(lineData)
                try? handle.close()
            } else {
                try? lineData.write(to: kbURL)
            }
        }

        let metaURL = folderForProject(projectRoot).appendingPathComponent("project_path.txt")
        try? projectRoot.path.write(to: metaURL, atomically: true, encoding: .utf8)

        let memURL = projectRoot.appendingPathComponent("MEMORY.md")
        var updated = (try? String(contentsOf: memURL, encoding: .utf8)) ?? "# Memória e Aprendizados (\(projectRoot.lastPathComponent))\n"
        if !updated.lowercased().contains(fact.lowercased()) {
            if !updated.hasSuffix("\n") { updated += "\n" }
            updated += "- \(fact)\n"
            try? updated.write(to: memURL, atomically: true, encoding: .utf8)
            NotificationCenter.default.post(name: NSNotification.Name("TaylorMemoryUpdated"), object: nil)
        }
    }

    private func queryQuickLLM(prompt: String, port: Int, model: String) async -> String? {
        guard let url = URL(string: "http://localhost:\(port)/v1/chat/completions") else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": "Extraia conhecimento técnico em 1 frase curta."],
                ["role": "user", "content": prompt]
            ],
            "stream": false,
            "temperature": 0.1,
            "max_tokens": 120
        ]

        guard let httpBody = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        req.httpBody = httpBody

        do {
            let (data, _) = try await URLSession.shared.data(for: req)
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let msg = choices.first?["message"] as? [String: Any],
               let content = msg["content"] as? String {
                return content
            }
        } catch {}
        return nil
    }
}
