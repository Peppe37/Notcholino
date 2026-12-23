# Writing a Notcholino extension

A **plugin** is a button in the Control Center. An **extension** is bigger: it has its own **page in the notch**, its own
**settings**, and can ask **Notchy's AI** for help. Extensions are installed from the store. Ones you are writing yourself
are loaded in **developer mode**. Every extension has a page to itself, reached like Now Playing or Calendar, with its symbol beside the dots.

## Security, in short

An extension is a compiled bundle that runs *inside* Notcholino, with the app's permissions. So:

- Nothing is loaded unless the user turns on **Settings → Add functions → For developers → Developer mode**.
- Extensions are loaded only from `~/Library/Application Support/Notcholino/Extensions`. There is no download, no store and no
  automatic install for them.
- An extension never sees the user's AI keys. If it asks Notchy's AI for something, the app does the request, and only if the
  user ticked **Allow it to use Notchy's AI** for that extension.
- Only load extensions you wrote or read the code of.

## The API

`ExtensionAPI/NotcholinoExtensionAPI.swift` is the whole contract: one Objective-C compatible protocol, `NotcholinoExtension`.
You provide an identifier, a name, version, author, description and an SF Symbol, plus:

- `makePageView() -> NSView`: the page in the notch (about 640 × 150 points).
- Text fields work in the page: clicking one takes the keyboard and keeps the notch open; Esc or a click elsewhere gives it back (Notcholino 1.2.0). See [Jotter](jotter).
- optional `makeSettingsView() -> NSView`: shown in a sheet from the Extensions settings.
- optional `setPopupHandler(_:)`: keep the handler and call it to show a small popup under the notch.
- optional `setAskHandler(_:)`: keep the handler and call it with a prompt to get an answer from the user's text AI.
- optional `extensionWillUnload()`: release things. `extensionDidEnable()` is called when the user switches it on.
- optional `setHost(_:)`: the app hands over a `NotcholinoHost` to show popups, show your `makeWingView()` beside the closed notch, read the day's agenda (from the calendars the user ticked), know if music plays or which plugins are busy.
- optional `receiveText(_:)` / `receiveFiles(_:)` and `isAssistant`: what the user sends from the right-click menu goes to the assistant extension (Notchy).
- optional `shortcutActions()` and `performShortcut(_:)`: what a global keyboard shortcut can do. The user picks the action and the keys in the extension's settings; opening the page is always there (Notcholino 1.3.0). See [Prompter](prompter).
- optional `askAI(...)`: an assistant answers other extensions' AI requests, so they never see a key.

## Tests

`scripts/test.sh` runs the tests of the plugins and extensions that have some. Keep decisions apart from the camera, the network or other apps, as [Nudge](../plugins/nudge) does, and they can be tested in a second.

## Build one

In a project of your own, with the [SDK](../sdk/README.md): it makes the project, shows the page in a window and installs it.

Or inside this repository:

```bash
cp -R extensions/hello extensions/mine      # start from the example
# edit extensions/mine/*.swift: rename the class, change the page
scripts/dev-extension.sh extensions/mine MyExtension
```

The second argument is the `@objc(...)` name of your principal class. The script builds a `.bundle` with `swiftc` (no Xcode
project needed) and installs it in the folder above. Turn on developer mode and restart Notcholino to load it. The example in
`extensions/hello` shows a page, a settings view, and a button that asks Notchy's AI for a joke.

## Getting an extension in the store

Extensions are in the store next to plugins, under your own name. You do not upload anything: you open a pull request that adds
your source to `community/extensions/<id>/`, the maintainer reviews it, and the project builds and publishes it. Read
[community/README.md](../community/README.md) for the process, what is checked and why. Extensions that come from the store load
without developer mode (they were reviewed and built by the project); developer mode is only for ones you build yourself.
