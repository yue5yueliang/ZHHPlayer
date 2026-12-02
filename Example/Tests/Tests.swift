import AVFoundation
import XCTest
import UIKit
import ZHHPlayer

@MainActor
final class Tests: XCTestCase {

    private var engine: MockPlayerEngine!
    private var session: PlayerSession!
    private let sampleURL = URL(string: "https://example.com/video.mp4")!

    override func setUp() {
        super.setUp()
        PlayerSession.clearPlayRecords()
        engine = MockPlayerEngine()
        session = PlayerSession(engine: engine, configuration: .default)
    }

    override func tearDown() {
        session.stop()
        PlayerSession.clearPlayRecords()
        session = nil
        engine = nil
        super.tearDown()
    }

    // MARK: - ListPlaybackVisibility

    func testVisibilityRatioFullyContained() {
        let frame = CGRect(x: 10, y: 10, width: 100, height: 100)
        let viewport = CGRect(x: 0, y: 0, width: 200, height: 200)
        XCTAssertEqual(ListPlaybackVisibility.ratio(frame: frame, viewport: viewport), 1, accuracy: 0.0001)
    }

    func testVisibilityRatioHalfOverlap() {
        let frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        let viewport = CGRect(x: 0, y: 50, width: 100, height: 100)
        XCTAssertEqual(ListPlaybackVisibility.ratio(frame: frame, viewport: viewport), 0.5, accuracy: 0.0001)
    }

    func testVisibilityRatioNoOverlap() {
        let frame = CGRect(x: 0, y: 0, width: 50, height: 50)
        let viewport = CGRect(x: 100, y: 100, width: 50, height: 50)
        XCTAssertEqual(ListPlaybackVisibility.ratio(frame: frame, viewport: viewport), 0, accuracy: 0.0001)
    }

    func testVisibilityRatioZeroSizeFrame() {
        let frame = CGRect(x: 0, y: 0, width: 0, height: 40)
        let viewport = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertEqual(ListPlaybackVisibility.ratio(frame: frame, viewport: viewport), 0, accuracy: 0.0001)
    }

    // MARK: - PlayerConfiguration

    func testConfigurationClampsTimeIntervalAndVolume() {
        let configuration = PlayerConfiguration(
            timeUpdateInterval: 0.01,
            preferredForwardBufferDuration: -1,
            volume: 2,
            rate: 0,
            loop: true
        )
        XCTAssertEqual(configuration.timeUpdateInterval, 0.05, accuracy: 0.0001)
        XCTAssertEqual(configuration.preferredForwardBufferDuration, 0, accuracy: 0.0001)
        XCTAssertEqual(configuration.volume ?? -1, 1, accuracy: 0.0001)
        XCTAssertEqual(configuration.rate, 1, accuracy: 0.0001)
        XCTAssertTrue(configuration.loop)
    }

    // MARK: - Session 状态机

    func testLoadReadyAutoplayBecomesPlaying() {
        let media = PlayerMedia(url: sampleURL, title: "demo")
        session.load(media)

        XCTAssertEqual(engine.loadCount, 1)
        guard case .loading = session.state else {
            return XCTFail("load 后应为 loading，实际 \(session.state)")
        }

        engine.emit(.ready(duration: 120))
        XCTAssertEqual(engine.playCount, 1)
        guard case .playing = session.state else {
            return XCTFail("autoplay 后应为 playing，实际 \(session.state)")
        }
    }

    func testPlayPauseRoundTrip() {
        preparePlayingSession(autoplay: false)

        session.play()
        guard case .playing = session.state else {
            return XCTFail("play 后应为 playing，实际 \(session.state)")
        }

        session.pause(reason: .user)
        guard case let .paused(_, reason) = session.state else {
            return XCTFail("pause 后应为 paused，实际 \(session.state)")
        }
        XCTAssertEqual(reason, .user)
        XCTAssertEqual(engine.pauseCount, 1)
    }

    func testEndedWithLoopTriggersReplay() {
        session.updateConfiguration(PlayerConfiguration(autoplay: true, loop: true))
        preparePlayingSession(autoplay: true)
        engine.resetCallCounts()

        engine.emit(.ended)
        XCTAssertEqual(engine.replayCount, 1)
        guard case .playing = session.state else {
            return XCTFail("loop 后应回到 playing，实际 \(session.state)")
        }
    }

    func testPausedAfterEndedDoesNotOverrideEnded() {
        session.updateConfiguration(PlayerConfiguration(autoplay: true, loop: false))
        preparePlayingSession(autoplay: true)

        engine.emit(.ended)
        guard case .ended = session.state else {
            return XCTFail("应为 ended，实际 \(session.state)")
        }

        engine.emit(.paused)
        guard case .ended = session.state else {
            return XCTFail("ended 后的 paused 不应覆盖状态，实际 \(session.state)")
        }
    }

