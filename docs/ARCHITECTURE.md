# Architecture

`AwakeCore` makes the decisions and is tested without a Mac to keep awake. `CleanerAwake` is a thin shell around it.

## Staying awake

- One IOKit power assertion, the mechanism `caffeinate` uses: `PreventUserIdleDisplaySleep`, or `PreventUserIdleSystemSleep` with *Allow Display to Sleep*. macOS releases it if the app quits or crashes.
- It stops idle sleep only. Closing the lid and Apple menu › Sleep work as usual.
- `Awake.apply()` is the one place that brings the assertion, the timer and the battery watch in line with the session and the settings. It runs after every change and after waking.

## Sessions

- A `Preset` is minutes, 0 for until turned off, or -1 for while the Mac is busy. A `Session` is a preset and the moment it ends, if any.
- A timed session ends by one timer. Timers stand still while the Mac sleeps, so the end is checked again on waking: time asleep counts.
- The menu text is worked out when the menu opens. Nothing ticks in the menu bar.

## While the Mac is busy

- `ActivityMeter` reads two sets of counters every 30 seconds: CPU ticks of all cores (`host_statistics`) and bytes per network interface (`getifaddrs`). The load is the difference between two readings. The counters are 32 bits wide, so differences are taken wrapping.
- `BusyRule` says what busy is: CPU at or above a share of all cores, or network traffic at or above 100 KB a second. `BusyTracker` remembers since when every sample has been quiet, and ends the session after the chosen minutes.
- Loopback is left out. Traffic through a VPN is counted twice, which only makes busy look busier.
- The tracker starts over when the rule changes and after waking: time asleep says nothing about the load.
- Sampling runs only during such a session. Otherwise the app has no repeating timer.

## Battery

- With *Turn Off at 20 % Battery*, macOS calls on a change of charge or power source (`IOPSNotificationCreateRunLoopSource`), only during a session. On battery at 20 % or less, the session ends.

## Menu bar

- The status item has no menu of its own, or a click would open it. An event monitor takes the mouse down before the button does: a click toggles; a right-click, ⌃-click or ⌥-click pops the menu up under the icon. The button itself would wait for a mouse up that the menu swallows, and lose the next click. Its action, reached from the keyboard and VoiceOver, opens the menu.
- The menu is built at the first right-click and Sparkle is started after launch, to keep both out of the launch.

## Updates

- Sparkle 2 checks `appcast.xml` on the latest GitHub release and verifies the EdDSA signature. See [Releasing](RELEASING.md).
