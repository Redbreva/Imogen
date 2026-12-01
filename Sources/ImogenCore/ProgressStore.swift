import Foundation

public struct ImogenProgressData: Codable, Sendable {
    public var clearedLevels: Set<Int> = []
    public var bestByLevel: [Int: LevelBestRecord] = [:]
    public var questScores: [QuestScoreEntry] = []
    public var savedLevelNumber: Int?
    public var savedChangesRemaining: Int?
    public var savedDuckUnlocked: Bool?

    public init() {}
}

public final class ProgressStore {
    public private(set) var data: ImogenProgressData
    private let fileURL: URL

    public init(directory: URL? = nil) {
        let base = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Imogen", isDirectory: true)
        self.fileURL = base.appendingPathComponent("progress.json")
        if let raw = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(ImogenProgressData.self, from: raw) {
            self.data = decoded
        } else {
            self.data = ImogenProgressData()
            self.data.questScores = [
                QuestScoreEntry(initials: "MSA", levelsCleared: 16, changesRemaining: 62, totalTimeSeconds: 740),
                QuestScoreEntry(initials: "BBC", levelsCleared: 12, changesRemaining: 38, totalTimeSeconds: 615),
                QuestScoreEntry(initials: "ARC", levelsCleared: 8,  changesRemaining: 24, totalTimeSeconds: 420)
            ]
        }
    }

    public var hasSavedCheckpoint: Bool { data.savedLevelNumber != nil }

    public func saveCheckpoint(levelNumber: Int, changesRemaining: Int, duckUnlocked: Bool) {
        data.savedLevelNumber = levelNumber
        data.savedChangesRemaining = changesRemaining
        data.savedDuckUnlocked = duckUnlocked
        save()
    }

    public func recordLevelClear(levelNumber: Int, changesUsed: Int, timeSeconds: Double) {
        data.clearedLevels.insert(levelNumber)
        if let existing = data.bestByLevel[levelNumber] {
            if changesUsed < existing.fewestChangesUsed ||
               (changesUsed == existing.fewestChangesUsed && timeSeconds < existing.bestTimeSeconds) {
                data.bestByLevel[levelNumber] = LevelBestRecord(
                    levelNumber: levelNumber,
                    fewestChangesUsed: changesUsed,
                    bestTimeSeconds: timeSeconds
                )
            }
        } else {
            data.bestByLevel[levelNumber] = LevelBestRecord(
                levelNumber: levelNumber,
                fewestChangesUsed: changesUsed,
                bestTimeSeconds: timeSeconds
            )
        }
        save()
    }

    public func recordQuestScore(initials: String, levelsCleared: Int, changesRemaining: Int, totalTimeSeconds: Double) {
        let clean = String(initials.uppercased().filter { $0.isLetter || $0.isNumber }.prefix(3))
        let entry = QuestScoreEntry(
            initials: clean.isEmpty ? "IMG" : clean,
            levelsCleared: levelsCleared,
            changesRemaining: changesRemaining,
            totalTimeSeconds: totalTimeSeconds
        )
        data.questScores.append(entry)
        data.questScores.sort {
            if $0.levelsCleared != $1.levelsCleared { return $0.levelsCleared > $1.levelsCleared }
            if $0.changesRemaining != $1.changesRemaining { return $0.changesRemaining > $1.changesRemaining }
            return $0.totalTimeSeconds < $1.totalTimeSeconds
        }
        if data.questScores.count > 8 {
            data.questScores = Array(data.questScores.prefix(8))
        }
        save()
    }

    private func save() {
        let dir = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let encoded = try? JSONEncoder().encode(data) {
            try? encoded.write(to: fileURL, options: .atomic)
        }
    }
}
