import XCTest
@testable import ComboFlow

final class PoseFeedbackTests: XCTestCase {
    func testNoPoseNeverInventsGrade() {
        let result = PoseFeedback.evaluate(frames: [], sampledFrames: 60, techniqueID: "jab")
        XCTAssertNil(result.score)
        XCTAssertFalse(result.cues.isEmpty)
    }
    func testLowConfidenceTrackingNeverGrades() {
        let frames = (0..<30).map { frame(index: $0, confidence: 0.2, moving: true) }
        XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: 30, techniqueID: "cross").score)
    }
    func testStandingStillNeverGrades() {
        let frames = (0..<30).map { frame(index: $0, confidence: 0.9, moving: false) }
        XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: 30, techniqueID: "jab").score)
    }
    func testInsufficientCoverageNeverGrades() {
        let frames = (0..<20).map { frame(index: $0, confidence: 0.9, moving: true) }
        XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: 100, techniqueID: "hook").score)
    }
    func testClearMovementReportsObservableGuardOnly() {
        let frames = (0..<30).map { frame(index: $0, confidence: 0.9, moving: true) }
        let result = PoseFeedback.evaluate(frames: frames, sampledFrames: 30, techniqueID: "one-two")
        XCTAssertNotNil(result.score)
        XCTAssertTrue((0...100).contains(result.score ?? -1))
        XCTAssertEqual(result.metrics.first?.id, "guard")
        XCTAssertTrue(result.analysisNote.contains("does not measure power"))
        XCTAssertFalse(result.cues.joined().contains("activation"))
    }
    func testUncertainResultRoundTripsWithoutScore() throws {
        let source = PoseFeedback.evaluate(frames: [], sampledFrames: 0, techniqueID: "jab")
        let decoded = try JSONDecoder().decode(TrainingResult.self, from: JSONEncoder().encode(source))
        XCTAssertEqual(source, decoded)
        XCTAssertNil(decoded.score)
    }
    func testOverheadMovementIsNotScoredAsJab() {
        let frames = (0..<30).map { index -> PoseFrame in
            let base = frame(index: index, confidence: 0.9, moving: false)
            var joints = base.joints
            let reach = (sin(Double(index) * 0.5) + 1) * 0.16
            joints["leftWrist"] = .init(x: 0.4, y: 0.72 + reach, confidence: 0.9)
            joints["leftElbow"] = .init(x: 0.4, y: 0.7 + reach / 2, confidence: 0.9)
            return PoseFrame(time: base.time, joints: joints)
        }
        XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: 30, techniqueID: "jab").score)
    }
    func testOneMovingArmDoesNotCountAsOneTwo() {
        let frames = (0..<30).map { index -> PoseFrame in
            let base = frame(index: index, confidence: 0.9, moving: true)
            var joints = base.joints
            joints["rightWrist"] = .init(x: 0.64, y: 0.72, confidence: 0.9)
            joints["rightElbow"] = .init(x: 0.6, y: 0.58, confidence: 0.9)
            return PoseFrame(time: base.time, joints: joints)
        }
        XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: 30, techniqueID: "one-two").score)
        XCTAssertNotNil(PoseFeedback.evaluate(frames: frames, sampledFrames: 30, techniqueID: "jab").score)
    }
    func testDroppedFreeHandLowersGuardScore() {
        func frames(guardUp: Bool) -> [PoseFrame] {
            (0..<30).map { index in
                let base = frame(index: index, confidence: 0.9, moving: true)
                var joints = base.joints
                joints["rightWrist"] = .init(x: 0.64, y: guardUp ? 0.72 : 0.42, confidence: 0.9)
                joints["rightElbow"] = .init(x: 0.6, y: 0.58, confidence: 0.9)
                return PoseFrame(time: base.time, joints: joints)
            }
        }
        let good = PoseFeedback.evaluate(frames: frames(guardUp: true), sampledFrames: 30, techniqueID: "jab")
        let dropped = PoseFeedback.evaluate(frames: frames(guardUp: false), sampledFrames: 30, techniqueID: "jab")
        XCTAssertEqual(good.score, 100)
        XCTAssertNotNil(dropped.score)
        XCTAssertLessThan(dropped.score ?? 100, good.score ?? 0)
    }
    func testJabUsesLeadArmForSelectedStance() {
        let frames = (0..<30).map { index -> PoseFrame in
            let base = frame(index: index, confidence: 0.9, moving: true)
            var joints = base.joints
            joints["rightWrist"] = .init(x: 0.64, y: 0.72, confidence: 0.9)
            joints["rightElbow"] = .init(x: 0.6, y: 0.58, confidence: 0.9)
            return PoseFrame(time: base.time, joints: joints)
        }
        XCTAssertNotNil(PoseFeedback.evaluate(frames: frames, sampledFrames: 30, techniqueID: "jab", stance: "Orthodox").score)
        XCTAssertNil(PoseFeedback.evaluate(frames: frames, sampledFrames: 30, techniqueID: "jab", stance: "Southpaw").score)
    }
    private func frame(index: Int, confidence: Double, moving: Bool) -> PoseFrame {
        func p(_ x: Double, _ y: Double) -> PosePoint { .init(x: x, y: y, confidence: confidence) }
        let progress = moving ? (sin(Double(index) * 0.5) + 1) / 2 : 0
        let reach = 0.04 + progress * 0.3
        return PoseFrame(time: Double(index) * 0.2, joints: [
            "leftShoulder": p(0.4,0.7), "rightShoulder": p(0.6,0.7),
            "leftHip": p(0.42,0.4), "rightHip": p(0.58,0.4),
            "leftWrist": p(0.4 - reach,0.72), "rightWrist": p(0.6 + reach,0.72),
            "leftElbow": p(0.4 - progress * 0.17,0.58 + progress * 0.12), "rightElbow": p(0.6 + progress * 0.17,0.58 + progress * 0.12)
        ])
    }
}
