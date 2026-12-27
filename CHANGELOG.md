# Changelog

All notable changes to Notcholino are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.15.0] - 2026-12-27

### Added
- A plugin can put one more thing to click in the corner of its button. Sippy has a glass there: click it to count one without opening the page.
- For developers: `controlCenterAction` for that button, and `LevelDial`, the dial of Tomato, for any plugin's page.

## [1.14.0] - 2026-12-27

### Added
- On the Shelf, right-click a file to open it, show it in the Finder, copy it or send it with AirDrop. The AirDrop button sends everything there.

### Fixed
- Two texts were still in English on an Italian Mac: Music in the settings, and what the Liquid theme looks like.
- With VoiceOver, the files on the Shelf have a name and the same actions.
- VoiceOver no longer reads the technical names of the icons in the store, and says what the button that closes a plugin's page does.

## [1.13.0] - 2026-12-27

### Added
- Notcholino speaks Italian: the notch, the settings, the store, the plugins, the extensions and the themes. It follows the language of your Mac, or the one you choose for Notcholino in System Settings → General → Language & Region. Update the plugins too, to have them in Italian. The "What's new" notes stay in English.

### Fixed
- In the calendar, a long reminder no longer hides how many more there are.

## [1.12.0] - 2026-12-27

### Added
- The calendar shows what there is to do on any day, not only today: the reminders of the day you choose, to tick off there.
- Write on a day: the plus on the calendar adds an event or a reminder to the day you are looking at. "Dentist 15:30" is enough, and Undo takes it back.
- In the month, a dot marks the days with something to do.

### Changed
- A reminder you tick off stays for a few seconds, so you can change your mind.


## [1.11.1] - 2026-12-26

### Fixed
- The icons of the extensions keep their place. Until you moved one, they came in a different order each time Notcholino started.

## [1.11.0] - 2026-12-26