    func testLifecycleResignAndBecomeActive() {
        session.updateConfiguration(
            PlayerConfiguration(autoplay: true, pauseWhenAppResignActive: true, resumeWhenAppBecomeActive: true)
        )
        preparePlayingSession(autoplay: true)
        engine.resetCallCounts()

        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        XCTAssertEqual(engine.pauseCount, 1)
        guard case let .paused(_, reason) = session.state else {
            return XCTFail("失活后应为 paused，实际 \(session.state)")
        }
        XCTAssertEqual(reason, .appLifecycle)

        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertEqual(engine.playCount, 1)
        guard case .playing = session.state else {
            return XCTFail("回前台应恢复 playing，实际 \(session.state)")
        }
    }

    func testResumePlayRecordAppliesStartTimeOnReload() {
        session.updateConfiguration(PlayerConfiguration(autoplay: false, resumePlayRecord: true))
        let media = PlayerMedia(url: sampleURL)
        session.load(media)
        engine.emit(.ready(duration: 200))
        engine.currentTime = 42
        session.play()

        session.stop()
        engine.resetCallCounts()

        session.load(media)
        XCTAssertEqual(engine.loadCount, 1)
        XCTAssertEqual(engine.lastMedia?.startTime ?? -1, 42, accuracy: 0.0001)
    }

    func testBufferingEnterAndLeave() {
        preparePlayingSession(autoplay: true)

        engine.emit(.buffering(true))
        guard case .buffering = session.state else {
            return XCTFail("进入缓冲应为 buffering，实际 \(session.state)")
        }

        engine.emit(.buffering(false))
        guard case .playing = session.state else {
            return XCTFail("缓冲结束应回 playing，实际 \(session.state)")
        }
    }

    func testAudioInterruptionPausesAndCanResume() {
        preparePlayingSession(autoplay: true)
        engine.resetCallCounts()

        NotificationCenter.default.post(
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue]
        )
        guard case let .paused(_, reason) = session.state else {
            return XCTFail("打断开始应为 paused，实际 \(session.state)")
        }
        XCTAssertEqual(reason, .interruption)
        XCTAssertEqual(engine.pauseCount, 1)

        NotificationCenter.default.post(
            name: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            userInfo: [
                AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue,
                AVAudioSessionInterruptionOptionKey: AVAudioSession.InterruptionOptions.shouldResume.rawValue
            ]
        )
        XCTAssertEqual(engine.playCount, 1)
        guard case .playing = session.state else {
            return XCTFail("打断结束且 shouldResume 应恢复 playing，实际 \(session.state)")
        }
    }

    func testUserPauseDoesNotResumeOnBecomeActive() {
        session.updateConfiguration(
            PlayerConfiguration(autoplay: true, pauseWhenAppResignActive: true, resumeWhenAppBecomeActive: true)
        )
        preparePlayingSession(autoplay: true)

        session.pause(reason: .user)
        engine.resetCallCounts()

        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        XCTAssertEqual(engine.playCount, 0)
        guard case let .paused(_, reason) = session.state else {
            return XCTFail("用户暂停后回前台应保持 paused，实际 \(session.state)")
        }
        XCTAssertEqual(reason, .user)
    }

    func testInvalidMediaFailsImmediately() {
        let bad = PlayerMedia(url: URL(string: "ftp://example.com/a.mp4")!)
        session.load(bad)
        guard case let .failed(_, error) = session.state else {
            return XCTFail("非法 scheme 应为 failed，实际 \(session.state)")
        }
        XCTAssertEqual(error, .invalidMedia(bad.url))
        XCTAssertEqual(engine.loadCount, 0)
    }

    func testEngineFailureMapsToFailedState() {
        preparePlayingSession(autoplay: false)
        engine.emit(.failed(.playbackFailed(description: "boom")))
        guard case let .failed(_, error) = session.state else {
            return XCTFail("引擎失败应为 failed，实际 \(session.state)")
        }
        XCTAssertEqual(error, .playbackFailed(description: "boom"))
    }

    // MARK: - LandscapeRotation 契约

    func testLandscapeSupportedOrientationsNilWithoutActiveSession() {
        XCTAssertNil(LandscapeRotationManager.supportedInterfaceOrientations(for: nil))
        XCTAssertFalse(LandscapeRotationManager.hasActiveFullscreenSession)
    }

    func testLandscapeResolveFallsBackWhenInactive() {
        let mask = LandscapeRotationManager.resolveSupportedInterfaceOrientations(for: nil, fallback: .portrait)
        XCTAssertEqual(mask, .portrait)
    }

    // MARK: - 私有辅助

    private func preparePlayingSession(autoplay: Bool) {
        session.updateConfiguration(
            PlayerConfiguration(
                autoplay: autoplay,
                pauseWhenAppResignActive: session.configuration.pauseWhenAppResignActive,
                resumeWhenAppBecomeActive: session.configuration.resumeWhenAppBecomeActive,
                loop: session.configuration.loop,
                updatesNowPlayingInfo: false
            )
        )
        session.load(PlayerMedia(url: sampleURL, title: "demo"))
        engine.emit(.ready(duration: 100))
        if !autoplay {
            guard case .ready = session.state else {
                XCTFail("非 autoplay 应为 ready，实际 \(session.state)")
                return
            }
        }
    }
}
