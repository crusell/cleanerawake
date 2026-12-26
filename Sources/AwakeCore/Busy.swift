import Foundation

/// What counts as the Mac being busy, and how long it must be quiet before it may sleep again.
public struct BusyRule: Equatable, Sendable {
    /// Traffic at or above this counts as busy: a download or a backup, not a chat or music.
    public static let networkBytesPerSecond = 100_000.0
    public static let cpuChoices = [5, 10, 20, 40]
    public static let quietChoices = [2, 5, 10, 30]

    /// Busy at or above this share of all cores together. One busy core of ten is 10 %.
    public var cpuPercent: Int
    public var quietMinutes: Int
    public var countsNetwork: Bool

    public init(cpuPercent: Int = 10, quietMinutes: Int = 5, countsNetwork: Bool = true) {
        self.cpuPercent = cpuPercent
        self.quietMinutes = quietMinutes
        self.countsNetwork = countsNetwork
    }

    public func isBusy(cpu: Double, network: Double) -> Bool {
        cpu >= Double(cpuPercent) || (countsNetwork && network >= Self.networkBytesPerSecond)
    }
}

/// Follows the samples of one session and tells when the Mac has been quiet long enough.
public struct BusyTracker: Sendable {
    public let rule: BusyRule
    public private(set) var quietSince: Date?
    private var cpu: Double?

    public init(rule: BusyRule) { self.rule = rule }

    /// True once every sample has been quiet for the rule's minutes.
    public mutating func add(cpu: Double, network: Double, at now: Date) -> Bool {
        self.cpu = cpu
        if rule.isBusy(cpu: cpu, network: network) {
            quietSince = nil
            return false
        }
        let since = quietSince ?? now
        quietSince = since
        return now.timeIntervalSince(since) >= Double(rule.quietMinutes * 60)
    }

    /// For the menu.
    public func status(at now: Date) -> String {
        guard let cpu else { return "Awake while the Mac is busy" }
        let load = "CPU \(Int(cpu.rounded())) %"
        guard let quietSince else { return "Awake, the Mac is busy: \(load)" }
        return "Awake, quiet for \(Int(now.timeIntervalSince(quietSince) / 60)) of \(rule.quietMinutes) min: \(load)"
    }
}
