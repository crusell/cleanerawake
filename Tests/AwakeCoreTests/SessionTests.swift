import AwakeCore
import Foundation
import Testing

@Suite struct SessionTests {
    let start = Date(timeIntervalSinceReferenceDate: 0)

    @Test func titles() {
        #expect(Preset.allCases.map(\.title) == ["Until Turned Off", "While the Mac Is Busy", "15 Minutes", "30 Minutes", "1 Hour", "2 Hours", "4 Hours", "8 Hours"])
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

    @Test func busyNeverEndsByTheClock() {
        #expect(Session(.whileBusy, from: start).end == nil)
    }

    @Test func busyRule() {
        let rule = BusyRule(cpuPercent: 10, quietMinutes: 5, countsNetwork: true)
        #expect(rule.isBusy(cpu: 10, network: 0) && !rule.isBusy(cpu: 9.9, network: 99_999))
        #expect(rule.isBusy(cpu: 0, network: 100_000))
        #expect(!BusyRule(countsNetwork: false).isBusy(cpu: 0, network: 5_000_000))
    }

    @Test func quietLongEnoughEndsIt() {
        var tracker = BusyTracker(rule: BusyRule(cpuPercent: 10, quietMinutes: 2))
        #expect(tracker.status(at: start) == "Awake while the Mac is busy")
        var done = tracker.add(cpu: 80, network: 0, at: start)
        #expect(!done && tracker.status(at: start) == "Awake, the Mac is busy: CPU 80 %")
        done = tracker.add(cpu: 3, network: 0, at: start + 30)
        done = tracker.add(cpu: 3, network: 0, at: start + 120) || done
        #expect(!done && tracker.status(at: start + 120) == "Awake, quiet for 1 of 2 min: CPU 3 %")
        // A burst starts the wait over.
        done = tracker.add(cpu: 50, network: 0, at: start + 140)
        done = tracker.add(cpu: 3, network: 0, at: start + 150) || done
        done = tracker.add(cpu: 3, network: 0, at: start + 269) || done
        #expect(!done)
        done = tracker.add(cpu: 3, network: 0, at: start + 270)
        #expect(done)
    }

    @Test func lowBattery() {
        #expect(Battery.isLow(percent: 20, onBattery: true))
        #expect(!Battery.isLow(percent: 21, onBattery: true))
        #expect(!Battery.isLow(percent: 5, onBattery: false))
    }
}
