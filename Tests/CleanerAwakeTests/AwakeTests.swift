import AppKit
import AwakeCore
import IOKit.pwr_mgt
import Testing
@testable import CleanerAwake

@MainActor @Suite(.serialized) struct AwakeTests {
    /// Settings of its own, removed afterwards.
    private func withSettings(_ body: (Settings, UserDefaults) throws -> Void) rethrows {
        // A path keeps the file out of ~/Library/Preferences, where removing the domain would leave it.
        let path = FileManager.default.temporaryDirectory.appending(path: "cleanerawake-\(UUID())").path
        let defaults = UserDefaults(suiteName: path)!
        defer {
            defaults.removePersistentDomain(forName: path)
            try? FileManager.default.removeItem(atPath: path + ".plist")
        }
        try body(Settings(defaults), defaults)
    }

    /// The types of the assertions this process holds, as macOS reports them.
    private func heldTypes() -> [String] {
        var all: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&all) == kIOReturnSuccess,
              let byPid = all?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return [] }
        return (byPid[NSNumber(value: getpid())] ?? [])
            .filter { $0[kIOPMAssertionNameKey] as? String == Assertion.name }
            .compactMap { $0[kIOPMAssertionTypeKey] as? String }
    }

    @Test func settingsRoundTrip() {
        withSettings { settings, defaults in
            #expect(settings.preset == .indefinitely && !settings.allowsDisplaySleep && !settings.stopsOnLowBattery && !settings.startsAwake)
            settings.preset = .hours2
            settings.allowsDisplaySleep = true
            let again = Settings(defaults)
            #expect(again.preset == .hours2 && again.allowsDisplaySleep)
            defaults.set(7, forKey: "Preset")
            #expect(Settings(defaults).preset == .indefinitely)
        }
    }

    @Test func holdsAndReleasesTheAssertion() {
        withSettings { settings, _ in
            let awake = Awake(settings: settings)
            var changes = 0
            awake.onChange = { changes += 1 }
            #expect(heldTypes().isEmpty)

            awake.start(.indefinitely)
            #expect(awake.isOn && heldTypes() == [kIOPMAssertionTypePreventUserIdleDisplaySleep])

            settings.allowsDisplaySleep = true
            awake.apply()
            #expect(heldTypes() == [kIOPMAssertionTypePreventUserIdleSystemSleep])

            awake.stop()
            #expect(!awake.isOn && heldTypes().isEmpty && changes == 2)
        }
    }

    @Test func endsWhenTheTimeIsUp() {
        withSettings { settings, _ in
            let awake = Awake(settings: settings)
            let start = Date.now
            awake.start(.minutes15, now: start)
            #expect(awake.isOn)
            // As after waking from a sleep that outlasted the session.
            awake.apply(now: start + 15 * 60)
            #expect(!awake.isOn && heldTypes().isEmpty)
        }
    }

    @Test func busySessionEndsWhenQuiet() {
        withSettings { settings, defaults in
            settings.busyRule = BusyRule(cpuPercent: 20, quietMinutes: 2, countsNetwork: false)
            #expect(Settings(defaults).busyRule == settings.busyRule)
            let awake = Awake(settings: settings)
            let start = Date.now
            awake.start(.whileBusy, now: start)
            awake.sample(cpu: 90, network: 0, now: start + 30)
            awake.sample(cpu: 1, network: 9_000_000, now: start + 60)
            awake.sample(cpu: 1, network: 0, now: start + 179)
            #expect(awake.isOn && awake.status(at: start + 179) == "Awake, quiet for 1 of 2 min: CPU 1 %")
            awake.sample(cpu: 1, network: 0, now: start + 180)
            #expect(!awake.isOn && heldTypes().isEmpty && awake.status() == nil)
        }
    }

    @Test func shortcutAndScheduleRoundTrip() {
        withSettings { settings, defaults in
            #expect(settings.shortcut == nil && !settings.schedule.isOn && !settings.keepsAwakeLidClosed && !settings.sleepIsDisabled)
            settings.shortcut = Shortcut(keyCode: 0, modifiers: Shortcut.control | Shortcut.option, key: "A")
            settings.schedule.isOn = true
            settings.schedule.from = 7 * 60
            let again = Settings(defaults)
            #expect(again.shortcut?.display == "⌃⌥A" && again.schedule.isOn && again.schedule.from == 420)
            settings.shortcut = nil
            #expect(Settings(defaults).shortcut == nil)
            // A schedule that no version writes falls back to the default.
            defaults.set(Data(#"{"isOn":true,"weekdays":[9],"from":0,"to":0}"#.utf8), forKey: "Schedule")
            #expect(Settings(defaults).schedule == Schedule())
        }
    }

    @Test func followsTheSchedule() {
        withSettings { settings, _ in
            let calendar = Calendar.current
            let noon = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12))!   // a Monday
            let awake = Awake(settings: settings)
            awake.followSchedule(now: noon)
            #expect(!awake.isOn)   // no schedule

            settings.schedule.isOn = true
            awake.scheduleChanged(now: noon)
            #expect(awake.isOn && awake.session?.preset == nil && awake.status(at: noon) == "Awake by schedule for 5 h more")
            #expect(heldTypes() == [kIOPMAssertionTypePreventUserIdleDisplaySleep])

            // Turned off by hand, it stays off for the rest of the window, and comes back in the next.
            awake.stop(now: noon)
            awake.followSchedule(now: noon + 60)
            #expect(!awake.isOn && heldTypes().isEmpty)
            awake.followSchedule(now: noon + 24 * 3600)
            #expect(awake.isOn)

            // A set time of the user's own that ends inside the window keeps the schedule out of the rest of it.
            awake.start(.minutes15, now: noon)
            awake.apply(now: noon + 16 * 60)
            awake.followSchedule(now: noon + 17 * 60)
            #expect(!awake.isOn)

            // A session of the user's own is left alone, and outlives a change of the schedule.
            awake.start(.indefinitely, now: noon)
            settings.schedule.isOn = false
            awake.scheduleChanged(now: noon)
            #expect(awake.session?.preset == .indefinitely)
            awake.stop()

            // Without the schedule, the session it began ends.
            settings.schedule.isOn = true
            awake.scheduleChanged(now: noon)
            #expect(awake.isOn)
            // A change that leaves the end of the window alone leaves the session alone; another end moves it.
            var changes = 0
            awake.onChange = { changes += 1 }
            settings.schedule.from = 600
            awake.scheduleChanged(now: noon)
            #expect(awake.isOn && changes == 0)
            settings.schedule.to = 1080
            awake.scheduleChanged(now: noon)
            #expect(awake.session?.end == noon + 6 * 3600)
            settings.schedule.isOn = false
            awake.scheduleChanged(now: noon)
            #expect(!awake.isOn && heldTypes().isEmpty)
        }
    }

    @Test func settingsWindowShowsWhatIsSaved() throws {
        try withSettings { settings, _ in
            _ = NSApplication.shared
            settings.shortcut = Shortcut(keyCode: 0, modifiers: Shortcut.control | Shortcut.option, key: "A")
            settings.schedule.isOn = true
            let settingsWindow = SettingsWindow(settings: settings) {}
            settingsWindow.show()
            let window = try #require(NSApp.windows.first { $0.title == "CleanerAwake Settings" })
            defer { window.close() }
            let content = try #require(window.contentView)
            content.layoutSubtreeIfNeeded()
            #expect(content.fittingSize.width > 200 && content.fittingSize.height > 100)
            func all(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }
            let buttons = all(content).compactMap { $0 as? NSButton }
            #expect(buttons.contains { $0.title == "⌃⌥A" })
            #expect(buttons.contains { $0.title == "Keep the Mac awake at set times" && $0.state == .on })

            // Off, no weekday is marked, and the saved days come back when it is turned on again.
            let days = try #require(all(content).compactMap { $0 as? NSSegmentedControl }.first)
            let box = try #require(buttons.first { $0.title == "Keep the Mac awake at set times" })
            func marked() -> Int { (0..<7).count { days.isSelected(forSegment: $0) } }
            #expect(marked() == 5)
            box.performClick(nil)
            #expect(!settings.schedule.isOn && marked() == 0 && settings.schedule.weekdays == [2, 3, 4, 5, 6])
            box.performClick(nil)
            #expect(settings.schedule.isOn && marked() == 5 && settings.schedule.weekdays == [2, 3, 4, 5, 6])
        }
    }

    @Test func meterTellsAResetFromAWrap() {
        #expect(ActivityMeter.moved(from: 1_000, to: 5_000) == 4_000)
        #expect(ActivityMeter.moved(from: .max - 9, to: 90) == 100)       // wrapped
        #expect(ActivityMeter.moved(from: 3_000_000, to: 0) == 0)         // set back to zero
    }

    @Test func meterReadsTheLoad() throws {
        var meter = ActivityMeter()
        let first = meter.sample(network: true)
        #expect(first == nil)
        // Something to measure.
        var x = 0.0
        for i in 0..<20_000_000 { x += Double(i).squareRoot() }
        let second = meter.sample(network: true)
        let load = try #require(second)
        #expect(x > 0 && load.cpu > 0 && load.cpu <= 100 && load.network >= 0)
    }
}
