import AppKit
import AwakeCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let settings = Settings(.standard)
    private lazy var awake = Awake(settings: settings)
    private lazy var updater = Updater()
    // Built at the first right-click, to keep it out of the launch.
    private lazy var menu = makeMenu()

    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let toggleItem = NSMenuItem(title: "", action: #selector(toggle), keyEquivalent: "")
    private let displayItem = NSMenuItem(title: "Allow Display to Sleep", action: #selector(toggleDisplaySleep), keyEquivalent: "")
    private let batteryItem = NSMenuItem(title: "Turn Off at \(Battery.lowPercent) % Battery", action: #selector(toggleBattery), keyEquivalent: "")
    private let startItem = NSMenuItem(title: "Turn On at Launch", action: #selector(toggleStartsAwake), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let autoUpdateItem = NSMenuItem(title: "Check Automatically", action: #selector(toggleAutoUpdate), keyEquivalent: "")
    private var presetItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let button = statusItem.button {
            button.target = self
            button.action = #selector(clicked)
            // On mouse down, like a menu: no wait for the release.
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            button.toolTip = "Click to keep the Mac awake. Right-click for options."
        }
        awake.onChange = { [weak self] in self?.showState() }
        if settings.startsAwake { awake.start(settings.preset) } else { showState() }
        // The menu bar comes first.
        DispatchQueue.main.async { _ = self.updater }
    }

    private func showState() {
        let isOn = awake.isOn
        statusItem.button?.image = NSImage(systemSymbolName: isOn ? "cup.and.heat.waves.fill" : "cup.and.saucer",
                                           accessibilityDescription: isOn ? "CleanerAwake, on" : "CleanerAwake, off")
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        guard event?.type == .rightMouseDown || event?.modifierFlags.isDisjoint(with: [.control, .option]) == false else { return toggle() }
        // With a menu set, a left click would open it too. So it is set only while it is open.
        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func toggle() {
        if awake.isOn { awake.stop() } else { start(settings.preset) }
    }

    private func start(_ preset: Preset) {
        awake.start(preset)
        if !awake.isOn { NSSound.beep() }   // macOS refused the assertion
    }

    // MARK: Menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(statusLine)
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Keep Awake"))
        presetItems = Preset.allCases.map { preset in
            let item = NSMenuItem(title: preset.title, action: #selector(pick), keyEquivalent: "")
            item.representedObject = preset
            return item
        }
        presetItems.forEach(menu.addItem)
        menu.addItem(.separator())
        menu.addItem(displayItem)
        // Hidden on a Mac without a battery.
        if BatteryWatch.reading() != nil { menu.addItem(batteryItem) }
        menu.addItem(startItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        menu.addItem(autoUpdateItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "About CleanerAwake", action: #selector(showAbout), keyEquivalent: "")
        for item in menu.items where item.action != nil { item.target = self }
        menu.addItem(withTitle: "Quit CleanerAwake", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        statusLine.title = awake.session?.status(at: .now) ?? "Off: the Mac sleeps as usual"
        toggleItem.title = awake.isOn ? "Turn Off" : "Turn On"
        for item in presetItems {
            let preset = item.representedObject as? Preset
            // While off, the mark shows what a click on the icon starts.
            item.state = preset == (awake.session?.preset ?? settings.preset) ? .on : .off
        }
        displayItem.state = settings.allowsDisplaySleep ? .on : .off
        batteryItem.state = settings.stopsOnLowBattery ? .on : .off
        startItem.state = settings.startsAwake ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        autoUpdateItem.state = updater.automaticallyChecks ? .on : .off
    }

    @objc private func pick(_ item: NSMenuItem) {
        guard let preset = item.representedObject as? Preset else { return }
        settings.preset = preset
        start(preset)
    }

    @objc private func toggleDisplaySleep() {
        settings.allowsDisplaySleep.toggle()
        awake.apply()
    }

    @objc private func toggleBattery() {
        settings.stopsOnLowBattery.toggle()
        awake.apply()
    }

    @objc private func toggleStartsAwake() { settings.startsAwake.toggle() }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSSound.beep()
        }
    }

    @objc private func toggleAutoUpdate() { updater.automaticallyChecks.toggle() }

    @objc private func checkForUpdates() { updater.check() }

    @objc private func showAbout() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel()
    }
}