### Added
- In **Your notch**, the eye hides a function without removing it: it goes on working, and its shortcut still opens it.
- Drag the icons of the extensions in the preview to put them in your order, as you do with the buttons.
- With Notchy installed, a file dragged to the notch can go to the shelf (left half) or to Notchy (right half).
- Two themes: **New Year**, champagne and fireworks at midnight, and **Easter**, painted eggs in the grass and a rabbit that hops by.
- **Privacy and terms**, a [page](https://notcholino.giulapi.dev/privacy.html) that lists every service the app and the website contact, linked from **Settings → General**.

### Fixed
- A file dropped on the notch is kept the first time. The window that takes it could go away a moment too early, more often with two displays.

### Changed
- The trash can deletes a plugin or an extension from the Mac. To have it back, download it again.
- The website no longer asks GitHub for the latest version from your browser: it comes with the page.

## [1.10.1] - 2026-12-26

### Fixed
- Spotify and Music really stay closed. In 1.10.0 they could still come back if you quit them while Notcholino was reading the song. It now speaks to the open player directly, in a way that cannot start it.

### Changed
- Reading the song no longer starts another process every few seconds, so it costs less.

## [1.10.0] - 2026-12-26

### Fixed
- Spotify and Music stay closed when you quit them. Notcholino asked them for the song just as they were quitting, and macOS opened them again.
- Two fingers sideways over something that goes sideways (the calendar, a row of notes or of copied things, a Kanban board) move it. They turn the page everywhere else.
- The liquid of a song moves without stopping, instead of one step every second.

### Changed
- The calendar is easier to read: the names of the events are on them or beside them and never cut by the edge, what is on now has the color of the theme, and the part of the day that went by is only a shade.
- Hold the pointer on an event to see its time, place and people, or on another day of the week to see what is on.

## [1.9.0] - 2026-12-26

### Added
- Eight themes in the store. **Christmas** and **Winter** have snow that falls and settles on the glasses, and Christmas a string of lights. **Spring**, **Summer** and **Autumn** have petals, fireflies and leaves, **Halloween** a few bats. **Pixel** is made of little squares.
- **Day and night**, a theme that follows the hours: dawn, day, sunset and a night with stars, one fading into the next.
- Themes can have liquid of two colors, something that moves in the open notch, and colors for each part of the day. The [guide](themes/README.md) says how. Nothing moves with Reduce Motion, or while the notch is closed.

## [1.8.0] - 2026-12-25

### Added
- **Themes**, in Settings: a theme changes the colors of the notch and what its levels are made of. Take new ones from the store: **Dots** and **Platform**, where a level is a board of small lights, and **Mono**, without color. Anyone can [make one](themes/README.md), try it with **Open a theme file** and share it in the store.
- **The turntable fills the page**: a large record, with an arm that crosses it as the song goes by. A button on the music page switches to it and back.
- A new page for every plugin that had only a column of buttons: readings in large, the past as a landscape, lengths of time as glasses to choose from, colors as themselves.
- The wave moves: along the song while it plays, and on every glass with something running. It stops with the song, and with Reduce Motion.
- The calendar goes everywhere: arrows for the weeks, scroll up and down for the days (on the week, for the weeks), a button back to today, and a dot under the days with something in them. Click the name of the month to open the whole month, with the events of the day beside it.

### Changed
- The line under the closed notch is for everything with an end that a plugin counts down, such as Tomato, Espresso and CloseMe, and never for the song. With more than one, it shows the last you started, and the cover of the song stays beside it.
- The pages in the notch no longer explain themselves. A plugin that only turns something on is one large glass with its button, and Mirror is only a mirror, as wide as the notch.
- The texts of the store and of Settings are rewritten: shorter, with permissions and limits where you decide to install.

### Fixed
- Two fingers sideways turn the page also on Notchy's answers, on any list that scrolls, and after writing in a text field.
- Notcholino could quit while the page of CloseMe was open.

## [1.7.0] - 2026-12-25

### Added
- The song can fill the notch with a gradient made from the colors of its cover. Choose between that and one color in **Settings → Your notch → Music → Look**.
- **Turntable**, in the same place: the cover becomes a record that turns while the song plays and stops where it was, with its arm.
- Move in the song from the first page too: drag on its card. A click still opens the player.

### Changed
- The closed notch shows the cover, turning, on one side and the time on the other while music plays. The line along the edge is now only for timers.

### Fixed
- After moving in a song, the level no longer jumps back to where it was, and it follows the pointer without lagging behind.

## [1.6.0] - 2026-12-25

### Added
- **The level**: everything in the notch is a glass that fills. The song fills its card in the color of the cover, a timer fills or drains its button, the day fills up to now.
- The page of a song is the song: drag anywhere on it to move.
- The calendar shows the day as a ribbon of hours, with your next event in large and a button to join its call. Click a day of the week to see it.
- The closed notch shows a thin line along its edge, as long as what is left of the song or of the timer, with the time beside it.
- Plugins can say how full their button is and draw their whole page (`controlCenterLevel`, `makePageView`). Plugins that do neither get the new look by themselves.
- A new icon, and a typeface of its own: Bricolage Grotesque.

### Changed
- Every page of the notch has the same size, so it no longer grows and shrinks as you move around.

### Removed
- The month grid of the calendar, the animated waveform and the settings of both.

## [1.5.1] - 2026-12-23

### Changed
- Settings is always light, in black on white instead of the system's colors.
- Clicking and dragging no longer turns the page: swipe with two fingers, or click the icons beside the camera.

### Fixed
- Dragging along a song to move its position turned the page of the notch.

## [1.5.0] - 2026-12-23

### Added
- **Everything on one page**: the notch opens on the music, your next event and all your functions together, instead of one page each.
- **One click starts a function.** Click Espresso, Nudge, Tomato, Reader, Scrolly or Picker and it runs; click again to stop. The dots in the corner of a button hold its options. A plugin gets this by offering a shortcut action called `toggle`.
- **Your notch**, the first page of Settings: a drawing of your notch, where you drag the buttons into the order you like, and one list to add or remove music, calendar, shelf, plugins and extensions.
- A gear in the notch that opens Settings.

### Changed
- The page icons sit beside the camera, in space that was empty: the app's own on the left, extensions on the right.
- Settings has six pages instead of twelve. The settings of each function open from its row in Your notch, hiding is in Displays and hiding, permissions, updates and license are in General.
- The notch always opens on its first page. A keyboard shortcut or a message still opens the page it belongs to.

## [1.4.1] - 2026-12-23

### Added
- **Crew**, a new extension: what your AI agents are doing, all in one place. See them work, know when they finish, and answer Claude Code, Codex and OpenCode from the notch. In the store, for Notcholino 1.3.0 and later.

### Changed
- Every page of the notch has its own icon: Control Center, shelf, music and calendar too, not only extensions. Rest the pointer on one for its name.

## [1.4.0] - 2026-12-23

### Added
- **The notch can hide**, in **Settings → General → Hiding**: in full screen, while an app you choose is in front, or both. While hidden it does not open for the pointer and shows nothing on its own. The volume and brightness bars, your keyboard shortcuts and extensions you started still show. Off until you turn it on.

## [1.3.0] - 2026-12-22

### Added
- **Prompter**, a new extension: a teleprompter in the notch. Your text rolls right under the camera at the words a minute you choose. Click to pause, scroll to move it by hand.
- **Keyboard shortcuts for extensions**, in **Settings → Extensions**: open an extension's page, or run one of the actions it offers, from any app.
- **An SDK** to make a plugin or an extension in a project of your own: a Swift package and the `notcholino` command, which creates the project, tries it without the app, installs it and prepares it for the store. See `sdk/README.md`.

## [1.2.0] - 2026-12-22

### Added
- **Mirror**, a new plugin: see yourself in the notch before a call. The camera is on only while the mirror is open.
- **Nudge**, a new plugin: a popup and a soft sound when you bite your nails, touch your face or hair, or slouch. Each one can be switched on or off, and so can the popup and the sound. The camera picture never leaves your Mac.
- **Jotter**, a new extension: sticky notes in the notch, which you can save to Apple Notes one at a time.
- You can type in the notch: it stays open while you write, and Esc or a click elsewhere gives the keyboard back to the app you were in.
- Plugins can draw a panel of their own in the Control Center (`makePanelView`), and the notch grows to hold it.
- The camera is in the list of permissions in **Settings → General**.

### Changed
- **Plugins and extensions are clearly apart.** Plugins are buttons in the Control Center. Every extension now has its own page in the notch, with its symbol beside the dots, instead of sharing one page with the others. The Plugin Store shows them on two separate shelves.

## [1.1.0] - 2026-11-18

- Installed plugins now have individual pages with usage instructions, settings, and an optional global keyboard shortcut. A shortcut can open the plugin in the notch or run one of its available commands.
- Clippy can open clipboard history or copy the most recent item with a shortcut; Tomato can start or stop its timer. Shortcuts are unassigned by default.
- Installed plugins can be shown, hidden, or reordered in the notch's Control Center from their settings pages.

## [1.0.0] - 2026-11-17

- First stable release of Notcholino, with the notch, media controls, Calendar, Reminders, Shelf, and Plugin Store.
- The separately installed Vikunja extension connects to hosted and self-hosted Kanban boards, including instances behind Cloudflare Access.

## [0.1.0-beta] - 2026-11-14

### Changed
- First public beta. Beta numbering starts at 0.1.0; the 0.28.x alpha releases remain available.

## [0.28.2-alpha] - 2026-10-20

### Fixed
- Ghosting when an extension's page (Snap's) opens or closes: the page is a separate view that the notch's fade and clipping do not reach, so it now stays out while the notch grows and goes first when it folds, instead of showing outside the shape.

