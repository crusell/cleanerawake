import Foundation

/// How long the Mac is kept awake. The raw value is minutes; 0 is until turned off, -1 until the Mac is quiet (see `BusyRule`).
public enum Preset: Int, CaseIterable, Sendable {
    case indefinitely = 0, whileBusy = -1, minutes15 = 15, minutes30 = 30, hour1 = 60, hours2 = 120, hours4 = 240, hours8 = 480

    public var duration: TimeInterval? {
        switch self {
        case .indefinitely, .whileBusy: nil
        default: TimeInterval(rawValue * 60)
        }
    }

    public var title: String {
        switch self {
        case .indefinitely: "Until Turned Off"
        case .whileBusy: "While the Mac Is Busy"
        case .minutes15, .minutes30: "\(rawValue) Minutes"
        case .hour1: "1 Hour"
        default: "\(rawValue / 60) Hours"
        }
    }
}

/// One stretch of keeping the Mac awake. Counts by the clock, so time asleep (lid closed) counts too.
public struct Session: Sendable {
    /// nil for a session that the schedule began.
    public let preset: Preset?
    /// nil: no set time. Until turned off, or until the Mac is quiet.
    public let end: Date?

    public init(_ preset: Preset, from start: Date) {
        self.preset = preset
        end = preset.duration.map(start.addingTimeInterval)
    }

    /// A session that the schedule began, to the end of its window.
    public init(until end: Date) {
        preset = nil
        self.end = end
    }

    public func isOver(at now: Date) -> Bool { end.map { $0 <= now } ?? false }

    /// For the menu: "Awake until turned off", "Awake for 1 h 5 min more", "Awake by schedule for 2 h more".
    public func status(at now: Date) -> String {
        guard let end else { return "Awake until turned off" }
        // Rounded up, so a session that has just begun shows its full length and the last minute is not "0 min".
        let minutes = max(1, Int((end.timeIntervalSince(now) / 60).rounded(.up)))
        let (h, m) = (minutes / 60, minutes % 60)
        let left = h == 0 ? "\(m) min" : m == 0 ? "\(h) h" : "\(h) h \(m) min"
        return preset == nil ? "Awake by schedule for \(left) more" : "Awake for \(left) more"
    }
}

public enum Battery {
    public static let lowPercent = 20

    /// Low enough to stop keeping the Mac awake: on battery, at 20 % or less.
    public static func isLow(percent: Int, onBattery: Bool) -> Bool { onBattery && percent <= lowPercent }
}
