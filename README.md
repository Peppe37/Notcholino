<p align="center">
  <img src="docs/assets/icon.png" width="112" alt="Notcholino logo">
</p>

<h1 align="center">Notcholino</h1>

<p align="center">
  <b>The Mac notch you fill yourself.</b><br>
  Start with music, calendar and a shelf for files. Add the buttons, pages and themes you want from the store, or write your own.<br>
  Free, open source (GPL-3.0), light on your Mac and with no telemetry.
</p>

<p align="center">
  <a href="https://github.com/Peppe37/Notcholino/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/Peppe37/Notcholino?include_prereleases&label=release&color=ffcf3f"></a>
  <a href="https://github.com/Peppe37/Notcholino/releases"><img alt="Downloads" src="https://img.shields.io/github/downloads/Peppe37/Notcholino/total?color=ffcf3f"></a>
  <a href="https://github.com/Peppe37/Notcholino/stargazers"><img alt="Stars" src="https://img.shields.io/github/stars/Peppe37/Notcholino?style=flat&color=ffcf3f"></a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-171716">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-171716">
  <a href="LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/badge/license-GPL--3.0-171716"></a>
  <a href="https://github.com/Peppe37/Notcholino/commits/main"><img alt="Last commit" src="https://img.shields.io/github/last-commit/Peppe37/Notcholino"></a>
  <a href="https://github.com/Peppe37/Notcholino/issues"><img alt="Issues" src="https://img.shields.io/github/issues/Peppe37/Notcholino"></a>
  <a href="https://github.com/sponsors/Peppe37"><img alt="Sponsor" src="https://img.shields.io/badge/sponsor-%E2%9D%A4-ea4aaa"></a>
</p>

<p align="center">
  <a href="https://notcholino.giulapi.dev/">Website</a> ·
  <a href="https://github.com/Peppe37/Notcholino/releases/latest">Download</a> ·
  <a href="#faq">FAQ</a> ·
  <a href="CHANGELOG.md">Changelog</a> ·
  <a href="https://github.com/Peppe37/Notcholino/discussions">Discussions</a> ·
  <a href="https://github.com/Peppe37/Notcholino/issues/new/choose">Report an issue</a> ·
  <a href="#support-the-project">Sponsor ❤️</a>
</p>

<p align="center">
  <a href="https://notcholino.giulapi.dev"><img src="docs/assets/notcholino-demo.gif" alt="Buttons are added to the notch, two of them start with a click, a page of sticky notes opens, and the theme changes three times" width="720"></a><br>
  <sub>Try it on <a href="https://notcholino.giulapi.dev">the website</a>: the notch there works</sub>
</p>

<p align="center">
  <img src="docs/assets/shots/themes.png" alt="The same page in six themes: Christmas with snow and lights, Pixel, Autumn with leaves, Halloween with bats, and Day and night at noon and at night with stars" width="720"><br>
  <sub>Themes from the store, free: Christmas, Pixel, Autumn, Halloween, and Day and night at two hours of the day</sub>
</p>

---

