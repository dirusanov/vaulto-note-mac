import Foundation
import XCTest
@testable import VaultoNote

/// The broadcast protocol is shared with Vaulto Island (docs/ECOSYSTEM.md); keep it stable.
final class DictationBroadcasterTests: XCTestCase {
    private func received(_ name: Notification.Name, while action: () -> Void) -> [[AnyHashable: Any]] {
        var infos: [[AnyHashable: Any]] = []
        let center = DistributedNotificationCenter.default()
        let token = center.addObserver(forName: name, object: DictationBroadcaster.sender, queue: .main) { note in
            infos.append(note.userInfo ?? [:])
        }
        defer { center.removeObserver(token) }
        action()
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        return infos
    }

    func testStatesFollowTheProtocol() {
        let broadcaster = DictationBroadcaster()
        let started = Date(timeIntervalSince1970: 1_800_000_000)
        let infos = received(DictationBroadcaster.stateName) {
            broadcaster.recording(started: started)
            broadcaster.transcribing()
            broadcaster.idle(done: true)
            broadcaster.idle(done: false)
        }
        XCTAssertEqual(infos.map { $0["phase"] as? String }, ["recording", "transcribing", "idle", "idle"])
        XCTAssertEqual(infos[0]["started"] as? Double, 1_800_000_000)
        XCTAssertEqual(infos[2]["outcome"] as? String, "done")
        XCTAssertEqual(infos[3]["outcome"] as? String, "none")
        XCTAssertTrue(infos.allSatisfy { $0["v"] as? Int == 1 })
        // Only state crosses the process boundary — never text.
        XCTAssertTrue(infos.allSatisfy { Set($0.keys.compactMap { $0 as? String }).isSubset(of: ["v", "phase", "started", "outcome"]) })
    }

    func testLevelsAreThrottledAndClamped() {
        let broadcaster = DictationBroadcaster()
        let infos = received(DictationBroadcaster.levelName) {
            for _ in 0..<20 { broadcaster.level(3) }
        }
        XCTAssertEqual(infos.count, 1)
        XCTAssertEqual(infos.first?["level"] as? Double, 1)
    }

    func testDisabledBroadcasterIsSilent() {
        let broadcaster = DictationBroadcaster()
        broadcaster.isEnabled = false
        let infos = received(DictationBroadcaster.stateName) {
            broadcaster.recording(started: Date())
            broadcaster.idle(done: true)
        }
        XCTAssertTrue(infos.isEmpty)
    }
}
