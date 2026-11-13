import XCTest
@testable import ComboFlow

@MainActor final class HistoryStoreTests: XCTestCase {
    func testFailedDeletePreservesResultAndRecording() throws {
        try verifyFailedDeletion(deleteAll: false)
    }
    func testFailedDeleteAllPreservesResultsAndRecordings() throws {
        try verifyFailedDeletion(deleteAll: true)
    }
    func testUnreadableExistingHistoryCannotBeOverwrittenBySave() throws {
        let account = UserAccount(appleUserID: UUID().uuidString, displayName: "Test", cloudUserID: UUID())
        let file = try HistoryStore.storageDirectory().appendingPathComponent("history-\(account.cloudUserID!.uuidString).json")
        let corrupt = Data("unreadable-history".utf8)
        try corrupt.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = HistoryStore()
        store.setAccount(account)
        let result = TrainingResult(techniqueID: "jab", score: nil, cues: [], metrics: [], analysisNote: "Test")
        XCTAssertFalse(store.add(result))
        XCTAssertEqual(try Data(contentsOf: file), corrupt)
    }
    func testDeletingLocalVideosKeepsScoresAndOtherAccountVideo() throws {
        let store = HistoryStore()
        let first = UserAccount(appleUserID: UUID().uuidString, displayName: "First", cloudUserID: UUID())
        let second = UserAccount(appleUserID: UUID().uuidString, displayName: "Second", cloudUserID: UUID())
        let directory = try HistoryStore.recordingsDirectory()
        let firstVideo = directory.appendingPathComponent(UUID().uuidString + ".mov")
        let secondVideo = directory.appendingPathComponent(UUID().uuidString + ".mov")
        let storage = try HistoryStore.storageDirectory()
        defer {
            for account in [first, second] {
                try? FileManager.default.removeItem(at: storage.appendingPathComponent("history-\(account.cloudUserID!.uuidString).json"))
                try? FileManager.default.removeItem(at: storage.appendingPathComponent("video-cleanup-\(account.cloudUserID!.uuidString).json"))
            }
            try? FileManager.default.removeItem(at: firstVideo)
            try? FileManager.default.removeItem(at: secondVideo)
        }
        let firstResult = TrainingResult(techniqueID: "jab", score: 80, cues: ["Keep guard up"], metrics: [], analysisNote: "Test", recordingFilename: firstVideo.lastPathComponent)
        let secondResult = TrainingResult(techniqueID: "cross", score: 70, cues: [], metrics: [], analysisNote: "Test", recordingFilename: secondVideo.lastPathComponent)
        try Data([1]).write(to: firstVideo)
        try Data([2]).write(to: secondVideo)
        store.setAccount(first); XCTAssertTrue(store.add(firstResult))
        store.setAccount(second); XCTAssertTrue(store.add(secondResult))
        store.setAccount(first)
        XCTAssertTrue(store.deleteRecordings())
        XCTAssertEqual(store.results.first?.score, 80)
        XCTAssertEqual(store.results.first?.cues, ["Keep guard up"])
        XCTAssertNil(store.results.first?.recordingFilename)
        XCTAssertFalse(FileManager.default.fileExists(atPath: firstVideo.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: secondVideo.path))
        store.setAccount(second)
        XCTAssertEqual(store.results.first?.recordingFilename, secondVideo.lastPathComponent)
    }
    private func verifyFailedDeletion(deleteAll: Bool) throws {
        let account = UserAccount(appleUserID: UUID().uuidString, displayName: "Test", cloudUserID: UUID())
        let store = HistoryStore()
        store.setAccount(account)
        let filename = UUID().uuidString + ".mov"
        let video = try HistoryStore.recordingsDirectory().appendingPathComponent(filename)
        let file = try HistoryStore.storageDirectory().appendingPathComponent("history-\(account.cloudUserID!.uuidString).json")
        let result = TrainingResult(techniqueID: "jab", score: nil, cues: [], metrics: [], analysisNote: "Test", recordingFilename: filename)
        try Data([1,2,3]).write(to: video)
        XCTAssertTrue(store.add(result))
        // A directory at the file path deterministically forces the next atomic file write to fail.
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: file); try? FileManager.default.removeItem(at: video) }
        XCTAssertFalse(deleteAll ? store.deleteAll() : store.delete(result))
        XCTAssertEqual(store.results, [result])
        XCTAssertTrue(FileManager.default.fileExists(atPath: video.path))
        XCTAssertNotNil(store.errorMessage)
    }
}
