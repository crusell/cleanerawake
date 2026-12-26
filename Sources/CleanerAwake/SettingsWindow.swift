import AppKit
import AwakeCore
import Carbon.HIToolbox

/// The shortcut and the schedule: what does not fit in a menu. Built when first shown.
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let settings: Settings
    private let onSchedule: () -> Void
    private lazy var window = make()
    /// Set while a shortcut is being recorded.
    private var monitor: Any?
    private let shortcutButton = NSButton(title: "", target: nil, action: nil)
    private let scheduleBox = NSButton(checkboxWithTitle: "Keep the Mac awake at set times", target: nil, action: nil)
    private let days = NSSegmentedControl()
    private let from = NSDatePicker()
    private let to = NSDatePicker()
    private let calendar = Calendar.current
    /// The weekdays in the order of the segments: the week as the user's region begins it.
    private var weekdays: [Int] { (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 } }

    /// `onSchedule` is called when the schedule has changed.
    init(settings: Settings, onSchedule: @escaping () -> Void) {
        self.settings = settings
        self.onSchedule = onSchedule
    }

    func show() {
        // First the window: making it sets up the controls that refresh fills.
        let window = window
        refresh()
        // A menu bar app is not in front when its menu is used, and macOS may turn a plain activate() down.
        // The window would then open behind the others.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func make() -> NSWindow {
        shortcutButton.target = self
        shortcutButton.action = #selector(record)
        shortcutButton.setAccessibilityLabel("Shortcut that turns CleanerAwake on and off")
        shortcutButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 150).isActive = true
        scheduleBox.target = self
        scheduleBox.action = #selector(changed)
        days.segmentCount = 7
        days.trackingMode = .selectAny
        days.target = self
        days.action = #selector(changed)
        for (i, day) in weekdays.enumerated() {
            days.setLabel(calendar.shortWeekdaySymbols[day - 1], forSegment: i)
            days.setToolTip(calendar.weekdaySymbols[day - 1], forSegment: i)
        }
        for (picker, label) in [(from, "From"), (to, "To")] {
            picker.datePickerStyle = .textFieldAndStepper
            picker.datePickerElements = .hourMinute
            picker.calendar = calendar
            picker.target = self
            picker.action = #selector(changed)
            picker.setAccessibilityLabel(label)
        }
        func label(_ text: String) -> NSTextField { NSTextField(labelWithString: text) }
        func note(_ text: String) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString: text)
            field.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
            field.textColor = .secondaryLabelColor
            field.preferredMaxLayoutWidth = 330
            return field
        }
        let grid = NSGridView(views: [
            [label("Shortcut:"), shortcutButton],
            [NSGridCell.emptyContentView, note("Turns CleanerAwake on and off from anywhere. Click, then press the keys, with two of ⌃, ⌥ and ⌘. Delete clears it, Esc cancels.")],
            [label("Schedule:"), scheduleBox],
            [NSGridCell.emptyContentView, days],
            [NSGridCell.emptyContentView, NSStackView(views: [from, label("to"), to])],
            [NSGridCell.emptyContentView, note("An end before the start is on the next day. Turn CleanerAwake off during those hours and it stays off until they begin again.")],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        grid.row(at: 2).topPadding = 14
        grid.translatesAutoresizingMaskIntoConstraints = false
        let content = NSView()
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20),
        ])
        let window = NSWindow(contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.title = "CleanerAwake Settings"
        window.contentView = content
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.layoutIfNeeded()
        window.center()
        return window
    }

    private func refresh() {
        shortcutButton.title = monitor != nil ? "Press keys…" : settings.shortcut?.display ?? "Record Shortcut"
        let schedule = settings.schedule
        scheduleBox.state = schedule.isOn ? .on : .off
        // Off, no day is marked: a control that is only disabled still draws its marked days in full colour.
        for (i, day) in weekdays.enumerated() { days.setSelected(schedule.isOn && schedule.weekdays.contains(day), forSegment: i) }
        from.dateValue = date(schedule.from)
        to.dateValue = date(schedule.to)
        for control in [days, from, to] as [NSControl] { control.isEnabled = schedule.isOn }
    }

    private func date(_ minutes: Int) -> Date {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
    }

    private func minutes(_ date: Date) -> Int {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        return (time.hour ?? 0) * 60 + (time.minute ?? 0)
    }

    @objc private func changed() {
        var schedule = settings.schedule
        // While it was off the days were not shown, so they are not read back either.
        if schedule.isOn { schedule.weekdays = Set(weekdays.enumerated().filter { days.isSelected(forSegment: $0.offset) }.map(\.element)) }
        schedule.isOn = scheduleBox.state == .on
        schedule.from = minutes(from.dateValue)
        schedule.to = minutes(to.dateValue)
        guard schedule != settings.schedule else { return }
        settings.schedule = schedule
        refresh()
        onSchedule()
    }

    // MARK: Shortcut

    @objc private func record() {
        guard monitor == nil else { return finish(settings.shortcut) }
        // Released meanwhile, so that its own keys can be pressed.
        HotKey.shared.set(nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.pressed(event)
            return nil
        }
        refresh()
    }

    private func pressed(_ event: NSEvent) {
        if let shortcut = Shortcut(keyCode: Int(event.keyCode), modifiers: Shortcut.modifiers(event.modifierFlags),
                                   characters: event.characters(byApplyingModifiers: []) ?? "") {
            return finish(shortcut)
        }
        switch Int(event.keyCode) {
        case kVK_Escape: finish(settings.shortcut)
        case kVK_Delete, kVK_ForwardDelete: finish(nil)
        default: NSSound.beep()   // too few modifiers
        }
    }

    /// Ends the recording with this shortcut. Keys that something else has are refused, and the old shortcut stays.
    private func finish(_ shortcut: Shortcut?) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if HotKey.shared.set(shortcut) {
            settings.shortcut = shortcut
        } else {
            NSSound.beep()
            HotKey.shared.set(settings.shortcut)
        }
        refresh()
    }

    // A recording that is left has the hot key released, so it ends with the old shortcut.
    func windowWillClose(_ notification: Notification) { cancelRecording() }
    func windowDidResignKey(_ notification: Notification) { cancelRecording() }

    private func cancelRecording() {
        if monitor != nil { finish(settings.shortcut) }
    }
}
