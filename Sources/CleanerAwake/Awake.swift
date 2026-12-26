import AppKit
import AwakeCore

/// Keeps the Mac awake for a session and ends it: on time, when the Mac is quiet, on a low battery or when told to.
/// With a schedule it also begins sessions by itself.
final class Awake {
    private(set) var session: Session?
    /// Called when a session starts or ends.
    var onChange: () -> Void = {}
    private let settings: Settings
    private let assertion = Assertion()
    private let battery = BatteryWatch()
    private let lid = LidWatch()
    private var timer: Timer?
    // Only for a session that lasts while the Mac is busy.
    private var meter = ActivityMeter()
    private var tracker: BusyTracker?
    /// Fires when the schedule's next window begins.
    private var scheduleTimer: Timer?
    /// The end of the window that the user turned it off in. The schedule leaves that window alone.
    private var skipUntil: Date?

    /// Seconds between two looks at the load.
    static let sampleInterval = 30.0

    var isOn: Bool { session != nil }

    init(settings: Settings) {
        self.settings = settings
        battery.onLow = { [weak self] in self?.end() }
        // Timers stand still while the Mac sleeps, so the end is looked at again on waking.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
        // The schedule goes by the clock on the wall, and so its timers are set again when that clock moves.
        for name in [Notification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(clockChanged), name: name, object: nil)
        }
        // Sleep left switched off by a run that ended badly.
        keepAwakeLidClosed(false)
    }

    func start(_ preset: Preset, now: Date = .now) {
        begin(Session(preset, from: now), now: now)
    }

    private func begin(_ session: Session, now: Date) {
        self.session = session
        tracker = nil
        apply(now: now)
        onChange()
    }

    /// The user's own off. Inside a window of the schedule, the schedule then leaves the rest of that window alone.
    func stop(now: Date = .now) {
        guard isOn else { return }
        skipUntil = settings.schedule.end(ofWindowAt: now)
        end(now: now)
    }

    /// Off, whatever the reason.
    func end(now: Date = .now) {
        guard isOn else { return }
        forgetSession(now: now)
        apply(now: now)
        onChange()
    }

    /// A session of the user's own that ends inside a window of the schedule keeps the schedule out of the rest of it, as their own off does.
    private func forgetSession(now: Date) {
        if session?.preset != nil { skipUntil = settings.schedule.end(ofWindowAt: now) }
        session = nil
    }

    /// For the menu. nil while off.
    func status(at now: Date = .now) -> String? { tracker?.status(at: now) ?? session?.status(at: now) }

    /// One look at the load. Ends the session when the Mac has been quiet long enough.
    func sample(cpu: Double, network: Double, now: Date = .now) {
        if tracker?.add(cpu: cpu, network: network, at: now) == true { end() }
    }

    /// Brings the assertion, the timer, the battery watch and the lid in line with the session and the settings.
    func apply(now: Date = .now) {
        timer?.invalidate()
        timer = nil
        if let session, session.isOver(at: now) || (settings.stopsOnLowBattery && BatteryWatch.isLow)
            || !assertion.hold(display: !settings.allowsDisplaySleep) {
            forgetSession(now: now)
            onChange()
        }
        guard let session else {
            tracker = nil
            assertion.release()
            keepAwakeLidClosed(false)
            return battery.stop()
        }
        keepAwakeLidClosed(settings.keepsAwakeLidClosed)
        if settings.stopsOnLowBattery { battery.start() } else { battery.stop() }

        let timer: Timer
        if session.preset == .whileBusy {
            let rule = settings.busyRule
            // The wait for quiet starts over only when the rule changes, and after waking.
            if tracker?.rule != rule {
                tracker = BusyTracker(rule: rule)
                meter = ActivityMeter()
                _ = meter.sample(network: rule.countsNetwork)
            }
            timer = Timer(timeInterval: Self.sampleInterval, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, let load = self.meter.sample(network: rule.countsNetwork) else { return }
                    self.sample(cpu: load.cpu, network: load.network)
                }
            }
            timer.tolerance = 5
        } else {
            tracker = nil
            guard let end = session.end else { return }
            timer = Self.once(at: end) { [weak self] in
                self?.end()
                // A window that begins as this one ends.
                self?.followSchedule()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// A timer that fires once, at `date`. Not yet on a run loop.
    private static func once(at date: Date, _ fire: @escaping @MainActor @Sendable () -> Void) -> Timer {
        let timer = Timer(fire: date, interval: 0, repeats: false) { _ in MainActor.assumeIsolated(fire) }
        timer.tolerance = 1
        return timer
    }

    private func keepAwakeLidClosed(_ on: Bool) {
        // pmset is run only on a change. If switching sleep back on fails, the next apply tries again.
        if on != settings.sleepIsDisabled {
            if LidSleep.set(disabled: on) {
                settings.sleepIsDisabled = on
            } else if on {
                // The rule is gone. The menu must not say that a closed Mac stays awake.
                settings.keepsAwakeLidClosed = false
            }
        }
        // A closed Mac that does not sleep does not lock by itself. Watched for as long as sleep is off, also when switching it back on failed.
        if settings.sleepIsDisabled { lid.start() } else { lid.stop() }
    }

    // MARK: Schedule

    /// Begins a session if a window of the schedule is running and nothing is on, and waits for the next window.
    func followSchedule(now: Date = .now) {
        scheduleTimer?.invalidate()
        scheduleTimer = nil
        let schedule = settings.schedule
        // Not the window that the user turned it off in.
        if !isOn, let end = schedule.end(ofWindowAt: now), end != skipUntil {
            begin(Session(until: end), now: now)
        }
        guard let next = schedule.nextStart(after: now) else { return }
        let timer = Self.once(at: next) { [weak self] in self?.followSchedule() }
        RunLoop.main.add(timer, forMode: .common)
        scheduleTimer = timer
    }

    /// After a change of the schedule: a session that it began follows the window as it is now.
    /// A change that leaves the window's end alone leaves the session alone too.
    func scheduleChanged(now: Date = .now) {
        let schedule = settings.schedule
        if !schedule.isOn { skipUntil = nil }
        if let session, session.preset == nil, session.end != schedule.end(ofWindowAt: now) { end(now: now) }
        followSchedule(now: now)
    }

    @objc private func woke() {
        // The time asleep says nothing about the load.
        tracker = nil
        clockChanged()
    }

    @objc private func clockChanged() {
        apply()
        scheduleChanged()
    }
}
