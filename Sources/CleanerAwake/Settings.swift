import AwakeCore
import Foundation

/// What the user has chosen, saved in UserDefaults.
final class Settings {
    private let defaults: UserDefaults

    /// Used by a click on the icon; the last one picked in the menu.
    var preset: Preset { didSet { defaults.set(preset.rawValue, forKey: "Preset") } }
    var allowsDisplaySleep: Bool { didSet { defaults.set(allowsDisplaySleep, forKey: "AllowDisplaySleep") } }
    var stopsOnLowBattery: Bool { didSet { defaults.set(stopsOnLowBattery, forKey: "StopOnLowBattery") } }
    var startsAwake: Bool { didSet { defaults.set(startsAwake, forKey: "StartAwake") } }
    var keepsAwakeLidClosed: Bool { didSet { defaults.set(keepsAwakeLidClosed, forKey: "KeepAwakeLidClosed") } }
    /// True while CleanerAwake has switched sleep off for the lid. Saved, so that a run that ended badly is put right by the next.
    var sleepIsDisabled: Bool { didSet { defaults.set(sleepIsDisabled, forKey: "SleepDisabled") } }
    /// Turns CleanerAwake on and off from anywhere.
    var shortcut: Shortcut? { didSet { defaults.set(try? shortcut.map(JSONEncoder().encode), forKey: "Shortcut") } }
    var schedule: Schedule { didSet { defaults.set(try? JSONEncoder().encode(schedule), forKey: "Schedule") } }
    /// For While the Mac Is Busy.
    var busyRule: BusyRule {
        didSet {
            defaults.set(busyRule.cpuPercent, forKey: "BusyCPU")
            defaults.set(busyRule.quietMinutes, forKey: "BusyQuietMinutes")
            defaults.set(busyRule.countsNetwork, forKey: "BusyCountsNetwork")
        }
    }

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        // A value from a version with other presets falls back to the default.
        preset = Preset(rawValue: defaults.integer(forKey: "Preset")) ?? .indefinitely
        allowsDisplaySleep = defaults.bool(forKey: "AllowDisplaySleep")
        stopsOnLowBattery = defaults.bool(forKey: "StopOnLowBattery")
        startsAwake = defaults.bool(forKey: "StartAwake")
        keepsAwakeLidClosed = defaults.bool(forKey: "KeepAwakeLidClosed")
        sleepIsDisabled = defaults.bool(forKey: "SleepDisabled")
        func saved<T: Decodable>(_ key: String) -> T? {
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
        }
        shortcut = saved("Shortcut")
        schedule = saved("Schedule").flatMap { $0.isValid ? $0 : nil } ?? Schedule()
        var rule = BusyRule()
        if let cpu = defaults.object(forKey: "BusyCPU") as? Int, BusyRule.cpuChoices.contains(cpu) { rule.cpuPercent = cpu }
        if let quiet = defaults.object(forKey: "BusyQuietMinutes") as? Int, BusyRule.quietChoices.contains(quiet) { rule.quietMinutes = quiet }
        if let network = defaults.object(forKey: "BusyCountsNetwork") as? Bool { rule.countsNetwork = network }
        busyRule = rule
    }
}
