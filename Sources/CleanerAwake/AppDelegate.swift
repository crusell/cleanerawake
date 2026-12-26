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
    private lazy var settingsWindow = SettingsWindow(settings: settings) { [weak self] in self?.awake.scheduleChanged() }

    private let statusLine = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let toggleItem = NSMenuItem(title: "", action: #selector(toggle), keyEquivalent: "")
    private let displayItem = NSMenuItem(title: "Allow Display to Sleep", action: #selector(toggleDisplaySleep), keyEquivalent: "")
    private let lidItem = NSMenuItem(title: "Keep Awake With Lid Closed", action: #selector(toggleLid), keyEquivalent: "")
    private let batteryItem = NSMenuItem(title: "Turn Off at \(Battery.lowPercent) % Battery", action: #selector(toggleBattery), keyEquivalent: "")
    private let startItem = NSMenuItem(title: "Turn On at Launch", action: #selector(toggleStartsAwake), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
    private let autoUpdateItem = NSMenuItem(title: "Check Automatically", action: #selector(toggleAutoUpdate), keyEquivalent: "")
    private let networkItem = NSMenuItem(title: "Downloads and Uploads Count", action: #selector(toggleNetwork), keyEquivalent: "")
    private var presetItems: [NSMenuItem] = []
    private var cpuItems: [NSMenuItem] = []
    private var quietItems: [NSMenuItem] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let button = statusItem.button {
            button.target = self
            // Reached from the keyboard and VoiceOver, which have no other way to the menu; its first item toggles.
            button.action = #selector(showMenu)
            button.toolTip = "Click to keep the Mac awake. Right-click for options."
        }
        // Mouse clicks are taken here, on mouse down, before the button sees them. The button would wait for the
        // mouse to come up, the menu swallows that, and the next click on the icon would be lost.
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            // Command is left alone: it drags the icon along the menu bar.
            guard let self, event.window == statusItem.button?.window, !event.modifierFlags.contains(.command) else { return event }
            if event.type == .rightMouseDown || !event.modifierFlags.isDisjoint(with: [.control, .option]) { showMenu() } else { toggle() }
            return nil
        }
        awake.onChange = { [weak self] in self?.showState() }
        if settings.startsAwake { awake.start(settings.preset) } else { showState() }
        awake.followSchedule()
        HotKey.shared.action = { [weak self] in self?.toggle() }
        HotKey.shared.set(settings.shortcut)
        // The menu bar comes first.
        DispatchQueue.main.async { _ = self.updater }
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Sleep must not stay switched off for the lid.
        awake.end()
    }

    private func showState() {
        let isOn = awake.isOn
        statusItem.button?.image = NSImage(systemSymbolName: isOn ? "cup.and.heat.waves.fill" : "cup.and.saucer",
                                           accessibilityDescription: isOn ? "CleanerAwake, on" : "CleanerAwake, off")
    }

    @objc private func showMenu() {
        guard let button = statusItem.button else { return }
        // Shown by hand and not set on the status item: with a menu set, a left click would open it too.
        button.highlight(true)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
        button.highlight(false)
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
        presetItems = choices(Preset.allCases.map(\.rawValue), in: menu, #selector(pick)) { Preset(rawValue: $0)?.title ?? "" }
        menu.addItem(withTitle: "Busy Means", action: nil, keyEquivalent: "").submenu = makeBusyMenu()
        menu.addItem(.separator())
        menu.addItem(displayItem)
        // Hidden on a Mac without a battery, which has no lid either.
        if BatteryWatch.reading() != nil {
            menu.addItem(lidItem)
            menu.addItem(batteryItem)
        }
        menu.addItem(startItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Check for Updates…", action: #selector(checkForUpdates), keyEquivalent: "")
        menu.addItem(autoUpdateItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "About CleanerAwake", action: #selector(showAbout), keyEquivalent: "")
        // Not the item with the submenu: its action is AppKit's own.
        for item in menu.items where item.action != nil && !item.hasSubmenu { item.target = self }
        menu.addItem(withTitle: "Quit CleanerAwake", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    /// The rule for While the Mac Is Busy.
    private func makeBusyMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(.sectionHeader(title: "CPU Load of at Least"))
        cpuItems = choices(BusyRule.cpuChoices, in: menu, #selector(pickCPU)) { "\($0) %" }
        networkItem.target = self
        menu.addItem(networkItem)
        menu.addItem(.sectionHeader(title: "Turn Off When Quiet For"))
        quietItems = choices(BusyRule.quietChoices, in: menu, #selector(pickQuiet)) { "\($0) Minutes" }
        return menu
    }

    /// Adds one item per value, which it carries as its tag. One of them gets the check mark.
    private func choices(_ values: [Int], in menu: NSMenu, _ action: Selector, title: (Int) -> String) -> [NSMenuItem] {
        values.map { value in
            let item = NSMenuItem(title: title(value), action: action, keyEquivalent: "")
            item.tag = value
            item.target = self
            menu.addItem(item)
            return item
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        statusLine.title = awake.status() ?? "Off: the Mac sleeps as usual"
        let rule = settings.busyRule
        for item in cpuItems { item.state = item.tag == rule.cpuPercent ? .on : .off }
        for item in quietItems { item.state = item.tag == rule.quietMinutes ? .on : .off }
        networkItem.state = rule.countsNetwork ? .on : .off
        toggleItem.title = awake.isOn ? "Turn Off" : "Turn On"
        toggleItem.keyEquivalent = settings.shortcut?.menuKey ?? ""
        toggleItem.keyEquivalentModifierMask = settings.shortcut?.menuModifiers ?? []
        // While off, the mark shows what a click on the icon starts. A session that the schedule began has none.
        let preset = awake.isOn ? awake.session?.preset : settings.preset
        for item in presetItems { item.state = item.tag == preset?.rawValue ? .on : .off }
        lidItem.state = settings.keepsAwakeLidClosed ? .on : .off
        displayItem.state = settings.allowsDisplaySleep ? .on : .off
        batteryItem.state = settings.stopsOnLowBattery ? .on : .off
        startItem.state = settings.startsAwake ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        autoUpdateItem.state = updater.automaticallyChecks ? .on : .off
    }

    @objc private func pick(_ item: NSMenuItem) {
        guard let preset = Preset(rawValue: item.tag) else { return }
        settings.preset = preset
        start(preset)
    }

    @objc private func pickCPU(_ item: NSMenuItem) {
        settings.busyRule.cpuPercent = item.tag
        awake.apply()
    }

    @objc private func pickQuiet(_ item: NSMenuItem) {
        settings.busyRule.quietMinutes = item.tag
        awake.apply()
    }

    @objc private func toggleNetwork() {
        settings.busyRule.countsNetwork.toggle()
        awake.apply()
    }

    @objc private func toggleDisplaySleep() {
        settings.allowsDisplaySleep.toggle()
        awake.apply()
    }

    @objc private func toggleBattery() {
        settings.stopsOnLowBattery.toggle()
        awake.apply()
    }

    @objc private func toggleLid() {
        if !settings.keepsAwakeLidClosed {
            guard LidSleep.isSetUp || setUpLid() else { return }
            // A closed Mac that is awake should not run its battery flat.
            settings.stopsOnLowBattery = true
        }
        settings.keepsAwakeLidClosed.toggle()
        awake.apply()
    }

    /// Says what the setup does before macOS asks for the password. False if the user says no.
    private func setUpLid() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Set up keeping awake with the lid closed?"
        alert.informativeText = """
            macOS lets only an administrator switch sleep off. CleanerAwake asks for an administrator's password once \
            and adds a rule that lets your account switch sleep off and on without a password. \
            It allows nothing else, and any app of yours can use it.

            A closed Mac that is awake gets warm. Do not put it in a bag. \
            CleanerAwake locks it when you close the lid, unless another display is connected.
            """
        alert.addButton(withTitle: "Set Up")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn && LidSleep.setUp()
    }

    @objc private func showSettings() { settingsWindow.show() }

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
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel()
    }
}
