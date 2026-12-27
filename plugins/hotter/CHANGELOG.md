# Changelog

## [0.1.5-alpha] - 2026-12-27

### Added
- In Italian, on a Mac in Italian. It needs Notcholino 1.13.0; before that it stays in English.

## [0.1.3-alpha] - 2026-12-26

### Changed
- The graph covers the last hour, and it is still there after a restart.
- Average and highest are both kept all the time: choosing the other one no longer starts the graph again.
- The sensors are read less often, every five seconds.

## [0.1.2-alpha] - 2026-12-23

- The description matches the new notch.

## [0.1.1-alpha] - 2026-10-14

### Fixed
- The graph was slow to appear and each reading briefly held up the notch. Readings are now taken in the background, the sensors are looked up once, and a few quick readings at the start fill the graph within a second.
- The button no longer has the words "Average" or "Highest" under it.

## [0.1.0-alpha] - 2026-10-14

### Added
- First release of Hotter: the Control Center button is the temperature of your Mac, and its color goes from green to red as it heats up.
- Click it to choose the average (of the chip's sensors) or the highest reading, to switch between °C and °F, and to show or hide a small graph of the last six minutes.
- Reads the sensors of Apple silicon Macs without admin rights. It is not available on Intel Macs.
