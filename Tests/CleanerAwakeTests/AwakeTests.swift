import AwakeCore
import Foundation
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
