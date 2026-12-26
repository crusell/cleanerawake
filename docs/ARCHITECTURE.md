# Architecture

`AwakeCore` makes the decisions and is tested without a Mac to keep awake. `CleanerAwake` is a thin shell around it.

## Staying awake

- One IOKit power assertion, the mechanism `caffeinate` uses: `PreventUserIdleDisplaySleep`, or `PreventUserIdleSystemSleep` with *Allow Display to Sleep*. macOS releases it if the app quits or crashes.
- It stops idle sleep only. Closing the lid and Apple menu › Sleep work as usual, unless the lid option is on.
- `Awake.apply()` is the one place that brings the assertion, the timer, the battery watch and the lid in line with the session and the settings. It runs after every change and after waking.

## Sessions

- A `Preset` is minutes, 0 for until turned off, or -1 for while the Mac is busy. A `Session` is a preset and the moment it ends, if any. A session that the schedule began has no preset.
- A timed session ends by one timer. Timers stand still while the Mac sleeps, so the end is checked again on waking: time asleep counts.
- The menu text is worked out when the menu opens. Nothing ticks in the menu bar.

## While the Mac is busy

- `ActivityMeter` reads two sets of counters every 30 seconds: CPU ticks of all cores (`host_statistics`) and bytes per network interface (`getifaddrs`). The load is the difference between two readings. The counters are 32 bits wide, so differences are taken wrapping.
- `BusyRule` says what busy is: CPU at or above a share of all cores, or network traffic at or above 100 KB a second. `BusyTracker` remembers since when every sample has been quiet, and ends the session after the chosen minutes.
- Loopback is left out. Traffic through a VPN is counted twice, which only makes busy look busier.
- The tracker starts over when the rule changes and after waking: time asleep says nothing about the load.
- Sampling runs only during such a session. Otherwise the app has no repeating timer.

## Schedule

- A `Schedule` is weekdays and two times of day. It answers two questions: when the window that now is in ends, and when the next one begins. Times are set by the clock, so they hold on days when the clocks change.
- `Awake.followSchedule()` begins a session if a window is running and nothing is on, and sets one timer for the next start. It runs at launch, after waking, after a change of the schedule, of the time zone or of the clock, and when a session ends on time.
- `stop()` is the user's own off, and remembers the end of the window it happened in; the schedule leaves the rest of that window alone. `end()` is every other off. A session of the user's own that ends inside a window is remembered the same way.
- After a change of the schedule, a session that it began is replaced only if the end of its window moved.

## Shortcut

- One Carbon hot key (`RegisterEventHotKey`), registered only if a shortcut is set. It needs no Accessibility access. It is released while a new one is recorded.

## Lid closed

- No power assertion keeps a closed MacBook awake. `pmset -a disablesleep 1` does, and only root may run it.
- `LidSleep.setUp()` writes one sudoers line through `do shell script … with administrator privileges`. `visudo -c` checks the file before it is moved into place. The user name goes into a root shell, so `LidRule` takes only plain short names.
- After that, `sudo -n` runs the two allowed commands and never asks. `apply()` calls it only when the wanted state differs from `sleepIsDisabled`, which is saved: a run that ended badly is put right at the next launch. If switching sleep off fails, the rule is gone, and the setting is unticked.
- While sleep is switched off, `LidWatch` listens for the lid on `IOPMrootDomain` and locks the Mac when it closes with no other display online, or when the last other display goes while it is closed. It follows `sleepIsDisabled`, not the setting. macOS has no public call for locking, so it uses `SACLockScreenImmediate` from the private `login.framework`, looked up at run time. If the call goes away, nothing happens. The wait for `sudo` does not run the run loop, so no timer fires in the middle of `apply()`.

## Battery

- With *Turn Off at 20 % Battery*, macOS calls on a change of charge or power source (`IOPSNotificationCreateRunLoopSource`), only during a session. On battery at 20 % or less, the session ends.

## Menu bar

- The status item has no menu of its own, or a click would open it. An event monitor takes the mouse down before the button does: a click toggles; a right-click, ⌃-click or ⌥-click pops the menu up under the icon. The button itself would wait for a mouse up that the menu swallows, and lose the next click. Its action, reached from the keyboard and VoiceOver, opens the menu.
- The menu is built at the first right-click and Sparkle is started after launch, to keep both out of the launch.

## Updates

- Sparkle 2 checks `appcast.xml` on the latest GitHub release and verifies the EdDSA signature. See [Releasing](RELEASING.md).
