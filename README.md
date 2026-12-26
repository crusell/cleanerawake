<p align="center"><img src="design/icon/logo@2x.png" width="160" alt="CleanerAwake icon"></p>

# CleanerAwake

**Keeps your Mac awake: click the cup in the menu bar.**
A small menu bar app for macOS 26 and later. Click again and the Mac sleeps as usual.

## Use

| Do | Result |
|---|---|
| Click the cup | On or off. A steaming cup means the Mac stays awake. |
| Right-click (or ⌃-click, ⌥-click) | The menu |
| Press it from the keyboard or with VoiceOver | The menu, with Turn On or Turn Off first |
| Press your shortcut | On or off, from anywhere |

The menu:

- **Keep Awake**: until turned off, while the Mac is busy, or for 15 or 30 minutes, 1, 2, 4 or 8 hours. Picking one starts it, and a click on the cup uses the same one next time. The time counts by the clock, also while the lid is closed.
- **Busy Means**: the rule for *While the Mac Is Busy*, see below.
- **Allow Display to Sleep**: only the Mac stays awake; the screen may turn off and lock.
- **Keep Awake With Lid Closed**: see below. Not shown on a Mac without a battery.
- **Turn Off at 20 % Battery**: stops when the battery is at 20 % or less and not charging. Not shown on a Mac without a battery.
- **Turn On at Launch** and **Launch at Login**.
- **Settings…**: the shortcut and the schedule.

Closing the lid or choosing Sleep still puts the Mac to sleep, unless *Keep Awake With Lid Closed* is on.

## Shortcut

In Settings, click the shortcut button and press the keys, with at least two of ⌃, ⌥ and ⌘. They then turn CleanerAwake on and off from anywhere. Delete clears the shortcut, Esc cancels. Keys that another app has are refused. There is no shortcut to begin with.

## Schedule

In Settings, choose weekdays and two times of day, such as Monday to Friday from 09:00 to 17:00. The Mac is then kept awake during those hours, while CleanerAwake is running.

- An end before the start is on the next day: 22:00 to 06:00 on Friday ends on Saturday morning.
- Turn CleanerAwake off during those hours and it stays off until they begin again.
- A session you started yourself is left alone. When it ends during those hours, CleanerAwake stays off until they begin again.
- A Mac that is asleep is not woken. The schedule begins when the Mac is next awake during the hours.

## With the lid closed

*Keep Awake With Lid Closed* keeps a MacBook working when you close it, also on battery and without a display connected. It counts only while CleanerAwake is on.

macOS lets only an administrator switch sleep off. So the first time, CleanerAwake asks for an administrator's password and adds one rule, in `/etc/sudoers.d/cleanerawake`. The rule lets your account run two commands without a password, and nothing else:

```
/usr/bin/pmset -a disablesleep 1
/usr/bin/pmset -a disablesleep 0
```

- While it is on, the Mac does not sleep at all: not for the lid, and not from the Apple menu.
- A closed Mac that is awake gets warm. Do not put it in a bag.
- A Mac that does not sleep does not lock by itself, so CleanerAwake locks it when you close the lid. With another display connected it does not, since the Mac is then in use while closed; it locks when that display is unplugged.
- Turning the option on also turns on *Turn Off at 20 % Battery*.
- Sleep is switched back on when CleanerAwake turns off or quits. If the app is stopped by force, it does so the next time it opens.
- Any app of yours can use the rule to switch sleep off and on. To remove it, turn the option off, then: `sudo rm /etc/sudoers.d/cleanerawake`. Without the rule the option turns itself off.

## While the Mac is busy

Start a long job, pick *While the Mac Is Busy* and leave. The Mac stays awake while it works and sleeps as usual when it is done. Made for:

- builds, renders, exports and model training that end at an unknown time
- large downloads, uploads and backups, which use little CPU
- a job started in the evening, with the Mac asleep by morning

The Mac is busy while either holds:

| | Choices | Default |
|---|---|---|
| CPU load of at least | 5, 10, 20 or 40 % of all cores together | 10 % |
| Downloads and uploads count | on or off; busy from 100 KB a second | on |

When it has been quiet for 2, 5, 10 or 30 minutes (default 5), CleanerAwake turns itself off. A burst of work starts the wait over. The menu shows the load and how long it has been quiet.

- One busy core of ten is 10 %. For a job that uses a single core on a Mac with many, pick 5 %.
- CleanerAwake turns off; it does not force sleep. The Mac then sleeps after the time set in System Settings.
- With *Allow Display to Sleep* on, the screen can turn off and lock while the job runs.
- Something that keeps the Mac busy for hours, such as indexing, keeps it awake too.

The only network connection is the update check against GitHub Releases. Updates are signed, and automatic checks can be turned off in the menu.

## Size and speed

CleanerAwake holds one power assertion, as `caffeinate` does. Nothing is polled: a timer ends a timed session, and macOS reports battery changes. Only *While the Mac Is Busy* looks at the load, twice a minute, and only while it is on. The shortcut and the schedule wait for a key press and for one timer. Measured on an Apple M-series Mac, awake and idle: 0.0 % CPU, 14 MB of memory. The app is 4.5 MB, of which the update framework is most; the program itself is 370 KB.

## Left out on purpose

- A countdown in the menu bar: it would wake the app every minute. The menu shows the time left.
- Putting the Mac to sleep by force when a job is done: it sleeps by its own settings.
- Several schedules, and waking the Mac for one.
- Rules per app.

## Limits

- Not sandboxed, like its siblings that use the same update pipeline.
- Keeping awake with the lid closed changes a system setting, and needs the rule above.

## Build from source

Requirements: macOS 26, Xcode 26 or later and a code-signing identity in your keychain.

```bash
scripts/bundle.sh && open build/CleanerAwake.app
```

| Command | Does |
|---|---|
| `scripts/bundle.sh` | Builds `build/CleanerAwake.app` |
| `swift test` | Runs the unit tests |
| `scripts/release.sh` | Builds a notarised release, see [Releasing](docs/RELEASING.md) |
| `swift design/icon/render.swift` | Redraws the icon and logo |

`bundle.sh` signs with the identity `Apple Development`. Set `CODESIGN_IDENTITY` to use another one, or `-` for ad hoc.

How it works is in [Architecture](docs/ARCHITECTURE.md).

## Siblings

- [CleanerSnap](https://github.com/crusell/cleanersnap): window snapping.
- [CleanerShot](https://github.com/crusell/cleanershot): screenshots and screen recording.
- [CleanerClipboard](https://github.com/crusell/cleanerclipboard): clipboard history.
- [CleanerEdit](https://github.com/crusell/cleaneredit): a text and Markdown editor.

## Licence

[MIT](LICENSE) © 2026 Cristoffer Crusell