## [0.28.1-alpha] - 2026-10-20

### Fixed
- While the volume or brightness bar is showing in the notch, the pages can still be changed: the dots stay and swiping or scrolling sideways works. Before, the bar switched the gestures off for as long as it was there.

## [0.28.0-alpha] - 2026-10-19

### Added
- The extension API can read the calendar and the reminders over any span of days (`host.agenda(from:to:)`), from the calendars you ticked in Notcholino's Calendar settings. Notchy uses it to answer “what do I have tomorrow?” (Notchy 0.3.0).

## [0.27.5-alpha] - 2026-10-19

### Changed
- The switch "Allow it to use Notchy's AI" now only appears for an extension that can actually ask the AI for something. Snap never does, so it no longer shows a switch that did nothing.

## [0.27.4-alpha] - 2026-10-19

### Fixed
- **Settings → Extensions was broken in 0.27.3**: the whole Settings window laid out taller than the screen and its sidebar scrolled out of place. The cause was a description text that, when the window worked out how small the page could be, wrapped one letter per line and reported a height of thousands of points. It is fixed, and the extension's own settings page can no longer make the window taller than it is. The page is now checked in the real Settings window, not only on its own.

## [0.27.3-alpha] - 2026-10-19

### Changed
- **Settings → Extensions** is now a list of your extensions, each with its own on/off switch, and a page beside it for the one you pick: what it is, whether it is on, its AI permission, Remove, and its own settings. Before, the settings of every extension shared one page and an extension could only be switched on or off from the store.

### Fixed
- While Snap's page is open (a window in your hand) the notch no longer changes page when you scroll sideways or swipe. It only locks while that page is showing.
- While Snap's page is open the notch shows only that page: the small row of extension names (Notchy, Snap) that appeared on it is gone, and Notchy's page no longer flashes for a moment when the notch closes after a snap.

## [0.27.2-alpha] - 2026-10-19

### Added
- **Reviews on the website**: a Reviews section with the average, how the stars are spread, a filter by version and each review with its author, version and date. Reviews are written with a GitHub account through a form (1 to 5 stars, the version you use, a few words), so they are real people and tied to a version; **Settings → About → Write a review of this version** opens the form with your version filled in. One review per person per version; accounts must be two weeks old; nothing is removed for being negative, only spam and abuse; the maintainer's own reviews do not count. The site is rebuilt whenever a review is written, edited or hidden.

### Fixed
- After Snap places a window the notch closes and stays closed, instead of opening on its own because the pointer is still over it.
- Settings is one window: asking for it again brings the existing one to the front instead of making another, and Notcholino becomes an ordinary app (Dock, Cmd-Tab) before it is activated, so it comes first in the switcher.
- Snap can place Notcholino's own Settings window like any other window (Snap 0.1.1).

## [0.27.1-alpha] - 2026-10-19

### Fixed
- A plugin or an extension that was just published did not show in the Plugin Store for up to ten minutes: GitHub Pages lets caches keep the list that long. The store now asks for a fresh list every time it is opened.
- The release workflows use a newer `actions/checkout` (GitHub is retiring the one they used).

## [0.27.0-alpha] - 2026-10-19

### Added
- **Snap**, a new extension (install it from the Plugin Store): grab a window by its title bar and the notch opens with a small screen drawn in it, an arrow at the middle of each side and a dot in the centre. Bring the pointer to an arrow and the window goes to that half of the screen, to a corner and it takes that quarter, to the dot and it fills the screen. The nine cells are not drawn: the one under the pointer grows a little, with a soft preview of where the window will land. Let go to place it. Works on every display. It uses Accessibility, which Notcholino already has for the volume HUD.
- The extension API lets an extension open the notch on its page and keep it open (`setNotchOpen`), for things that happen while you are busy elsewhere.

## [0.26.0-alpha] - 2026-10-19

### Changed
- **Notchy is a real extension now**, not part of the app. It is installed from the Plugin Store and removed from it like a plugin: if you do not want it, it is not on your Mac. If you used it before, open **Settings → Plugin Store**, find **Notchy** and press Get: your settings and your keys (kept in the Keychain) are picked up as they were.
- The extension API grew to carry it: an extension can now put a small view beside the closed notch, receive what you send from the right-click menu, read what is left of your day from the calendars you ticked, know when music plays or a plugin is busy, and answer other extensions' AI requests (Notchy holds the keys, so they never reach another extension). **Settings → Extensions** shows each installed extension's own settings.
- The Plugin Store no longer lists anything as built in: everything in it can be installed and removed.

## [0.25.1-alpha] - 2026-10-19

### Fixed
- **Dropping files on the Shelf**: once the notch has opened for the file you are dragging, you can drop it anywhere on the open notch, on the dashed area too, and a little around it. Before, the drop zone could stay the small strip the notch opened from, so releasing on the dashed area did nothing.
- Notchy (and the other icons) beside the closed notch had too little black around them on the left: the notch is a bit wider now, so they are no longer hard against its rounded edge.

## [0.25.0-alpha] - 2026-10-19

### Added
- **Notchy knows the time and the weather.** Before it answers a question it now finds out what it needs: the date and time, and, if you ask about the weather ("che tempo fa a Palo del Colle domani?", "will it rain in London tonight?"), the forecast for that place from Open-Meteo, a free service with no account and no key. The place is picked out of your question by plain rules, no AI call is spent on it, and only the name of the place leaves the Mac. If you do not say where, it uses **My city** (Settings → Notchy → Day & email).

## [0.24.0-alpha] - 2026-10-19

