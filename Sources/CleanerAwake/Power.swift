import AppKit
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

/// Locks the Mac when its lid closes. Watched only while sleep is switched off for the lid: a Mac that sleeps locks by itself.
final class LidWatch {
    private var port: IONotificationPortRef?
    private var notifier: io_object_t = 0
    private var screens: NSObjectProtocol?

    func start() {
        guard port == nil else { return }
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        defer { IOObjectRelease(root) }
        let callback: IOServiceInterestCallback = { _, _, type, argument in
            // kIOPMMessageClamshellStateChange, with kClamshellStateBit set for a closed lid. Swift does not see the macro.
            guard type == 0xE003_4100, UInt(bitPattern: argument) & 1 != 0 else { return }
            MainActor.assumeIsolated { LidWatch.lock() }   // the port is on the main queue
        }
        // A display that is unplugged while the lid is closed leaves the Mac closed and alone too.
        screens = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { LidWatch.lockIfClosed() }
        }
        IONotificationPortSetDispatchQueue(port, .main)
        IOServiceAddInterestNotification(port, root, kIOGeneralInterest, callback, nil, &notifier)
        self.port = port
        Self.lockIfClosed()
    }

    func stop() {
        guard let port else { return }
        if let screens { NotificationCenter.default.removeObserver(screens) }
        screens = nil
        IOObjectRelease(notifier)
        notifier = 0
        IONotificationPortDestroy(port)
        self.port = nil
    }

    private static func lockIfClosed() {
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        defer { IOObjectRelease(root) }
        if IORegistryEntryCreateCFProperty(root, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Bool == true { lock() }
    }

    private static func lock() {
        // With another display the Mac is in use while closed.
        var displays = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(8, &displays, &count)
        guard displays.prefix(Int(count)).allSatisfy({ CGDisplayIsBuiltin($0) != 0 }) else { return }
        // macOS has no public call that locks the screen. If this one goes away, nothing happens, and the README says to lock by hand.
        guard let login = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
              let symbol = dlsym(login, "SACLockScreenImmediate") else { return }
        _ = unsafeBitCast(symbol, to: (@convention(c) () -> Int32).self)()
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
