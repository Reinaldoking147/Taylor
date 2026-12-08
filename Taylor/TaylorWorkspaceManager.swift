import Foundation
import SwiftUI
import Combine

struct TaylorBotWorkspace: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var projectPath: String
    var attachedFilePaths: [String] = []
    var updatedAt: Date = Date()
}

struct PersistedChatItem: Codable {
    var role: String
    var content: String
    var thinking: String
    var toolSteps: [String]
}

@MainActor
final class TaylorWorkspaceManager: ObservableObject {
    @Published var bots: [TaylorBotWorkspace] = []
    @Published var activeBotID: UUID? = nil

    private let botsKey = "Taylor_Workspaces_v1"

    init() {
        loadBots()
    }

    var activeBot: TaylorBotWorkspace? {
        guard let id = activeBotID else { return nil }
        return bots.first(where: { $0.id == id })
    }

    func loadBots() {
        if let data = UserDefaults.standard.data(forKey: botsKey),
           let decoded = try? JSONDecoder().decode([TaylorBotWorkspace].self, from: data) {
            self.bots = decoded
        }
    }

    func saveBots() {
        if let data = try? JSONEncoder().encode(bots) {
            UserDefaults.standard.set(data, forKey: botsKey)
        }
    }

    @discardableResult
    func createBot(name: String, folderURL: URL) -> TaylorBotWorkspace {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? folderURL.lastPathComponent
            : name.trimmingCharacters(in: .whitespacesAndNewlines)
        let newBot = TaylorBotWorkspace(name: cleanName, projectPath: folderURL.path)
        bots.insert(newBot, at: 0)
        saveBots()
        activeBotID = newBot.id
        return newBot
    }

    func updateBot(_ updated: TaylorBotWorkspace) {
        if let idx = bots.firstIndex(where: { $0.id == updated.id }) {
            var copy = updated
            copy.updatedAt = Date()
            bots[idx] = copy
            saveBots()
        }
    }

    func deleteBot(_ bot: TaylorBotWorkspace) {
        let folderName = URL(fileURLWithPath: bot.projectPath).lastPathComponent
        TaylorBrainEngine.shared.deleteProjectMemory(projectName: folderName)
        let chatFile = chatStorageURL(for: bot.id)
        try? FileManager.default.removeItem(at: chatFile)
        bots.removeAll { $0.id == bot.id }
        if activeBotID == bot.id {
            activeBotID = nil
        }
        saveBots()
    }

    private func chatStorageURL(for botID: UUID) -> URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".taylor/chats")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("\(botID.uuidString).json")
    }

    func saveChatHistory(for botID: UUID, items: [PersistedChatItem]) {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: chatStorageURL(for: botID), options: .atomic)
        }
    }

    func loadChatHistory(for botID: UUID) -> [PersistedChatItem] {
        guard let data = try? Data(contentsOf: chatStorageURL(for: botID)),
              let decoded = try? JSONDecoder().decode([PersistedChatItem].self, from: data) else {
            return []
        }
        return decoded
    }
}
