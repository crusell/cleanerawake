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
        // A burst at 140 s starts the wait over.
        let samples: [(cpu: Double, at: Double, done: Bool)] = [
            (80, 0, false), (3, 30, false), (3, 120, false), (50, 140, false), (3, 150, false), (3, 269, false), (3, 270, true),
        ]
        for sample in samples {
            let done = tracker.add(cpu: sample.cpu, network: 0, at: start + sample.at)
            #expect(done == sample.done, "at \(sample.at) s")
            if sample.at == 0 { #expect(tracker.status(at: start) == "Awake, the Mac is busy: CPU 80 %") }
            if sample.at == 120 { #expect(tracker.status(at: start + 120) == "Awake, quiet for 1 of 2 min: CPU 3 %") }
        }
    }

    @Test func lowBattery() {
        #expect(Battery.isLow(percent: 20, onBattery: true))
        #expect(!Battery.isLow(percent: 21, onBattery: true))
        #expect(!Battery.isLow(percent: 5, onBattery: false))
    }

    // MARK: Schedule

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        return calendar
    }

    /// 2026-12-21 is a Monday.
    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    @Test func scheduleKnowsItsWindow() {
        var schedule = Schedule()
        #expect(schedule.end(ofWindowAt: date(21, 12), calendar: calendar) == nil)   // off
        schedule.isOn = true
        #expect(schedule.isValid && schedule.weekdays == [2, 3, 4, 5, 6] && schedule.from == 540 && schedule.to == 1020)
        #expect(schedule.end(ofWindowAt: date(21, 9), calendar: calendar) == date(21, 17))
        #expect(schedule.end(ofWindowAt: date(21, 16, 59), calendar: calendar) == date(21, 17))
        #expect(schedule.end(ofWindowAt: date(21, 17), calendar: calendar) == nil)
        #expect(schedule.end(ofWindowAt: date(21, 8, 59), calendar: calendar) == nil)
        #expect(schedule.end(ofWindowAt: date(26, 12), calendar: calendar) == nil)   // Saturday

        #expect(schedule.nextStart(after: date(21, 8), calendar: calendar) == date(21, 9))
        #expect(schedule.nextStart(after: date(21, 9), calendar: calendar) == date(22, 9))
        #expect(schedule.nextStart(after: date(25, 12), calendar: calendar) == date(28, 9))   // Friday to Monday
        schedule.weekdays = []
        #expect(schedule.nextStart(after: date(21, 8), calendar: calendar) == nil)
    }

    @Test func scheduleRunsPastMidnight() {
        var schedule = Schedule()
        schedule.isOn = true
        schedule.weekdays = [6]   // Friday
        (schedule.from, schedule.to) = (22 * 60, 6 * 60)
        #expect(schedule.end(ofWindowAt: date(25, 23), calendar: calendar) == date(26, 6))
        #expect(schedule.end(ofWindowAt: date(26, 5), calendar: calendar) == date(26, 6))    // Saturday morning, Friday's window
        #expect(schedule.end(ofWindowAt: date(25, 5), calendar: calendar) == nil)            // Friday morning: Thursday has none
        #expect(schedule.nextStart(after: date(26, 5), calendar: calendar) == date(32, 22))  // the Friday after

        // The same time twice is a whole day.
        (schedule.from, schedule.to) = (8 * 60, 8 * 60)
        #expect(schedule.end(ofWindowAt: date(25, 8), calendar: calendar) == date(26, 8))
    }

    @Test func scheduleKeepsTheClockWhenTheClocksChange() {
        // 2027-03-28: summer time begins in Stockholm, the day is 23 hours long.
        var schedule = Schedule()
        schedule.isOn = true
        schedule.weekdays = [1]
        let noon = calendar.date(from: DateComponents(year: 2027, month: 3, day: 28, hour: 12))!
        let five = calendar.date(from: DateComponents(year: 2027, month: 3, day: 28, hour: 17))!
        #expect(schedule.end(ofWindowAt: noon, calendar: calendar) == five)
    }

    @Test func scheduleRefusesOddValues() {
        var schedule = Schedule()
        schedule.to = 24 * 60
        #expect(!schedule.isValid)
        schedule = Schedule()
        schedule.weekdays = [0, 2]
        #expect(!schedule.isValid)
    }

    @Test func scheduledSessionSaysSo() {
        let session = Session(until: date(21, 17))
        #expect(session.preset == nil && !session.isOver(at: date(21, 12)) && session.isOver(at: date(21, 17)))
        #expect(session.status(at: date(21, 15)) == "Awake by schedule for 2 h more")
    }

    // MARK: Lid and shortcut

    @Test func sudoersRuleAllowsTwoCommandsOnly() {
        #expect(LidRule.sudoers(user: "anna.berg-2") == "anna.berg-2 ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1")
        // Nothing that a shell or sudoers would read as more than a name.
        for name in ["", "a b", "a'b", "a;b", "ALL", "%admin", "-x", "a\nb", "å"] {
            #expect(LidRule.sudoers(user: name) == nil, "\(name)")
        }
    }

    @Test func shortcutNeedsTwoModifiers() {
        let two = Shortcut.control | Shortcut.option
        #expect(Shortcut(keyCode: 0, modifiers: two, characters: "a")?.display == "⌃⌥A")
        #expect(Shortcut(keyCode: 0x31, modifiers: two | Shortcut.command, characters: " ")?.display == "⌃⌥⌘Space")
        #expect(Shortcut(keyCode: 0, modifiers: Shortcut.command, characters: "a") == nil)
        #expect(Shortcut(keyCode: 0, modifiers: Shortcut.command | Shortcut.shift, characters: "a") == nil)
        #expect(Shortcut(keyCode: 0x7A, modifiers: two, characters: "")?.key == "F1")
    }
}
