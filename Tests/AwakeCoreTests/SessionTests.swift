import AwakeCore
import Foundation
import Testing

@Suite struct SessionTests {
    let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func titles() {
        #expect(Preset.allCases.map(\.title) == ["Until Turned Off", "15 Minutes", "30 Minutes", "1 Hour", "2 Hours", "4 Hours", "8 Hours"])
    }

    @Test func indefiniteNeverEnds() {
        let session = Session(.indefinitely, from: start)
        #expect(session.end == nil && !session.isOver(at: .distantFuture))
        #expect(session.status(at: start) == "Awake until turned off")
    }

    @Test func endsOnTime() {
        let session = Session(.minutes30, from: start)
        #expect(!session.isOver(at: start + 1799))
        #expect(session.isOver(at: start + 1800))
    }

    @Test(arguments: [(0.0, "Awake for 2 h more"), (1, "Awake for 2 h more"), (60, "Awake for 1 h 59 min more"),
                      (3600, "Awake for 1 h more"), (3601, "Awake for 1 h more"), (3660, "Awake for 59 min more"), (7199, "Awake for 1 min more")])
    func status(after seconds: Double, text: String) {
        #expect(Session(.hours2, from: start).status(at: start + seconds) == text)
    }

    @Test func lowBattery() {
        #expect(Battery.isLow(percent: 20, onBattery: true))
        #expect(!Battery.isLow(percent: 21, onBattery: true))
        #expect(!Battery.isLow(percent: 5, onBattery: false))
    }
}
