<p align="center"><img src="design/icon/logo@2x.png" width="160" alt="CleanerAwake icon"></p>

# CleanerAwake

**Keeps your Mac awake: click the cup in the menu bar.**
A small menu bar app for macOS 26 and later. Click again and the Mac sleeps as usual.

## Use

| Do | Result |
|---|---|
| Click the cup | On or off. A steaming cup means the Mac stays awake. |
| Right-click (or ⌃-click, ⌥-click) | The menu |

The menu:

- **Keep Awake**: until turned off, or for 15 or 30 minutes, 1, 2, 4 or 8 hours. Picking one starts it, and a click on the cup uses the same one next time. The time counts by the clock, also while the lid is closed.
- **Allow Display to Sleep**: only the Mac stays awake; the screen may turn off and lock.
- **Turn Off at 20 % Battery**: stops when the battery is at 20 % or less and not charging. Not shown on a Mac without a battery.
- **Turn On at Launch** and **Launch at Login**.

Closing the lid or choosing Sleep still puts the Mac to sleep.

The only network connection is the update check against GitHub Releases. Updates are signed, and automatic checks can be turned off in the menu.

## Size and speed

CleanerAwake holds one power assertion, as `caffeinate` does. Nothing is polled: a timer ends a timed session, and macOS reports battery changes. Measured on an Apple M-series Mac, awake and idle: 0.0 % CPU, 14 MB of memory. The app is 4.4 MB, of which the update framework is most; the program itself is 190 KB.

## Left out on purpose

- A countdown in the menu bar: it would wake the app every minute. The menu shows the time left.
- Keyboard shortcut, schedules, rules per app, and keeping awake with the lid closed.

## Limits

- Not sandboxed, like its siblings that use the same update pipeline.
- With VoiceOver the cup can be pressed, but its menu cannot be opened.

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

`AwakeCore` holds the decisions (presets, when a session ends, the menu text, the battery rule) and is tested on its own. `CleanerAwake` is the shell: the power assertion, the timer, the menu and Sparkle.

## Siblings

- [CleanerSnap](https://github.com/crusell/cleanersnap): window snapping.
- [CleanerShot](https://github.com/crusell/cleanershot): screenshots and screen recording.
- [CleanerClipboard](https://github.com/crusell/cleanerclipboard): clipboard history.
- [CleanerEdit](https://github.com/crusell/cleaneredit): a text and Markdown editor.

## Licence

[MIT](LICENSE) © 2026 Cristoffer Crusell
