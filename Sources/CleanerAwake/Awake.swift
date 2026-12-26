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
    private var timer: Timer?
    // Only for a session that lasts while the Mac is busy.
    private var meter = ActivityMeter()
    private var tracker: BusyTracker?
    /// Fires when the schedule's next window begins.
    private var scheduleTimer: Timer?
    /// The end of the window that the user turned it off in. The schedule leaves the rest of that window alone.
    private var skipUntil: Date?

    /// Seconds between two looks at the load.
    static let sampleInterval = 30.0

    var isOn: Bool { session != nil }

    init(settings: Settings) {
        self.settings = settings
        battery.onLow = { [weak self] in self?.end() }
        // Timers stand still while the Mac sleeps, so the end is looked at again on waking.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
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

    /// The user's own off. Inside a window of the schedule, the rest of that window is then left alone.
    func stop(now: Date = .now) {
        guard isOn else { return }
        skipUntil = settings.schedule.end(ofWindowAt: now)
        end()
    }

    /// Off, whatever the reason.
    func end() {
        guard isOn else { return }
        session = nil
        apply()
        onChange()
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
            self.session = nil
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
            timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.end()
                    // A window that begins as this one ends.
                    self?.followSchedule()
                }
            }
            timer.tolerance = 1
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func keepAwakeLidClosed(_ on: Bool) {
        // pmset is run only on a change. If it fails, the next apply tries again.
        guard on != settings.sleepIsDisabled, LidSleep.set(disabled: on) else { return }
        settings.sleepIsDisabled = on
    }

    // MARK: Schedule

    /// Begins a session if a window of the schedule is running and nothing is on, and waits for the next window.
    func followSchedule(now: Date = .now) {
        scheduleTimer?.invalidate()
        scheduleTimer = nil
        let schedule = settings.schedule
        if !isOn, let end = schedule.end(ofWindowAt: now), skipUntil.map({ $0 <= now }) ?? true {
            begin(Session(until: end), now: now)
        }
        guard let next = schedule.nextStart(after: now) else { return }
        let timer = Timer(fire: next, interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.followSchedule() }
        }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        scheduleTimer = timer
    }

    /// After a change of the schedule: a session that it began ends, and it is followed anew.
    func scheduleChanged(now: Date = .now) {
        skipUntil = nil
        if let session, session.preset == nil { end() }
        followSchedule(now: now)
    }

    @objc private func woke() {
        // The time asleep says nothing about the load.
        tracker = nil
        apply()
        followSchedule()
    }
}
