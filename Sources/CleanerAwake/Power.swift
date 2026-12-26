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