### Added
- **A store for everyone's plugins and extensions.** Other people can now publish plugins and extensions under their own name: they open a pull request that adds their source to `community/`, the maintainer reviews it, and the project builds and publishes it. Things made by the project say **Notcholino** with a blue check; community ones say **by <maker>** and carry a "Made by the community" notice, what their code can do (network, running commands, files…) and a link to the source. See `community/README.md`.
- **Extensions in the store**: installed like plugins, checked against their published checksum, and checked again every time they load. They load without developer mode (developer mode is only for ones you build yourself).
- Safety checks on every submission: the source is scanned for what it can do and must declare it; loading other code, swapping the app's methods and carrying a script are refused; a pull request from anyone but the maintainer may only change `community/`; the build target is generated from the plugin's JSON, so nothing runs at build time.

### Changed
- The Plugin Store is one grid for plugins and extensions alike, with the same card for everything, a filter by type (All, Plugins, Extensions) and by maker (Everyone, Notcholino, Community), the categories, and search that also looks at who made it. The developer mode switch moved to a "For developers" section at the bottom.
- Notchy's buttons on its page never wrap a label onto two lines: they sit side by side when there is room and one under the other when not.

### Fixed
- A voice shortcut that is a single key (Right ⌘, Fn…) now also works while a Notcholino window is in front, and is cancelled when it turns out to be part of a key combination such as ⌘C.

## [0.23.0-alpha] - 2026-10-19

