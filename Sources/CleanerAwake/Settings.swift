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

    init(_ defaults: UserDefaults) {
        self.defaults = defaults
        // A value from a version with other presets falls back to the default.
        preset = Preset(rawValue: defaults.integer(forKey: "Preset")) ?? .indefinitely
        allowsDisplaySleep = defaults.bool(forKey: "AllowDisplaySleep")
        stopsOnLowBattery = defaults.bool(forKey: "StopOnLowBattery")
        startsAwake = defaults.bool(forKey: "StartAwake")
    }
}