> **The latest stable Notcholino release** is available on the [Releases page](https://github.com/Peppe37/Notcholino/releases/latest).

**Contents:** [Why Notcholino](#why-notcholino) · [What is it?](#what-is-it) · [Features](#features) · [Install](#install) · [Usage](#usage) · [Plugins](#plugins) · [FAQ](#faq) · [Privacy](#privacy) · [Performance](#performance) · [Roadmap](#roadmap) · [Support and contributing](#support-and-contributing) · [Building from source](#building-from-source) · [Releases](#releases-and-versioning) · [License](#license)

## Why Notcholino

- **Plugins, with a store.** The first page of the notch holds buttons made by plugins, each started by one click: temperature, battery, a Pomodoro timer, clipboard history, a color picker, copy text from the screen, microphone and camera alerts and more (17 today). Install them in one click from **Settings → Your notch**, and [write your own in ten minutes](plugins/GUIDE.md).
- **Pages of its own for bigger things.** An [extension](extensions/GUIDE.md) is a whole page in the notch, with its own settings: sticky notes, window snapping, a Kanban board, an assistant.
- **Light.** About 52 MB of memory and 0.16 % of one CPU core when idle, [measured and repeatable](#performance). No accounts, no analytics, no telemetry.
- **Made for the notch, not on top of it.** Hover to open, swipe between pages, drag a file in to keep it on the Shelf, and see device connections and Do Not Disturb without opening anything.
- **Permissions that stay.** Every release is signed with the same certificate, so macOS doesn't ask for Calendar, Accessibility and the rest again after an update.

## What is it?

Notcholino is a free, open-source app for the notch of your MacBook. Closed, it is a small pill that shows the song or the time left on a timer. Move the pointer to it and it opens on the page you put together: what is playing, your next event, and the functions you added. Buttons and extensions come from the store, and an [SDK](sdk/README.md) lets you write the one that is missing.

## Features

- **Dynamic notch**: a native overlay that blends with the hardware notch and expands when you move the pointer to it. Works on the main display or on all displays.
- **Now Playing**: control Spotify and Apple Music from the notch. The page is the song: it fills in the colors of the cover as it plays (a gradient, or one color), and you drag anywhere to move, from the first page too. Turn on the turntable and the cover becomes a record that turns. Shuffle and repeat too. Click the song to bring the player to the front. A paused song stays on screen, and the controls always go to the player you see when both are open.
- **Any app**: besides Spotify and Music, Notcholino shows whatever macOS reports as playing, with play/pause, next, previous and seek: YouTube, Netflix or Prime Video in a browser, Amazon Music, Podcasts and more. Shuffle, repeat and like are only for Spotify and Music. Whether a site or app appears depends on it reporting to macOS "Now Playing", the same list you see in Control Center.
- **The level**: while music plays, the closed notch shows the cover turning on one side and the time on the other; while a timer runs, the time and a thin line along its edge, as long as what is left. Open it, and every function is a glass that fills or drains.
- **Spotify Like**: connect your account once (OAuth with PKCE) to like the current song from the notch.
- **Themes**: change the colors of the notch and what its levels are made of, from **Settings → Themes**. There are thirteen in the store: one for each season, snow and lights for Christmas, fireworks for New Year, painted eggs for Easter, bats for Halloween, liquid made of pixels, boards of small lights, and one that follows the day from dawn to stars. [Make your own](themes/README.md): it is one file, with no code.
- **Calendar and Reminders**: your next event, the week or the whole month (scroll to move through the days, click the name of the month to open it), the day as a ribbon of hours that fills up to now, and the reminders due today (click the circle to complete one). Pick which calendars to show, and click an event to open it in Calendar.
- **Shelf**: drag a screenshot, a recording or any file toward the notch and it opens on the Shelf, which keeps its own copy: nothing lands on your Desktop. Drag the file out again whenever you like. Its icon only appears while the Shelf holds something. Keep files until you remove them (the default), for 24 hours or until restart.
- **Device popups**: a small message under the closed notch when AirPods or another Bluetooth device connects (with the battery when macOS says it), when the charger is plugged in or removed, or when a disk is connected.
- **Do Not Disturb**: a moon beside the closed notch while a Focus is on.
- **Join meetings**: events with a Zoom, Meet, Teams or Webex link get a **Join** button in the Calendar panel.
- **Permission buttons**: wherever something needs a permission (Calendar, Reminders, controlling Spotify or Music, Accessibility, Bluetooth, Focus status, your Spotify account), the notch shows an **Authorize** button, and **Settings → General → Permissions** lists them all.
- **System HUDs**: volume and brightness feedback in the notch, replacing the native macOS HUD, with theme, label and decibel options.
- **Notchy** (an extension you add from Settings): a little square that keeps your day and fills up as you get things done. Write one line, in Italian or English, and it shows what it understood before you press Return: a timer ("pasta 10 min"), a reminder ("call Anna tomorrow at 9"), an event, a note, a sum, a conversion, the weather, an app to open. All of that works without an AI. With your own key (Anthropic, Gemini, OpenAI, Ollama, vLLM, kept in the Keychain) it also answers questions, reads files and text you send it, looks at the screen and listens while you hold a shortcut. It is the first *extension*: plugins are simple buttons, extensions have their own page and settings.
- **Jotter** (an extension): sticky notes in the notch. Write without leaving the app you are in, and save a note to Apple Notes only if it is worth keeping.
- **Prompter** (an extension): a teleprompter. Your text rolls right under the camera, at the words a minute you choose, and a keyboard shortcut starts and pauses it from any app.
- **Crew** (an extension): what your AI agents are doing, all in one place. Claude Code, Codex and OpenCode can be answered from the notch; Cursor, GitHub Copilot CLI, Gemini CLI, Antigravity, Factory Droid and Qwen Code show their work; your own scripts can join with one line.
- **An SDK** to make your own plugin or extension in a project of your own: [start here](sdk/README.md).
- **Everything on one page**: what is playing, your next event and your functions, each started by one click. Choose and arrange them in **Settings → Your notch**. See [Plugins](#plugins).
- **In English and Italian**: it follows the language of your Mac. [Adding another one](CONTRIBUTING.md#translations) is a file to translate.
- **Light settings**: a window where you arrange your notch by dragging, plus launch at login.
- **Hides when you want**: in full screen, or while an app you choose is in front (**Settings → Displays and hiding**). The volume and brightness bars and your keyboard shortcuts still show.
- **Gestures**: scroll or swipe horizontally to switch between panels, wherever the pointer is, and reverse the direction with **Settings → General → Invert swipe direction** if you prefer it the other way.

## Screenshots

*Made-up data.*

<p align="center">
  <img src="docs/assets/shots/song.png" alt="A song filling its page in the color of the cover" width="640">
</p>
<p align="center">
  <img src="docs/assets/shots/espresso.png" alt="Espresso: drag the surface to choose how long the Mac stays awake" width="640">
</p>

## Install

**Requirements:** macOS 14 Sonoma or later.

### With Homebrew

```sh
brew install --cask Peppe37/tap/notcholino
```

Use the full name once: it also tells Homebrew to trust the [tap](https://github.com/Peppe37/homebrew-tap). Updates come with `brew upgrade --cask notcholino`. The cask opens the app without the warning described below.

### From the DMG

1. Download `Notcholino-<version>.dmg` from the [Releases page](https://github.com/Peppe37/Notcholino/releases/latest).
2. Open the DMG and drag **Notcholino** to **Applications**.
3. Launch it. macOS will block it the first time, see below.

### First launch from the DMG: allowing the app

*(Not needed if you installed with Homebrew.)* Notcholino is not notarized by Apple yet (that requires a paid developer account), so macOS says it cannot verify the app. This is expected. To open it:

1. Open **Notcholino** from Applications. When the warning appears, click **Done** (not "Move to Trash").
2. Open **System Settings → Privacy & Security**.
3. Scroll to the **Security** section, find "Notcholino.app was blocked" and click **Open Anyway**.
4. Confirm with your password or Touch ID, then click **Open**. You only need to do this once.

Prefer the Terminal? This does the same thing by removing the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Notcholino.app
```

The code is fully open source, and the release is built by GitHub Actions from the tagged source. If you would rather not trust a prebuilt binary, [build it yourself](#building-from-source).

### Permissions

Notcholino asks for what it needs, when it needs it:

| Permission | Why |
| --- | --- |
| **Automation** (Apple Events) | To read and control Spotify and Apple Music, asked when the app is open. Other apps need no permission. With the Jotter extension, also to save a note to Apple Notes, asked the first time you do it. |
| **Camera** | Only for the Mirror and Nudge plugins, if you install them: asked when you open Mirror or start Nudge. The picture is handled on your Mac, never saved or sent. |
| **Calendars** | To show your upcoming events. |
| **Reminders** | To show the reminders due today. Optional. |
| **Bluetooth** | To show a popup when a Bluetooth device connects, and for the Devices plugin to ask a device its charge. Optional, asked from **Settings → Devices and Focus**. |
| **Focus status** | To show the moon beside the notch while Do Not Disturb is on. Optional, asked from **Settings → Devices and Focus**. macOS only says whether a Focus is on, not which one. |
| **Accessibility** | To handle the volume and brightness keys itself, so macOS doesn't show its own HUD next to the one in the notch. Optional: without it the keys keep working and both HUDs appear. |

From version 0.6.1 every release is signed with the same certificate, so macOS recognises each update as the same app and keeps these permissions, and the Spotify token in your Keychain, without asking again. Updating from an older version, macOS asks one last time (see [Releases](#releases-and-versioning)).

Spotify Like uses your Spotify account through the official Web API, and only if you click **Connect** in the settings.

## Usage

- **Move the pointer to the top edge of the screen at the notch** to expand it, and move away to collapse it. The opening zone is a thin strip, so passing over a browser's tab bar doesn't open it by accident. You can make it the whole notch in **Settings → General**.
- **Scroll or swipe** horizontally to move between pages, or click the icons beside the camera: everything, shelf, music and calendar on the left, extensions and Settings on the right.
- **Click the song info** to open the active music player. **Click an event or a day** to open it in Calendar.
- Use the **menu bar icon → Preferences…** (or <kbd>⌘</kbd><kbd>,</kbd>) to open the settings and quit the app.

## Plugins

There are two kinds of add-on, and the store keeps them apart:

- A **plugin** is a button on the first page of the notch. A click starts it, or opens it when there is something to choose.
- An **extension** is a **page of its own** in the notch, next to Now Playing and Calendar. You reach it like any other page; its small symbol sits beside the dots.

Click a plugin's button to start it, and again to stop it. The dots in its corner open its options right inside the notch. Install, update and remove plugins from **Settings → Your notch**, or browse them in **Add functions**: they are downloaded from this repository's releases, always at their latest version, after you confirm and a SHA-256 check.

Open **Settings → Your notch** and click an installed plugin for its settings. Every plugin starts without a keyboard shortcut. To assign one, select an action and choose **Record**. For example, Clippy can open clipboard history in the notch or copy the newest item directly. The shortcut works from other apps while Notcholino is running. Use **Clear shortcut** to remove it.

| Plugin | What it does |
| --- | --- |
| [**Espresso**](plugins/espresso) | Keeps your Mac and its screen awake for as long as you choose. |
| [**Scrolly**](plugins/scrolly) | Reverses the scroll direction of your mouse wheel and leaves the trackpad alone. Needs Accessibility. |
| [**Hotter**](plugins/hotter) | Your Mac's temperature, on the button. Apple silicon only. |
| [**CloseMe**](plugins/closeme) | Keeps your Mac running with the lid closed, for as long as you choose. *Experimental:* update it if you have a version before 0.3.0, which could leave sleep switched off (`sudo pmset -a disablesleep 0` turns it back on). |
| [**BatLife**](plugins/batlife) | Your battery's charge, health, cycles, temperature and power draw. |
| [**Tomato**](plugins/tomato) | A Pomodoro timer that alternates work and breaks until you stop it. |
| [**Dusty**](plugins/dusty) | Locks the keyboard and trackpad and blacks out the screen while you clean them. Needs Accessibility. |
| [**Clippy**](plugins/clippy) | The last things you copied, each looking like what it is, ready to copy again. |
| [**Watcher**](plugins/watcher) | Tells you when an app starts using the microphone or the camera. |
| [**Pinger**](plugins/pinger) | How fast your connection responds, in milliseconds, and whether a VPN is on. |
| [**Picker**](plugins/picker) | Copies the color of any pixel on your screen as HEX, RGB or HSL. |
| [**Reader**](plugins/reader) | Copies text from anything on your screen, even when you can't select it. Needs Screen Recording. |
| [**Devices**](plugins/devices) | Battery levels for your AirPods, mouse, keyboard and other devices. |
| [**Quicky**](plugins/quicky) | Locks the screen, turns the display off or starts the screen saver. |
| [**Tidy**](plugins/tidy) | Hides the icons on your desktop, and brings them back. |
| [**Mirror**](plugins/mirror) | Check how you look before a call, right under the camera. Needs the camera. |
| [**Nudge**](plugins/nudge) | Tells you when you bite your nails, touch your face or hair, or slouch. Needs the camera. |
| [**Sippy**](plugins/sippy) | Counts the water you drink, and fills up as you go. |
| [**Breather**](plugins/breather) | Reminds you to look away from the screen, and breathes with you. |
| [**Pulse**](plugins/pulse) | Processor, memory, disk and network of your Mac at a glance. |
| [**Jetlag**](plugins/jetlag) | The time in other cities, and a slider to find an hour that suits everybody. |
| [**Shorty**](plugins/shorty) | Runs the shortcuts you made in the Shortcuts app. |
| [**Drizzle**](plugins/drizzle) | The weather where you are, and a word before it rains. |
| [**Fetchy**](plugins/fetchy) | Tells you when a download is finished, and keeps the last ones at hand. |

Plugins can also show a popup under the closed notch, an icon beside it, and take a whole row for longer options: see [plugins/README.md](plugins/README.md).

Want to write your own? See [plugins/README.md](plugins/README.md).

## FAQ

**macOS says it can't verify the app, or the app doesn't open.**
Notcholino is not notarized by Apple: see [First launch](#first-launch-allowing-the-app). It takes four clicks, once.

**It asks me for the same permissions again after an update.**
Before 0.6.1 each update was signed with a different one-off signature, and macOS ties permissions to the signature. From 0.6.1 on, releases use one fixed certificate, so after one last time when you update to it, permissions are kept. See [Releases](#releases-and-versioning).

**The macOS volume or brightness HUD still shows next to the notch.**
Allow Notcholino in **System Settings → Privacy & Security → Accessibility**, or click **Authorize** in **Settings → Volume and brightness**. Without it the system HUD can't be hidden. If it looks switched on there but the HUD still shows, it is a leftover entry from a previous version: click **Authorize** in Notcholino, which clears it and asks again (or run `tccutil reset Accessibility com.giuseppe.Notcholino` in the Terminal).

**Spotify Like doesn't work.**
Click **Connect** (in the notch next to the controls, or in **Settings → Your notch → Music**) and log in to Spotify. If you get an error saying your account is not allowed, the Spotify app used by Notcholino is in Spotify's development mode, which only works for accounts added on its dashboard: open an issue to be added, or use your own Client ID under **Settings → Your notch → Music → Advanced**.

**YouTube, Netflix or another app doesn't show up in Now Playing.**
Notcholino shows what macOS itself lists in Control Center as playing. If the site or app doesn't appear there, it doesn't report to the system. Check **Settings → Your notch → Music → Detect any app** is on.

**Does it work on a Mac without a notch?**
It draws the same pill at the top of the screen, but Notcholino is built and tested on MacBooks with a notch.

**Is it really free?**
Yes. Notcholino is free and open source under the [GPL-3.0](LICENSE): you can use, study, modify and share it. If you share a modified version, it has to stay under the same license, with its source available.

**How do I uninstall it?**
Quit it from the menu bar icon, then drag **Notcholino** from Applications to the Trash. To also remove its data: delete `~/Library/Application Support/Notcholino`, run `defaults delete com.giuseppe.Notcholino`, and remove the `com.giuseppe.Notcholino.spotify` item in Keychain Access if you connected Spotify.

## Privacy

- The camera is used only by the Mirror and Nudge plugins, if you install them. Mirror uses it while it is open, Nudge from Start to Stop (macOS shows its green dot all along). Pictures are looked at in memory on your Mac: none is saved or sent.
- No analytics, no telemetry, no accounts. Your calendar and reminders stay on the Mac, unless you ask Notchy about your day: then their titles and times go to the AI you chose.
- It talks to the network only to: Spotify (when you click **Connect**, and to load the cover art of the song playing), and GitHub (the plugin list, plugin downloads, and, once a day, one small request for the list of releases to tell you when a newer version exists: switch it off in **Settings → General**). Notchy and Vikunja, if you add them, also contact the AI provider and the server you choose. Clippy asks the sites of the links you copy for a preview only if you turn that on. Pinger opens an empty connection to the address you pick, to time it.
- Your Spotify token stays in your macOS Keychain, and you can revoke it from **Settings → Your notch → Music → Disconnect** or on spotify.com.
- Plugins run inside the app, so install only plugins you trust. Notcholino downloads them only from this repository's releases and checks their checksum.

The whole list, for the app and for the website, is in [Privacy and terms](https://notcholino.giulapi.dev/privacy.html).

Found a security problem? See [SECURITY.md](SECURITY.md).

## Performance

Notcholino is meant to stay out of your way. These figures were measured with version 1.6.0, with twelve plugins installed (Hotter and BatLife read sensors every few seconds), on a MacBook Pro with an Apple M5 and macOS 26.6, with a Release build, averaged over 15 seconds per scenario, with the mouse still. The first two scenarios have no music player open.

| | Idle (notch closed) | Open (hovering) |
| --- | --- | --- |
| **Memory** (physical footprint) | 52 MB | 58 MB |
| **CPU** | 0.16 % | 0.18 % |
| **Energy impact** (Activity Monitor scale) | 0.17 | 0.27 |
| **Idle wakeups per second** | 0.6 | 1.7 |
| **CPU, music playing** | 0.23 % | 0.97 % |
| **Energy impact, music playing** | 0.33 | 1.13 |

- **Moving the mouse** costs about 1 % of a core while you move it: macOS has to tell Notcholino about every movement so it knows when the pointer reaches the notch. Nothing runs while the mouse is still.
- **Peak memory** is about 90 MB, only while the app starts.
- **Disk**: the app is 12 MB, the DMG about 3 MB. The [Espresso](plugins/espresso) plugin is about 130 KB. Nothing else is stored except the plugins you install.
- **Espresso** adds about 1.5 MB of memory while it is on and no measurable CPU or energy. It holds two power assertions so the Mac and its screen stay awake: the extra power comes from the screen staying on, not from the plugin.
- **Music playing** is measured with a stand-in for the system Now Playing (so nothing plays on your Mac): it shows the cost of the notch and its level, not of reading a real player. With a real song in Spotify, version 1.7.0 uses about 0.7 % with the notch closed and 2.7 % with the player open (3.8 % with the turntable), reading the player included.
- **With a player open**, Notcholino reads Spotify or Music with a short AppleScript (about 28 ms of CPU each): every 3 seconds while playing, every 8 seconds while paused, plus right away when the player reports a change. With no player open it asks nothing.
- **Any-app detection** runs one small helper process that is woken only when something changes: about 6 MB of memory and 0.00 % CPU. Turn it off in **Settings → Your notch → Music → Detect any app**.
- **Temperature and GPU**: Notcholino only draws a small SwiftUI overlay, with no compute or Metal work of its own, and the thermal state stayed nominal. Per-process temperature and GPU time need root: run `sudo powermetrics --samplers cpu_power,gpu_power,thermal -i 1000 -n 10` to see them on your Mac.

Version 0.5.1 fixed a bug in the music waveform: it stacked a new animation on top of the previous ones every fraction of a second, so the CPU use kept growing while music played (tens of percent after a while). It now runs in the system's render server and stays flat.

Version 0.4.0 cut down the idle cost: before, the app started an `osascript` process every 2 seconds even with no player open, and scanned every running process once a second to hide the system volume HUD. Measured the same way, 0.3.0 used 0.15 % CPU and energy impact 0.17 when idle, plus about 1.4 % of a core in short-lived `osascript` processes that do not show up in the app's own numbers.

To measure on your own Mac (no `sudo` needed):

```sh
scripts/benchmark.sh /path/to/Notcholino.app 30 --playing
```

`--playing` also measures with music playing, using a stand-in for the system Now Playing, so nothing is played on your Mac.

## Roadmap

No dates, just direction. Vote with 👍 or suggest more in [Discussions](https://github.com/Peppe37/Notcholino/discussions) and [issues](https://github.com/Peppe37/Notcholino/issues).

- **Live activities for** battery, connectivity (AirPods and others), Focus and the lock screen: not built yet. Their settings pages were removed until they work.
- **Quick actions** from the notch: create a reminder, open an app or a Safari window, start a call or a message.
- **Calendar inside the notch**: open a day without leaving the notch, and create events, notes and reminders from it.
- **More plugins** and an easier way to write them, and **Raycast** integration.
- **Signed and notarized builds**, so the first launch needs no extra steps. This depends on the project getting funded, see below.

## Reviews

Used Notcholino? Leave a review: sign in with GitHub, give 1 to 5 stars and a few words, tied to the version you use ([write one](https://github.com/Peppe37/Notcholino/issues/new?template=review.yml)). They show on [the website](https://notcholino.giulapi.dev/#reviews), good or bad: only spam and abuse are removed, and the numbers are worked out in the open by [scripts/gen_reviews.py](scripts/gen_reviews.py).

## Support and contributing

- **Questions and ideas:** [Discussions](https://github.com/Peppe37/Notcholino/discussions).
- **Bugs and feature requests:** [open an issue](https://github.com/Peppe37/Notcholino/issues/new/choose).
- **Contribute code, plugins or translations:** read [CONTRIBUTING.md](CONTRIBUTING.md).
- **Help it be found:** star the repository and tell a friend, it makes a real difference for an open source project.

### Support the project

Notcholino is free and made by one person, in the open. If it is useful to you, you can help keep it going:

- ❤️ [**GitHub Sponsors**](https://github.com/sponsors/Peppe37)
- ☕ [**Ko-fi**](https://ko-fi.com/giuseppelapietra)
- ☕ [**Buy Me a Coffee**](https://www.buymeacoffee.com/giuseppelapietra)

Funding goes to the time behind the project, and to the Apple Developer Program, which is what it takes to ship notarized builds with no warning at first launch. Starring the repository and telling a friend helps just as much.

## Building from source

You need a recent Xcode (the releases are built with Xcode 26) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
brew install xcodegen
git clone https://github.com/Peppe37/Notcholino.git
cd Notcholino
xcodegen generate
open Notcholino.xcodeproj
```

The Xcode project is generated from `project.yml` and is not committed. Build and run the **Notcholino** scheme.

## Releases and versioning

Notcholino follows [Semantic Versioning](https://semver.org/) and keeps a [Keep a Changelog](https://keepachangelog.com/) style [CHANGELOG](CHANGELOG.md). Stable app versions are tagged `vMAJOR.MINOR.PATCH`.

Since 0.6.1 releases are signed with a fixed, self-signed certificate (stored as the `SIGNING_P12` and `SIGNING_P12_PASSWORD` secrets, created once with `scripts/setup-signing.sh`), so macOS recognises every update as the same app and keeps its permissions and Keychain access. This is not Apple's notarization: the first-launch warning remains. Without the secrets, for example in a fork, the build is signed ad-hoc.

Pushing a tag like `v1.0.0` triggers the release workflow: it checks the tag against the version in `project.yml`, builds the app, packages a DMG and publishes a GitHub release (marked as pre-release when the tag has a suffix) using the changelog entry as notes. The website is deployed to GitHub Pages from the `docs/` folder.

Plugins are versioned and released on their own, from tags named `<plugin>-v<version>` (for example `espresso-v0.1.0-alpha`). The plugin release workflow publishes the release and refreshes the plugin store manifest. See [plugins](plugins) for details.

## Credits

Reading the system "Now Playing" uses [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) by Jonas van den Berg and contributors (BSD-3-Clause), vendored in [`third_party`](third_party/mediaremote-adapter).

The typeface is [Bricolage Grotesque](https://github.com/ateliertriay/bricolage) by Mathieu Triay (SIL Open Font License 1.1, in [`third_party`](third_party/bricolage-grotesque/OFL.txt)).

## License

Notcholino is free software, released under the **[GNU General Public License v3.0](LICENSE)**.

- You **can** use it, study the code, modify it and share it, for free.
- If you share a modified version (or a program built on this code), it has to be released under the GPL-3.0 too, with its source.
- Versions up to 0.11.x were released under the PolyForm Noncommercial 1.0.0 license; from 0.12.0 on, the project is GPL-3.0. Whoever got an older version keeps the terms it came with.

The vendored [mediaremote-adapter](third_party/mediaremote-adapter) is BSD-3-Clause, which is compatible with the GPL.