### Added
- **Extensions for developers**: the extension API is open. In **Settings → Plugin Store → Extensions → Developer mode** you can load extensions you built yourself (a page in the notch, settings, and, if you allow it, Notchy's AI without ever seeing your keys) from `~/Library/Application Support/Notcholino/Extensions`. Nothing loads with developer mode off, and there is no download or store for them. See `extensions/GUIDE.md`, the example in `extensions/hello` and `scripts/dev-extension.sh`.
- **Notchy wears things**: headphones while music plays, a tomato on its head while a Tomato timer runs, a coffee cup while Espresso keeps the Mac awake (when those plugins are installed).
- **Record a shortcut** for voice, like dictation apps do: click Record and press a combination (hold to talk) or tap a single key such as Fn (hold to talk, double-tap for hands-free and tap once to stop).
- Email senders are now a list you add to and remove from, and Notchy can open Mail in the background when it is closed, so alerts work whether or not Mail is open.

### Changed
- Notchy's settings are split into four tabs: General, AI, Voice & screen, Day & email. The address of OpenAI, Anthropic and Gemini is no longer shown: only servers you run yourself (Ollama, vLLM) have one.

### Fixed
- The voice shortcut did not trigger: ⌃⌥ Space is taken by macOS for switching input sources. The default is now the Fn key, and any shortcut can be recorded.

## [0.22.0-alpha] - 2026-10-19

### Added
- **Voice**: hold a shortcut (⌃⌥ Space by default, or ⌃⌥ N / ⌃⌥ V), speak, let go. The provider you chose for voice to text (Gemini, OpenAI, ElevenLabs, or the Mac's own recogniser) turns it into text and Notchy answers in writing, under the notch. It listens only while the keys are held, for at most a minute. Questions about your day add the agenda, others don't.
- **Look at the screen**: a button on Notchy's page. The text on the screen is read on the Mac first and, when there is enough of it, only that text goes to the AI (cheaper than a picture); a picture is sent only when there is little text, to the provider chosen for images. Needs Screen Recording.
- **Extensions** section at the top of the Plugin Store: extensions are the bigger things (their own page in the notch, their own settings, AI), plugins stay simple Control Center buttons. Notchy is listed there with an on/off switch.

### Changed
- Plan my day and spoken calendar questions use only the calendars ticked in Notcholino's own Calendar settings (not the ones shown in Calendar.app), and the reminders the notch shows.

## [0.21.0-alpha] - 2026-10-19

### Added
- **Important emails**: in Settings → Notchy → Email, list the senders that matter (an address or part of a name). Notchy looks in Mail.app, which already holds your Gmail, iCloud and Microsoft accounts, every few minutes, only while Mail is open and Notchy is not Silent, and tells you when something unread arrives from one of them. It only compares the sender with your list on the Mac: no email is sent anywhere, and no AI is used. A **Check now** button shows what it can see. macOS asks once to let Notcholino control Mail.
- Notchy now glances over when a plugin shows something (a Tomato timer ending, a device connecting), unless it is Silent.

## [0.20.0-alpha] - 2026-10-19

### Added
- **Plan my day** on Notchy's page: Notchy reads what is left of today in Calendar and Reminders and gives a short plan (what comes next, free time, one suggestion). It asks the AI only when there is something to plan, and sends only titles and times, never places, notes or people. With an empty day it answers on its own.
- Notchy's page also shows your next event on its own, worked out on the Mac without any AI.

## [0.19.0-alpha] - 2026-10-19

### Added
- **Update and restart**: when a new version is out, one click in Settings → About (or in the menu bar) downloads it, checks that it is signed with the same identity as the running app, replaces the app and opens it again. No disk image to open, nothing to drag, no "allow the app" step, and macOS keeps your permissions. If the new version were signed differently, or the app is in a folder you can't write to, it refuses and points you to the release page instead.

## [0.18.0-alpha] - 2026-10-19

### Added
- When Notchy says something under the notch (what it saw in an image, a summary, an error), moving the pointer to the notch now opens Notchy's page with the whole note, instead of the page you had open.
- **Answer in**: pick the language Notchy replies in (Settings → Notchy), or leave it on the language of the text it was sent.

## [0.17.3-alpha] - 2026-10-19

### Fixed
- "Send to Notchy" was still missing from the right-click menu (Services): macOS needs the service to say it is unrestricted and has no required context. Now it appears for selected text and for files in Finder.

## [0.17.2-alpha] - 2026-10-19

### Fixed
- "Send to Notchy" now shows up in Finder's right-click menu for files (text, code, notes, PDFs and images): it declared the wrong kind of input before.

## [0.17.1-alpha] - 2026-10-19

### Fixed
- While Settings (or any normal window) is open, Notcholino now shows in the Dock and in Cmd-Tab, so you can switch back to it. It disappears again when the last window closes.

## [0.17.0-alpha] - 2026-10-19

### Added
- **Send to Notchy**: select text anywhere, or a file in Finder, right-click → Services → Send to Notchy. Notchy reads it and answers in a short note under the notch (and in its page): a summary or outline for text, notes, code and PDFs, a description for images, or an answer if you sent a question. The cube turns thoughtful while it works.
- A **Test** button for every task (text, images, voice) in Settings → Notchy: text asks for one word, images sends a tiny red square and checks the answer, voice checks the key and the model.
- A **refresh** button beside the model that asks the provider which models it really has, filtered to what can do that task.

### Changed
- Providers are only offered for what they can do: Anthropic and Ollama for text and images, Gemini and OpenAI for all three, ElevenLabs and macOS for voice, vLLM for text and images.
- Models are chosen from a short list that fits the task and the provider (Gemini now defaults to the `-latest` aliases, so it follows the current model; OpenAI uses a transcription model for voice), with "Other…" for any name.
- A busy provider (503/429) now says so and suggests another model, instead of a raw error.

## [0.16.0-alpha] - 2026-10-19

### Added
- **Notchy**, the first extension (extensions are bigger than plugins: they can have their own page, their own settings and use AI). A small glass cube that lives in the notch, with black eyes and moods that change its glow. It is off by default: turn it on in **Settings → Notchy**.
- A hidable Notchy page in the notch, and a cube that peeks out beside the notch now and then or when you have been in one app for a long time. Three levels: Silent, Normal (default) and Lively. The rules run on your Mac, with coarse timers and no AI.
- **Settings → Notchy**: pick a provider and model for text, for images and screen, and for voice-to-text, from Anthropic, Gemini, OpenAI, Ollama and vLLM (local or remote). Keys are kept only in the macOS Keychain and read only when you use Notchy, and each provider has a Test button.
- Coming next: Send to Notchy from the right-click menu, file summaries, day planning, and email and voice.

## [0.15.1-alpha] - 2026-10-17

### Added
- **Known problems in the store.** A plugin can carry a `warning` in `plugin.json`: it shows in orange on its card ("Known problem") and at the top of its page, with how to get out of it.
- CloseMe 0.2.0 and earlier are marked with one: they could leave the Mac unable to sleep (SleepDisabled) after being turned off. The fix, `sudo pmset -a disablesleep 0`, is in the warning and in the CloseMe options.

## [0.15.0-alpha] - 2026-10-16

### Added
- **The Plugin Store is a grid, with search.** It has its own page in the settings: cards with a big icon, the name, a line about the plugin and **Get / Update / Installed**, shelves by category, and a search field that looks at names, descriptions, what a plugin does and its **keywords** (`tags` in `plugin.json`). Clicking a card opens the plugin's page. The installed plugins (order, remove) stay in **Control Center**.
- **For plugin authors:** `category` and `tags` in `plugin.json`, a store-page section in `plugins/GUIDE.md`, a template in `scripts/new-plugin.sh` that already has all the store fields, and `scripts/check_plugins.py` (also run on every pull request) that checks them.

### Changed
- **Icons now live inside the black of the notch.** The moon and the icons of plugins such as Watcher (microphone, camera) used to sit outside it, on the menu bar. The closed notch now widens to hold them, as it does for the album art and the waveform, and the icons sit beside the hardware notch.

## [0.14.1-alpha] - 2026-10-16

### Added
- **Plugin updates in one place.** The store says how many updates there are and **Update all** installs them all with one question at the start and a single restart at the end. The menu bar menu shows "Plugin updates available" when there is one. The list is read once at launch and once a day (the same switch as the update notice: **Settings → About → Check for new versions**).

## [0.14.0-alpha] - 2026-10-16

### Added
- **A real plugin store.** Each plugin has its own page, opened by clicking its row in **Settings → Control Center**: screenshots, a longer description, what it does, what it needs (permissions) and what is new in its latest version, with **Get**, **Update** and **Installed** in the same place. The pages are built from `plugin.json`, the plugin's `CHANGELOG.md` and the pictures in `plugins/<id>/media`, so a plugin author only edits those files.

### Changed
- **Updating a plugin no longer needs a manual restart.** After an update the app asks "Restart now?" and reopens itself in a second, with everything as it was (two copies of one plugin's code can't live together in a running app, so a restart is the only safe way to load the new one).

## [0.13.6-alpha] - 2026-10-16

### Fixed
- **No more Keychain password question at launch.** Spotify's token is stored in the old file-based Keychain, which asks for the login password when the item was made by a build with another signature, and ignores the setting meant to prevent it. Notcholino now switches the Keychain's user interaction off for its background reads, so they fail quietly; the question only appears when you click Like.

## [0.13.5-alpha] - 2026-10-16

### Changed
- The drawn notch is 4 pt wider than the gap macOS leaves in the menu bar (189 pt on a 14" MacBook Pro): the black of the real notch is a little wider than that gap, and the drawn one now covers it.
- **Settings → General → Notch Size Tuning** shows a sample strip under the notch while you move the sliders, so you can match the drawn notch to the real one by eye, and has a **Reset** button. 0 is the measured size.

## [0.13.4-alpha] - 2026-10-16

### Fixed
- **The notch is now as wide as the real one.** The closed notch, and the strip that grows under it for popups and Tomato's countdown, were drawn 162 pt wide while the hardware notch of a 14" MacBook Pro is 185 pt: the strip looked narrower than the notch above it. Notcholino now measures the hardware notch of each screen and uses its width. (Screenshots don't show the hardware notch, which is why they looked right.)
- **Keychain questions can no longer freeze the app.** Reading Spotify's token from the Keychain could wait for the login password on the main thread, with the whole notch (popups included) stuck behind it. Every Keychain call now runs in the background.

## [0.13.3-alpha] - 2026-10-16

### Fixed
- Bluetooth popups: "Disconnected" is only shown if the device is really disconnected a moment later (a device that drops and returns at once, or a late notification, no longer says it), and the same news is never shown twice in a few seconds. Each device now keeps a single disconnect notification instead of piling them up.

## [0.13.2-alpha] - 2026-10-15

### Fixed
- The strip under the closed notch (popups, Tomato's countdown) is now **exactly as wide as the notch**, and follows it when it is wider (while music plays, for instance). A long text shrinks and is cut to fit: the notch no longer widens for it.

## [0.13.1-alpha] - 2026-10-15

### Fixed
- **Leaving the Mac as if Notcholino had never run.** Whatever way the app ends (⌘Q, logout, an update, `kill`, a plugin removed), every plugin now gets to undo what it did: a plain `kill` used to end the app without any cleanup.
- **CloseMe could leave `SleepDisabled` on** (the Sleep item greyed out, the lid not putting the Mac to sleep, an external display kept on with the lid closed). It is fixed in CloseMe 0.2.0, which only changes the setting when it was off, gives back what it found, installs a one-shot job that undoes it at boot, and offers **Restore sleep** if something is still left over after a crash. Espresso was checked and does not use that setting: it only holds power assertions, which end with the process.
- Tidy (hide the Desktop icons) brings the icons back when Notcholino quits, and after a crash.

## [0.13.0-alpha] - 2026-10-15

### Changed
- **Popups come out of the notch**: a popup (AirPods, charger, disk, or a plugin's) is now part of the notch itself, which grows a strip as wide as the notch, instead of a separate tab hanging under it.
- Plugins can make the closed notch grow a strip too, for a countdown (`notchExtensionText`). Tomato uses it, so its clock is the same width as the notch.
- The moon and the plugins' side icons now sit right next to the notch row and stay there when a strip grows. The Focus status is checked every 2 seconds, and Settings says when macOS is not sharing it.

### Fixed
- Spotify's Keychain item could make macOS ask for the login password at launch when it had been made by a build with another signature. Notcholino now reads it quietly in the background and only lets macOS ask when you click Like.

## [0.12.0-alpha] - 2026-10-15

### Added
- **Homebrew**: `brew install --cask Peppe37/tap/notcholino`, from the new [tap](https://github.com/Peppe37/homebrew-tap), which follows every release by itself and opens the app without the first-launch warning.
- **Plugin tools**: a step-by-step guide (`plugins/GUIDE.md`), `scripts/new-plugin.sh` to create a plugin and its project target in one command, `scripts/dev-plugin.sh` to build and install it, `scripts/plugin-harness.swift` to try it without the app, and a list of ideas (`plugins/IDEAS.md`).

### Changed
- **License: from PolyForm Noncommercial 1.0.0 to the GNU GPL v3.0.** Notcholino is now really open source: you can use, study, modify and share it, and a modified version that is shared has to stay GPL-3.0 with its source. Versions up to 0.11.x keep the license they were released with.

## [0.11.0-alpha] - 2026-10-15

### Added
- **Shelf**: drag a screenshot, a recording or any file toward the notch and it opens on the Shelf, which keeps its own copy (nothing is saved on the Desktop). Drag the file out again whenever you like. The page sits between Control Center and Now Playing and only shows while it holds something. **Settings → Shelf** sets how long files stay: until you remove them (the default), 24 hours, or until restart.
- **Device popups**: a small message under the closed notch when a Bluetooth device connects or disconnects (AirPods and others, with the battery when macOS says it), when the charger is plugged in or removed, and when a disk is connected or ejected. Each can be switched off in **Settings → Devices**. Bluetooth needs your permission, asked there.
- **Do Not Disturb**: a moon beside the closed notch while a Focus is on (macOS says whether, not which). Needs a permission, asked in **Settings → Devices**.
- **Join** button on calendar events that have a Zoom, Meet, Teams, Webex, Whereby or Jitsi link, green from ten minutes before the start.
- Plugins can show a popup under the closed notch, draw an icon beside it, have no button at all, and have options that take a whole row: see `plugins/README.md`.
- Eight new plugins, released on their own: **Clippy** (clipboard history), **Watcher** (microphone and camera in use), **Pinger** (connection latency), **Picker** (color picker), **Reader** (copy text from the screen), **Devices** (Bluetooth device batteries), **Quicky** (lock, display off, screen saver) and **Tidy** (hide Desktop icons).

## [0.10.1-alpha] - 2026-10-14

### Fixed
- The app could freeze completely, notch and Settings window together, right after an update that changed the app's signature. Checking whether Notcholino may control Spotify or Music waited for the system on the main thread, and the system sometimes never answered. The check now runs in the background and never holds up the app.

### Added
- An update notice: once a day (and never more often) Notcholino makes one small request to GitHub for the list of releases and, if there is a newer version, shows "Update available" in the menu bar menu and in **Settings → About**. It never downloads or installs anything by itself. You can switch it off in **Settings → About → Check for new versions**.

## [0.10.0-alpha] - 2026-10-14

### Added
- Plugin options can have a number with minus and plus buttons (hold to repeat): the `stepper` entry, documented in `plugins/README.md`. The Tomato plugin uses it.

## [0.9.1-alpha] - 2026-10-14

### Changed
- Active Control Center buttons use the colors of the website preview: Espresso orange, Scrolly blue, Tomato red, Dusty cyan, CloseMe purple. A reading (Hotter, BatLife) is its color on a dark tint of it.
- Closing the notch: the content now fades as one piece and stays in place while the shape closes over it, instead of fading in layers.

### Removed
- Settings that did nothing: the Battery, Connectivity, Focus and Lock Screen pages, and "Hide in fullscreen apps", "Hide in Mission Control" and "Hide while gaming". They will come back when they actually work.

### Added
- Order of the Control Center buttons: use the arrows next to each plugin in **Settings → Control Center**. The order runs left to right, row by row.

## [0.9.0-alpha] - 2026-10-14

### Changed
- Control Center buttons are all the same size and aligned, with one label (the plugin's name): the state text that used to appear under some buttons now shows when the plugin's options are open. A button reflects a tap at once instead of at the next refresh.

### Added
- Plugin options can have read-only rows (a label and a value).
- New plugins, released on their own: **BatLife** (battery level, health, cycles, power and time left), **Tomato** (focus timer with a clock under the notch, a sound, and an optional iPhone alert through iCloud Reminders), **Dusty** (clean mode: black screen and locked keyboard and trackpad for 5 to 60 seconds, ⌘⇧C to end it) and **CloseMe** (keep the Mac running with the lid closed, experimental).
- Updated plugins: **Scrolly** now reverses smooth-scrolling mice such as the Logitech MX Master, and **Hotter** loads its graph faster.
- `scripts/scroll-diagnose.swift` shows how your scroll events look to macOS.

## [0.8.0-alpha] - 2026-10-14

### Added
- Plugins can have a richer Control Center button: a short text instead of the icon (like a temperature), their own color, a plain on/off switch behaviour, and a small line graph in their options.
- New plugins, released on their own: **Scrolly** (reverse the mouse wheel's vertical scroll, trackpad untouched) and **Hotter** (the Mac's temperature as the button, from green to red, with an optional graph). CloseMe (keep the Mac running with the lid closed) is in the repository but not released until it has been tested with a real closed lid.
- The plugin store shows "Needs Notcholino x.y.z+" for plugins that need a newer app, and doesn't install them.

## [0.7.1-alpha] - 2026-10-14

### Fixed
- The full month calendar touched the bottom edge of the notch. The notch is now a little taller in that view and the grid is more compact, so there is a margin even for months with six weeks.

### Documentation
- Website: the dots of the preview notch did not react to clicks (a panel covered them); they now work and grow on hover like in the app. The preview also follows a two-finger horizontal swipe on a trackpad, not only a mouse drag.

## [0.7.0-alpha] - 2026-10-14

### Changed
- The notch no longer opens when the pointer merely passes near it, for example over a browser's tab bar or address bar. Opening now needs the pointer on a thin strip along the top edge of the screen, a bit narrower than the hardware notch. Once open, the whole notch keeps it open as before.

### Added
- Settings → General → Opening: choose between the small opening area (default) and the whole notch.

## [0.6.1-alpha] - 2026-10-14

### Changed
- Releases are now signed with a fixed certificate instead of a different one-off signature each time. macOS recognises every update as the same app, so Calendar, Reminders, Automation and Accessibility permissions, and access to the Spotify token in the Keychain, are kept across updates. Updating to this version asks for them one last time. It is not Apple's notarization: the first-launch warning remains.

## [0.6.0-alpha] - 2026-10-14

### Added
- Settings → General → Gestures → Invert swipe direction: reverses the two-finger swipe (and the mouse wheel) that moves between panels. Click and drag is not affected.

## [0.5.3-alpha] - 2026-10-14

### Fixed
- After an update or a reinstall the volume and brightness HUD of macOS came back even though Accessibility looked switched on in System Settings, and toggling it did not help: macOS ties that permission to the exact signature of each build, so the old entry no longer applies. The Authorize button for Accessibility now clears the old entry and asks again.

## [0.5.2-alpha] - 2026-10-14

### Fixed
- The Permissions list in the settings kept showing "Authorize" for permissions that had just been granted in System Settings. It now updates when you come back to the app, and every couple of seconds while it is on screen.

### Documentation
- Ways to sponsor the project (GitHub Sponsors, Ko-fi, Buy Me a Coffee): `FUNDING.yml`, the README and the website.

## [0.5.1-alpha] - 2026-10-14

### Fixed
- High and growing CPU use while music was playing (tens of percent after a while, and extra work for WindowServer). The music waveform stacked a new animation on top of the previous ones every 0.28 s; it is now drawn with Core Animation and uses almost no CPU.

### Changed
- `scripts/benchmark.sh --playing` also measures with music playing, using a stand-in for the system Now Playing.

### Documentation
- README: badges, table of contents, FAQ, privacy, roadmap, and support and contributing sections.
- Website: FAQ, support and community section, social preview image, structured data, `robots.txt` and `sitemap.xml`.
- Community files: issue templates, pull request template, `CONTRIBUTING.md`, `SECURITY.md` and `CODE_OF_CONDUCT.md`.
- Removed leftover experiment scripts from the repository root.

## [0.5.0-alpha] - 2026-10-14

### Added
- Now Playing works with any app: besides Spotify and Music, Notcholino shows what macOS reports as playing (YouTube, Netflix or Prime Video in a browser, Amazon Music, Podcasts...) with play/pause, next, previous and seek. It can be turned off with Settings → Now Playing → Detect any app.
- Reminders: the reminders due today (and overdue ones) appear in the calendar panel, and can be completed from the notch.
- Authorize buttons: where a permission is missing (Calendar, Reminders, controlling Spotify or Music) the notch shows a button to grant it, and Connect for your Spotify account. Settings → General → Permissions lists every permission with its status.
- A friendlier message when a Spotify account is not allowed to use Notcholino's Spotify app.
- `scripts/setup-signing.sh` and support in the release workflow to sign releases with a fixed certificate, so macOS keeps permissions and Keychain access across updates.

### Changed
- When Spotify and Music are both open, the controls and the displayed song follow whichever is playing, instead of always going to Spotify.
- A paused song stays on screen instead of showing "Nothing Playing".
- The Default player setting now works (Auto-detect, Apple Music, Spotify). The "Idle timeout" and "YouTube Music" options did nothing and were removed.

### Fixed
- Spotify no longer asks for your login password several times per launch: the token is read from the Keychain once and updated in place.
- The playback position of a paused song was not refreshed.

## [0.4.1-alpha] - 2026-10-14

### Fixed
- On macOS 26 the system volume and brightness HUD still showed next to the one in the notch. Notcholino now handles those keys itself, so only the notch shows the change. This needs the Accessibility permission; without it the keys work as before and both HUDs show.

### Added
- A status and a shortcut to the Accessibility settings in the Sound and Display settings.
- Shift + Option with the volume or brightness keys gives quarter steps, like macOS.

## [0.4.0-alpha] - 2026-10-14

### Added
- Benchmark script (`scripts/benchmark.sh`) and published performance figures for memory, CPU, energy and disk, in the README and on the website.

### Changed
- Much lighter when idle: CPU 0.15 % → 0.00 %, energy impact 0.17 → 0.00, and no more wakeups.
- Notcholino no longer starts an `osascript` process every 2 seconds. With Spotify and Music closed it asks nothing; with a player open it refreshes on the player's own notifications, with a slower safety poll (3 s while playing, 8 s while paused).
- The playback position timer only runs while music is playing.
- Hiding the system volume/brightness HUD no longer scans every running process each second: it checks right after a volume or brightness key press.
- Mouse tracking only reports to the notch while the cursor is over it.

## [0.3.0-alpha] - 2026-10-14

### Added
- Plugin system: the Control Center panel shows plugin buttons, and each plugin provides a declarative menu that Notcholino draws inside the notch.
- Plugin Store in Settings → Control Center: install, update and remove plugins from this repository's releases, with a confirmation and a SHA-256 check.
- Plugins are released on their own (tags `<plugin>-v<version>`), and the website publishes a manifest that always points to each plugin's latest release.
- Website: the interactive preview has a Control Center tab with a working Espresso demo, plus a plugins section.
- Documentation for writing and releasing plugins (`plugins/README.md`).

### Changed
- Plugin API version 1 replaces the earlier experimental protocol.

## [0.2.1-alpha] - 2026-10-14

### Changed
- The DMG now opens with a styled install window: gradient background, arrow and drag-to-Applications layout.

## [0.2.0-alpha] - 2026-10-14

### Added
- Control Center section in the settings, with a switch to hide the panel from the notch.
- Single-day calendar view: the weekday on the left and the events of the day on the right, using the whole width.
- The tab dots grow when hovered and can be clicked to switch panel.

### Fixed
- Tab dots were hidden behind the hardware notch: they are now placed using the real notch height of each screen.
- Trackpad swipes are now horizontal, in the same direction as click-and-drag, and reach every panel.
- The Now Playing and Calendar switches in the settings now really hide those panels in the notch.
- The About page shows the real app version.

## [0.1.1-alpha] - 2026-10-14

### Added
- Application icon.

### Documentation
- First launch guide explaining how to allow the app on macOS (README and website).

## [0.1.0-alpha] - 2026-10-13

First public alpha. Expect rough edges and breaking changes.

### Added
- Dynamic notch overlay that extends the hardware notch, expands on hover and supports multiple displays.
- Native System Settings–style preferences window built with SwiftUI.
- Now Playing for Spotify and Apple Music: album art, scrubbable progress bar, seek, shuffle/repeat state, animated waveform and colors extracted from the artwork.
- Spotify Like via the Web API (OAuth PKCE) and AirPlay button, with configurable left/right accessory buttons.
- Compact music mode with album art and waveform.
- Calendar tab using EventKit, with selectable calendars, color-coded events and locations; clicking an event opens it in Calendar.
- System HUDs for volume, brightness, media and microphone, replacing the native macOS HUD, with theme, label and decibel options.
- Scroll-wheel and swipe gestures to switch between tabs.
- Foundation for a Swift `.bundle` plugin architecture and a Control Center tab.
- Landing page on GitHub Pages and an automated release pipeline.

### Known issues
- The app is not notarized, so macOS 15 and later block it on first launch. Open **System Settings → Privacy & Security**, scroll to **Security** and click **Open Anyway**, or run `xattr -dr com.apple.quarantine /Applications/Notcholino.app`.

### Fixed
- Hover glitches: ghosting, the notch collapsing immediately when moved below 32px, and per-display hover state.
- Crashes caused by a constraint loop in the hosting view and by AppleScript on music videos and local files.
- Volume and brightness synchronization.
- Content clipping behind the physical notch on wide MacBook Pro models.

[Unreleased]: https://github.com/Peppe37/Notcholino/compare/v0.9.0-alpha...HEAD
[0.9.0-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.8.0-alpha...v0.9.0-alpha
[0.8.0-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.7.1-alpha...v0.8.0-alpha
[0.7.1-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.7.0-alpha...v0.7.1-alpha
[0.7.0-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.6.1-alpha...v0.7.0-alpha
[0.6.1-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.6.0-alpha...v0.6.1-alpha
[0.6.0-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.5.3-alpha...v0.6.0-alpha
[0.5.3-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.5.2-alpha...v0.5.3-alpha
[0.5.2-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.5.1-alpha...v0.5.2-alpha
[0.5.1-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.5.0-alpha...v0.5.1-alpha
[0.5.0-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.4.1-alpha...v0.5.0-alpha
[0.4.1-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.4.0-alpha...v0.4.1-alpha
[0.4.0-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.3.0-alpha...v0.4.0-alpha
[0.3.0-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.2.1-alpha...v0.3.0-alpha
[0.2.1-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.2.0-alpha...v0.2.1-alpha
[0.2.0-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.1.1-alpha...v0.2.0-alpha
[0.1.1-alpha]: https://github.com/Peppe37/Notcholino/compare/v0.1.0-alpha...v0.1.1-alpha
[0.1.0-alpha]: https://github.com/Peppe37/Notcholino/releases/tag/v0.1.0-alpha
