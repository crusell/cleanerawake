import AppKit
import AwakeCore

/// Keeps the Mac awake for a session and ends it: on time, when the Mac is quiet, on a low battery or when told to.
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

    /// Seconds between two looks at the load.
    static let sampleInterval = 30.0

    var isOn: Bool { session != nil }

    init(settings: Settings) {
        self.settings = settings
        battery.onLow = { [weak self] in self?.stop() }
        // Timers stand still while the Mac sleeps, so the end is looked at again on waking.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
    }

    func start(_ preset: Preset, now: Date = .now) {
        session = Session(preset, from: now)
        tracker = nil
        apply(now: now)
        onChange()
    }

    func stop() {
        guard isOn else { return }
        session = nil
        apply()
        onChange()
    }

    /// For the menu. nil while off.
    func status(at now: Date = .now) -> String? { tracker?.status(at: now) ?? session?.status(at: now) }

    /// One look at the load. Ends the session when the Mac has been quiet long enough.
    func sample(cpu: Double, network: Double, now: Date = .now) {
        if tracker?.add(cpu: cpu, network: network, at: now) == true { stop() }
    }

    /// Brings the assertion, the timer and the battery watch in line with the session and the settings.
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
            return battery.stop()
        }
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
                MainActor.assumeIsolated { self?.stop() }
            }
            timer.tolerance = 1
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func woke() {
        // The time asleep says nothing about the load.
        tracker = nil
        apply()
    }
}
