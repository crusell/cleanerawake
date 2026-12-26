import Foundation

/// Keeps the Mac awake at set times: on the chosen weekdays, from one time of day to another.
public struct Schedule: Codable, Equatable, Sendable {
    public var isOn = false
    /// As Calendar counts them: 1 is Sunday.
    public var weekdays: Set<Int> = [2, 3, 4, 5, 6]
    /// Minutes after midnight. An end that is not after the start is on the next day.
    public var from = 9 * 60
    public var to = 17 * 60

    public init() {}

    /// False for a saved value that no version of the app writes.
    public var isValid: Bool {
        weekdays.isSubset(of: 1...7) && (0..<24 * 60).contains(from) && (0..<24 * 60).contains(to)
    }

    /// The window that begins on the day of `day`, if that is one of the weekdays.
    private func window(beginningOn day: Date, _ calendar: Calendar) -> DateInterval? {
        let midnight = calendar.startOfDay(for: day)
        // By the clock and not by minutes added, so that 09:00 stays 09:00 on a day when the clocks change.
        func time(_ minutes: Int, daysOn: Int) -> Date? {
            calendar.date(byAdding: .day, value: daysOn, to: midnight)
                .flatMap { calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: $0) }
        }
        guard weekdays.contains(calendar.component(.weekday, from: midnight)),
              let start = time(from, daysOn: 0), let end = time(to, daysOn: to > from ? 0 : 1), end > start else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// When the window that `now` is in ends. nil outside every window, and while the schedule is off.
    public func end(ofWindowAt now: Date, calendar: Calendar = .current) -> Date? {
        guard isOn else { return nil }
        // Today's window, or yesterday's if it runs past midnight.
        for daysBack in [0, 1] {
            if let day = calendar.date(byAdding: .day, value: -daysBack, to: now), let window = window(beginningOn: day, calendar),
               window.start <= now, now < window.end {
                return window.end
            }
        }
        return nil
    }

    /// When the next window begins, after `now`.
    public func nextStart(after now: Date, calendar: Calendar = .current) -> Date? {
        guard isOn else { return nil }
        for daysOn in 0...7 {
            if let day = calendar.date(byAdding: .day, value: daysOn, to: now), let window = window(beginningOn: day, calendar),
               window.start > now {
                return window.start
            }
        }
        return nil
    }
}

/// Keeping awake with the lid closed takes `pmset disablesleep`, which only root may run.
public enum LidRule {
    public static let pmset = "/usr/bin/pmset"
    public static func arguments(disabled: Bool) -> [String] { ["-a", "disablesleep", disabled ? "1" : "0"] }

    /// The sudoers line that lets `user` run those two commands, and nothing else, without a password.
    /// nil for a name that is not plainly a short user name: the line is written by a root shell.
    public static func sudoers(user: String) -> String? {
        // ALL is sudoers' word for everybody.
        guard !user.isEmpty, user.first != "-", user.uppercased() != "ALL",
              user.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || "_-.".contains($0)) }) else { return nil }
        let commands = [false, true].map { ([pmset] + arguments(disabled: $0)).joined(separator: " ") }
        return "\(user) ALL=(root) NOPASSWD: \(commands.joined(separator: ", "))"
    }
}
