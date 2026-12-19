import XCTest
@testable import ComboFlow

@MainActor final class LiveCoachTests: XCTestCase {
    private func decode(_ json: String) -> LiveCoachPeer.Event? {
        LiveCoachPeer.Event(data: Data(json.utf8))
    }

    func testOnlyGPTLive12CanStartCameraAndMicrophoneSharing() {
        XCTAssertEqual(decode(#"{"type":"session.started","session":{"id":"live_test","model":"gpt-live-1.2"}}"#), .started)
        XCTAssertEqual(decode(#"{"type":"session.started","session":{"model":"gpt-live-1.1"}}"#), .ended)
        XCTAssertEqual(decode(#"{"type":"session.started","session":{"model":"gpt-live-1.2-quip"}}"#), .ended)
        XCTAssertEqual(decode(#"{"type":"session.started","session":{"id":"live_test"}}"#), .ended)
        XCTAssertEqual(decode(#"{"type":"session.started"}"#), .ended)
    }

    func testOnlyCoachSpeechBecomesACaption() {
        XCTAssertEqual(decode(#"{"type":"session.output_transcript.delta","delta":"Lower slowly."}"#),
                       .caption("Lower slowly."))
        XCTAssertNil(decode(#"{"type":"session.input_transcript.delta","delta":"Private words"}"#))
        XCTAssertNil(decode(#"{"type":"session.output_transcript.delta"}"#))
        XCTAssertNil(decode("malformed"))
        XCTAssertEqual(decode(#"{"type":"error"}"#), .ended)
        XCTAssertEqual(decode(#"{"type":"session.closed"}"#), .ended)
    }

    func testPreviewDoesNotOpenCallAndStopIsIdempotent() {
        for live in [false, true] {
            let camera = CameraService()
            let coach = LiveCoach()
            camera.startRecording(liveCoaching: live)
            XCTAssertFalse(camera.isRecording)
            XCTAssertTrue(camera.session.outputs.isEmpty)
            XCTAssertEqual(coach.state, .idle)
            XCTAssertNil(camera.recordingVideoOutput)
            coach.start(technique: Technique.find("march"), camera: camera, accountID: UUID())
            guard case .failed = coach.state else { return XCTFail("A set must be recording before coaching can start.") }
            coach.stop()
            coach.stop()
            XCTAssertEqual(coach.state, .idle)
            XCTAssertEqual(coach.caption, "")
        }
    }

    func testSubscriptionGuidanceOnlyAppearsForCoachSubscriptionDenials() {
        let path = "functions/v1/live-coach"
        let denial = Data(#"{"error":"subscription_required"}"#.utf8)
        let other = Data(#"{"error":"apple_account_required"}"#.utf8)
        typealias Failure = CloudService.CloudError
        XCTAssertEqual(Failure.responseError(path: path, status: 403, data: denial), .subscriptionRequired)
        XCTAssertEqual(Failure.responseError(path: path, status: 403, data: other), .requestFailed)
        XCTAssertEqual(Failure.responseError(path: path, status: 403, data: Data()), .requestFailed)
        XCTAssertEqual(Failure.responseError(path: path, status: 502, data: denial), .requestFailed)
        XCTAssertEqual(Failure.responseError(path: "rest/v1/history", status: 403, data: denial), .requestFailed)
    }

    // Generate a genuine, local WebRTC offer without calling the broker, starting
    // the microphone, supplying camera frames, or logging private ICE addresses.
    func testLiveOfferMatchesBrokerContract() async throws {
        let peer = try LiveCoachPeer(maxVideoFPS: 12)
        defer { peer.close() }
        let offer = try await peer.makeOffer()
        let media = offer.components(separatedBy: "\r\nm=").dropFirst()
        XCTAssertTrue(offer.hasPrefix("v=0\r\n"))
        XCTAssertEqual(media.count, 3)
        XCTAssertTrue(media.contains { $0.hasPrefix("audio ") && $0.contains("a=sendrecv") })
        XCTAssertTrue(media.contains { $0.hasPrefix("video ") && $0.contains("a=sendonly") && $0.contains("H264/90000") })
        XCTAssertTrue(media.contains { $0.hasPrefix("application ") && $0.contains("webrtc-datachannel") })
        let transaction = "aa." + String(repeating: "x", count: 16_378) + ".bb"
        XCTAssertEqual(transaction.utf8.count, 16_384)
        let body = try JSONEncoder().encode(["technique_id": "march", "sdp": offer,
                                             "store_transaction": transaction])
        XCTAssertLessThanOrEqual(body.count, 65_536)
    }
}
