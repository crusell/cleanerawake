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
}
