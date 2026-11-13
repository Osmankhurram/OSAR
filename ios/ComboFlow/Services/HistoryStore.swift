import Foundation
import Combine

@MainActor final class HistoryStore: ObservableObject {
    @Published private(set) var results: [TrainingResult] = []
    @Published var errorMessage: String?
    private var userID: String = "local"
    private var storageReadable = true
    private var fileURL: URL { get throws { try Self.storageDirectory().appendingPathComponent("history-\(userID).json") } }
    init() { reload(); removeOrphanedRecordings() }
    func setAccount(_ account: UserAccount?) {
        if let directory = try? Self.storageDirectory() {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent("ComboFlow-export.json"))
        }
        // Local guest history stays local; signing out cannot expose a previous account's results.
        userID = Self.scope(for: account)
        reload()
    }
    @discardableResult func add(_ result: TrainingResult) -> Bool {
        let previous = results
        results.removeAll { $0.id == result.id }; results.insert(result, at: 0)
        guard persist() else { results = previous; return false }
        return true
    }
    func discardUnsavedRecording(_ result: TrainingResult) {
        guard !results.contains(where: { $0.id == result.id }), let url = recordingURL(for: result) else { return }
        try? FileManager.default.removeItem(at: url)
    }
    @discardableResult private func removeOrphanedRecordings() -> Bool {
        do {
            let directory = try Self.storageDirectory()
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            let recordings = try Self.recordingsDirectory()
            let histories = files.filter { $0.lastPathComponent.hasPrefix("history-") && $0.pathExtension == "json" }
            var referenced = Set<String>()
            for file in histories {
                // If any protected history cannot be read, never risk deleting its recordings.
                let values = try JSONDecoder().decode([TrainingResult].self, from: Data(contentsOf: file))
                referenced.formUnion(values.compactMap(\.recordingFilename))
            }
            for file in try FileManager.default.contentsOfDirectory(at: recordings, includingPropertiesForKeys: nil) where !referenced.contains(file.lastPathComponent) {
                try FileManager.default.removeItem(at: file)
            }
            let export = directory.appendingPathComponent("ComboFlow-export.json")
            if FileManager.default.fileExists(atPath: export.path) { try FileManager.default.removeItem(at: export) }
            return true
        } catch { return false }
    }
    var hasLocalRecordings: Bool {
        results.contains { $0.recordingFilename != nil } || ((try? cleanupURL(for: userID)).map { FileManager.default.fileExists(atPath: $0.path) } ?? false)
    }
    /// An offline-only erase of this account's local recordings. Scores and cloud rows stay intact.
    @discardableResult func deleteRecordings() -> Bool {
        let previous = results
        do {
            let journal = try cleanupURL(for: userID)
            var names = Set(previous.compactMap(\.recordingFilename))
            if FileManager.default.fileExists(atPath: journal.path) {
                names.formUnion(try JSONDecoder().decode([String].self, from: Data(contentsOf: journal)))
            }
            names = Set(names.filter { $0 == URL(fileURLWithPath: $0).lastPathComponent })
            // Journal first, then metadata. A failed metadata write never unlinks a video;
            // a failed unlink remains retryable even after relaunch or signing out.
            try JSONEncoder().encode(names.sorted()).write(to: journal, options: [.atomic, .completeFileProtection])
            results = previous.map { value in var result = value; result.recordingFilename = nil; return result }
            guard persist() else { results = previous; return false }
            let directory = try Self.recordingsDirectory()
            var remaining: [String] = []
            for name in names {
                let url = directory.appendingPathComponent(name)
                do { if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) } }
                catch { remaining.append(name) }
            }
            if remaining.isEmpty {
                try FileManager.default.removeItem(at: journal)
                errorMessage = nil
                return true
            }
            try JSONEncoder().encode(remaining).write(to: journal, options: [.atomic, .completeFileProtection])
            errorMessage = "Some local videos couldn't be removed. Unlock this iPhone and retry Delete videos on this iPhone."
            return false
        } catch {
            errorMessage = "Video cleanup couldn't finish. Unlock this iPhone and retry Delete videos on this iPhone."
            return false
        }
    }
    private func cleanupURL(for scope: String) throws -> URL {
        try Self.storageDirectory().appendingPathComponent("video-cleanup-\(scope).json")
    }
    private func clearCleanupJournal(for scope: String) -> Bool {
        do {
            let url = try cleanupURL(for: scope)
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            return true
        } catch { errorMessage = "Local cleanup metadata couldn't be removed. Unlock this iPhone and retry."; return false }
    }
    @discardableResult func delete(_ result: TrainingResult) -> Bool {
        let previous = results
        results.removeAll { $0.id == result.id }
        // Commit the history first. A failed write must preserve both the row and its video.
        guard persist() else { results = previous; return false }
        return removeRecordings([result])
    }
    @discardableResult func deleteAll() -> Bool {
        let previous = results
        results = []
        guard persist() else { results = previous; return false }
        guard removeRecordings(previous), removeOrphanedRecordings(), clearCleanupJournal(for: userID) else {
            errorMessage = "History was removed, but local file cleanup couldn't finish. Unlock your phone and retry, or restart the app."
            return false
        }
        return true
    }
    @discardableResult func deleteAll(forAccount account: UserAccount) -> Bool {
        let scope = Self.scope(for: account)
        if userID == scope { return deleteAll() }
        do {
            let file = try Self.storageDirectory().appendingPathComponent("history-\(scope).json")
            let values = FileManager.default.fileExists(atPath: file.path) ? try JSONDecoder().decode([TrainingResult].self, from: Data(contentsOf: file)) : []
            try JSONEncoder().encode([TrainingResult]()).write(to: file, options: [.atomic, .completeFileProtection])
            guard removeRecordings(values), removeOrphanedRecordings(), clearCleanupJournal(for: scope) else {
                errorMessage = "Local account files couldn't be completely removed. Unlock this iPhone and retry deletion."
                return false
            }
            return true
        } catch { errorMessage = "Local account history couldn't be removed. Unlock this iPhone and retry deletion."; return false }
    }
    @discardableResult func removeSyncedDeletions(_ ids: Set<UUID>) -> Bool {
        guard !ids.isEmpty else { return true }
        let removed = results.filter { ids.contains($0.id) }
        let previous = results
        results.removeAll { ids.contains($0.id) }
        guard persist() else { results = previous; return false }
        return removeRecordings(removed)
    }
    private func removeRecordings(_ values: [TrainingResult]) -> Bool {
        do {
            for result in values {
                if let url = recordingURL(for: result), FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            }
            return true
        } catch {
            errorMessage = "The session was removed, but its video couldn't be deleted. Unlock this iPhone and restart the app to retry cleanup."
            return false
        }
    }
    private static func scope(for account: UserAccount?) -> String {
        account?.cloudUserID?.uuidString ?? account.map { String($0.appleUserID.utf8.map { String(format: "%02x", $0) }.joined().prefix(120)) } ?? "local"
    }
    func merge(_ remote: [TrainingResult]) {
        var byID = Dictionary(uniqueKeysWithValues: results.map { ($0.id, $0) })
        for result in remote where byID[result.id] == nil { byID[result.id] = result }
        results = byID.values.sorted { $0.date > $1.date }; persist()
    }
    func exportURL() throws -> URL {
        let url = try Self.storageDirectory().appendingPathComponent("ComboFlow-export.json")
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]; encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(results).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
    func recordingURL(for result: TrainingResult) -> URL? {
        guard let name = result.recordingFilename, name == URL(fileURLWithPath: name).lastPathComponent else { return nil }
        return try? Self.recordingsDirectory().appendingPathComponent(name)
    }
    private func reload() {
        do { let url = try fileURL; results = FileManager.default.fileExists(atPath: url.path) ? try JSONDecoder().decode([TrainingResult].self, from: Data(contentsOf: url)) : []; storageReadable = true; errorMessage = nil }
        catch { storageReadable = false; results = []; errorMessage = "Your history couldn't be opened. Unlock your phone and try again." }
    }
    @discardableResult private func persist() -> Bool {
        guard storageReadable else {
            errorMessage = "Your existing history couldn't be read. Unlock this iPhone and reopen the app before saving changes."
            return false
        }
        do {
            try JSONEncoder().encode(results).write(to: fileURL, options: [.atomic, .completeFileProtection])
            errorMessage = nil
            return true
        } catch { errorMessage = "Your result couldn't be saved. Check free storage and try again."; return false }
    }
    nonisolated static func storageDirectory() throws -> URL {
        var url = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("ComboFlow", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        var values = URLResourceValues(); values.isExcludedFromBackup = true; try url.setResourceValues(values)
        return url
    }
    nonisolated static func recordingsDirectory() throws -> URL {
        let url = try storageDirectory().appendingPathComponent("Recordings", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.complete])
        return url
    }
}
