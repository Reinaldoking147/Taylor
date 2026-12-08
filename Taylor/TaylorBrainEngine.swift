import Foundation

@MainActor
final class TaylorBrainEngine {
    static let shared = TaylorBrainEngine()
    private init() {}

    func reflectAndLearn(
        userPrompt: String,
        assistantResponse: String,
        projectRoot: URL,
        serverPort: Int,
        modelName: String
    ) async {
        let cleanUser = userPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAI = assistantResponse.trimmingCharacters(in: .whitespacesAndNewlines)

        // Ignorar saudações curtas ou respostas vazias
        guard cleanUser.count >= 25, cleanAI.count >= 40 else { return }
        guard !cleanUser.hasPrefix("[RESULTADO DA FERRAMENTA") else { return }

        let memURL = projectRoot.appendingPathComponent("MEMORY.md")
        let existingMemory = (try? String(contentsOf: memURL, encoding: .utf8)) ?? ""

        let reflectionPrompt = """
        Analise a troca abaixo entre o usuário e o assistente e extraia APENAS 1 fato técnico novo, regra de preferência do usuário, decisão de arquitetura ou solução de erro que valha a pena memorizar para o futuro deste projeto.
        Se não houver nenhum aprendizado novo relevante ou se já estiver na memória atual, responda exatamente: NADA

        MEMÓRIA ATUAL:
        \(String(existingMemory.prefix(4500)))

        USUÁRIO: \(String(cleanUser.prefix(800)))
        ASSISTENTE: \(String(cleanAI.prefix(1000)))

        Responda em uma única frase curta e objetiva (sem markdown extra, sem prefixos):
        """

        guard let learned = await queryQuickLLM(prompt: reflectionPrompt, port: serverPort, model: modelName) else { return }
        let trimmed = learned.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-*•\"' "))

        guard !trimmed.isEmpty,
              !trimmed.uppercased().contains("NADA"),
              trimmed.count >= 12,
              trimmed.count <= 220,
              !existingMemory.lowercased().contains(trimmed.lowercased()) else { return }

        var updated = existingMemory.isEmpty ? "# Memória e Aprendizados do Projeto\n" : existingMemory
        if !updated.hasSuffix("\n") { updated += "\n" }
        updated += "- \(trimmed)\n"

        try? updated.write(to: memURL, atomically: true, encoding: .utf8)
        NotificationCenter.default.post(name: NSNotification.Name("TaylorMemoryUpdated"), object: nil)

        // Se a memória passar de 35 linhas, consolidar automaticamente para manter alta densidade
        let lines = updated.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        if lines.count > 100 {
            await consolidateMemory(memURL: memURL, currentContent: updated, port: serverPort, model: modelName)
        }
    }

    private func consolidateMemory(memURL: URL, currentContent: String, port: Int, model: String) async {
        let prompt = """
        Você é o sistema de consolidação de memória de um agente de engenharia de software.
        Reescreva a memória abaixo unindo itens repetidos, removendo informações obsoletas e mantendo no máximo 60 tópicos essenciais, claros e diretos em formato de lista (- item):

        \(currentContent)
        """
        guard let consolidated = await queryQuickLLM(prompt: prompt, port: port, model: model) else { return }
        let clean = consolidated.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.count >= 60 {
            let finalDoc = "# Memória Consolidada do Projeto\n" + clean + "\n"
            try? finalDoc.write(to: memURL, atomically: true, encoding: .utf8)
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
                ["role": "system", "content": "Você é um extrator silencioso de conhecimento técnico. Seja extremamente conciso."],
                ["role": "user", "content": prompt]
            ],
            "stream": false,
            "temperature": 0.1,
            "max_tokens": 180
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
