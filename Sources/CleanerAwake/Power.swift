import AwakeCore
import Foundation
import IOKit.ps
import IOKit.pwr_mgt

/// The power assertion that keeps the Mac from idle sleep. The same mechanism as `caffeinate`: nothing runs while it is held.
final class Assertion {
    static let name = "CleanerAwake is keeping the Mac awake"
    private var id = IOPMAssertionID(kIOPMNullAssertionID)
    private var keepsDisplay = false

    var isHeld: Bool { id != kIOPMNullAssertionID }

    /// Replaces an assertion of the other kind. With `display` the screen stays on too, and the screen saver and lock stay away.
    func hold(display: Bool) -> Bool {
        if isHeld, keepsDisplay == display { return true }
        release()
        keepsDisplay = display
        let type = display ? kIOPMAssertionTypePreventUserIdleDisplaySleep : kIOPMAssertionTypePreventUserIdleSystemSleep
        let status = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), Self.name as CFString, &id)
        if status != kIOReturnSuccess { id = IOPMAssertionID(kIOPMNullAssertionID) }
        return isHeld
    }

    func release() {
        guard isHeld else { return }
        IOPMAssertionRelease(id)
        id = IOPMAssertionID(kIOPMNullAssertionID)
    }
}

/// Keeps the Mac awake with the lid closed, by switching sleep off altogether. Only root may do that,
/// so a sudoers rule, set up once with an administrator's password, allows these two commands and nothing else.
enum LidSleep {
    private static let rulePath = "/etc/sudoers.d/cleanerawake"

    /// True once the rule is there, as sudo sees it.
    static var isSetUp: Bool { sudo(["-l"] + LidRule.command(disabled: true)) }

    static func set(disabled: Bool) -> Bool { sudo(LidRule.command(disabled: disabled)) }

    /// Asks for an administrator's password and writes the rule. False if the user says no.
    static func setUp() -> Bool {
        guard let rule = LidRule.sudoers(user: NSUserName()) else { return false }
        // visudo checks the line before it counts: a broken file there would break sudo.
        // sudo passes over a name with a dot in it, so the half-made file does nothing.
        let shell = "echo '\(rule)' > \(rulePath).tmp && chmod 440 \(rulePath).tmp && /usr/sbin/visudo -cf \(rulePath).tmp && mv \(rulePath).tmp \(rulePath)"
        var error: NSDictionary?
        NSAppleScript(source: "do shell script \"\(shell)\" with administrator privileges")?.executeAndReturnError(&error)
        return error == nil && isSetUp
    }

    /// Never asks for a password: without the rule it fails at once.
    private static func sudo(_ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        process.arguments = ["-n"] + arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        // Not waitUntilExit: it runs the run loop, and a timer that fired there would change the session half-way through apply.
        let done = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in done.signal() }
        guard (try? process.run()) != nil else { return false }
        done.wait()
        return process.terminationStatus == 0
    }
}

/// Tells when the battery gets low. macOS calls on a change of charge or power source; nothing is polled.
final class BatteryWatch {
    var onLow: () -> Void = {}
    private var source: CFRunLoopSource?

    /// nil on a Mac without a battery.
    static func reading() -> (percent: Int, onBattery: Bool)? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        for source in IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef] {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return (now * 100 / max, d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue)
        }
        return nil
    }

    func start() {
        guard source == nil else { return }
        let callback: IOPowerSourceCallbackType = { context in
            guard let context else { return }
            // The source is on the main run loop.
            MainActor.assumeIsolated { Unmanaged<BatteryWatch>.fromOpaque(context).takeUnretainedValue().changed() }
        }
        source = IOPSNotificationCreateRunLoopSource(callback, Unmanaged.passUnretained(self).toOpaque())?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
    }

    func stop() {
        guard let source else { return }
        CFRunLoopSourceInvalidate(source)
        self.source = nil
    }

    static var isLow: Bool { reading().map { Battery.isLow(percent: $0.percent, onBattery: $0.onBattery) } ?? false }

    private func changed() {
        if Self.isLow { onLow() }
    }
}
