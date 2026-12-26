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

The menu:

- **Keep Awake**: until turned off, while the Mac is busy, or for 15 or 30 minutes, 1, 2, 4 or 8 hours. Picking one starts it, and a click on the cup uses the same one next time. The time counts by the clock, also while the lid is closed.
- **Busy Means**: the rule for *While the Mac Is Busy*, see below.
- **Allow Display to Sleep**: only the Mac stays awake; the screen may turn off and lock.
- **Turn Off at 20 % Battery**: stops when the battery is at 20 % or less and not charging. Not shown on a Mac without a battery.
- **Turn On at Launch** and **Launch at Login**.

Closing the lid or choosing Sleep still puts the Mac to sleep.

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

CleanerAwake holds one power assertion, as `caffeinate` does. Nothing is polled: a timer ends a timed session, and macOS reports battery changes. Only *While the Mac Is Busy* looks at the load, twice a minute, and only while it is on. Measured on an Apple M-series Mac, awake and idle: 0.0 % CPU, 14 MB of memory. The app is 4.4 MB, of which the update framework is most; the program itself is 190 KB.

## Left out on purpose

- A countdown in the menu bar: it would wake the app every minute. The menu shows the time left.
- Putting the Mac to sleep by force when a job is done: it sleeps by its own settings.
- Keyboard shortcut, schedules, rules per app, and keeping awake with the lid closed.

## Limits

- Not sandboxed, like its siblings that use the same update pipeline.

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
