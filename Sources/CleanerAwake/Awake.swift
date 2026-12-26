import AppKit
import AwakeCore

/// Keeps the Mac awake for a session and ends it: on time, on a low battery or when told to.
final class Awake {
    private(set) var session: Session?
    /// Called when a session starts or ends.
    var onChange: () -> Void = {}
    private let settings: Settings
    private let assertion = Assertion()
    private let battery = BatteryWatch()
    private var timer: Timer?

    var isOn: Bool { session != nil }

    init(settings: Settings) {
        self.settings = settings
        battery.onLow = { [weak self] in self?.stop() }
        // Timers stand still while the Mac sleeps, so the end is looked at again on waking.
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke), name: NSWorkspace.didWakeNotification, object: nil)
    }

    func start(_ preset: Preset, now: Date = .now) {
        session = Session(preset, from: now)
        apply(now: now)
        onChange()
    }

    func stop() {
        guard isOn else { return }
        session = nil
        apply()
        onChange()
    }

    /// Brings the assertion, the timer and the battery watch in line with the session and the settings.
    func apply(now: Date = .now) {
        timer?.invalidate()
        timer = nil
        if let session, session.isOver(at: now) || !assertion.hold(display: !settings.allowsDisplaySleep) {
            return stop()
        }
        guard let session else {
            assertion.release()
            return battery.stop()
        }
        if settings.stopsOnLowBattery { battery.start() } else { battery.stop() }
        if let end = session.end {
            let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.stop() }
            }
            timer.tolerance = 1
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    @objc private func woke() { apply() }
}
