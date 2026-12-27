# Changelog

## [0.4.5-alpha] - 2026-12-27

### Fixed
- What the button says while it runs was still in English on an Italian Mac.

## [0.4.4-alpha] - 2026-12-27

### Added
- In Italian, on a Mac in Italian. It needs Notcholino 1.13.0; before that it stays in English.

## [0.4.2-alpha] - 2026-12-26

### Fixed
- Two fingers sideways turn the dial too.

## [0.4.1-alpha] - 2026-12-25

### Changed
- Its page is a kitchen timer. Turn the dial, or scroll over it, to choose the minutes of work and of break. While it runs the dial goes back to zero.

## [0.4.0-alpha] - 2026-12-25

### Added
- A page of its own in Notcholino 1.6.0: four rounds, four glasses that fill as you work, with the time each one ended.
- Pause and Skip.

### Changed
- The countdown is yellow for work and grey for the break, without the cup.

## [0.3.0-alpha] - 2026-10-15

### Changed
- The countdown is now drawn by the app as part of the notch itself: the notch grows a strip, exactly as wide as the notch, instead of a separate tab under it. The break is still green with a cup. Needs Notcholino 0.13.0 or later.

## [0.2.1-alpha] - 2026-10-14

### Removed
- The iPhone option. macOS can't set an alarm on an iPhone, and a Reminder is only a notification and clutters the list, so it made no sense. Tomato no longer asks for Reminders access.

## [0.2.0-alpha] - 2026-10-14

### Changed
- It is now a Pomodoro timer: you set how many minutes of work and of break, with minus and plus buttons (hold to go faster), and it repeats, work then break then work again, until you press Stop. It rings at each switch.
- The clock shows the break in green, with a cup.
- The iPhone alert is a Reminder due when the current stretch ends, made for the next switch only and removed shortly after, so the list doesn't fill up. It stays a notification: macOS has no way to set an alarm on an iPhone.
- Needs Notcholino 0.10.0 or later (the number rows).

## [0.1.2-alpha] - 2026-10-14

### Changed
- The clock is now part of the notch: a black tab hangs from its bottom edge instead of a separate bubble, 2 points lower than before.

## [0.1.1-alpha] - 2026-10-14

### Changed
- A stopwatch icon for the button.

## [0.1.0-alpha] - 2026-10-14

### Added
- First release of Tomato: pick 5, 10, 15, 25, 45 or 60 minutes. A small clock appears just under the notch, and a sound plays at the end.
- Optional iPhone alert: when allowed, Tomato adds a Reminder with an alarm at the end time, which your iPhone shows as a notification through iCloud. It needs Reminders access and an iCloud Reminders list. There is no public way to make an iPhone ring directly from a Mac.
