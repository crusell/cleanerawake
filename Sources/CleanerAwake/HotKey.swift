import AppKit
import AwakeCore
import Carbon.HIToolbox

/// The one system-wide hot key, through Carbon. Needs no Accessibility access, and nothing runs until it is pressed.
final class HotKey {
    static let shared = HotKey()
    var action: () -> Void = {}
    private var ref: EventHotKeyRef?
    private var isInstalled = false

    /// nil releases it. False if another app or macOS has the keys already.
    @discardableResult
    func set(_ shortcut: Shortcut?) -> Bool {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        guard let shortcut else { return true }
        if !isInstalled {
            isInstalled = true
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetEventDispatcherTarget(), hotKeyHandler, 1, &spec, nil, nil)
        }
        // Without the option macOS never reports a clash, and both apps would act on the keys.
        let status = RegisterEventHotKey(UInt32(shortcut.keyCode), UInt32(shortcut.modifiers), EventHotKeyID(signature: 0x4341_574B, id: 1),
                                         GetEventDispatcherTarget(), OptionBits(kEventHotKeyExclusive), &ref)
        return status == noErr && ref != nil
    }
}

private nonisolated func hotKeyHandler(_: EventHandlerCallRef?, _: EventRef?, _: UnsafeMutableRawPointer?) -> OSStatus {
    MainActor.assumeIsolated { HotKey.shared.action() }   // Carbon delivers on the main thread
    return noErr
}

extension Shortcut {
    private static let flags: [(carbon: Int, appKit: NSEvent.ModifierFlags)] =
        [(control, .control), (option, .option), (shift, .shift), (command, .command)]

    var menuModifiers: NSEvent.ModifierFlags {
        Self.flags.reduce(into: []) { if modifiers & $1.carbon != 0 { $0.insert($1.appKit) } }
    }

    static func modifiers(_ pressed: NSEvent.ModifierFlags) -> Int {
        flags.reduce(0) { pressed.contains($1.appKit) ? $0 | $1.carbon : $0 }
    }
}
