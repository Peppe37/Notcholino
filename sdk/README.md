# The Notcholino SDK

Make a plugin or an extension in a project of your own, try it without the app, and send it to the store when it is ready.

- A **plugin** is a button in the Control Center. You describe its options, the app draws them.
- An **extension** has a page of its own in the notch, which you draw with SwiftUI or AppKit.

You need macOS 14 or later and Xcode, opened at least once and selected (`xcode-select -p` should print a path inside `Xcode.app`).

## Start

```sh
git clone --depth 1 https://github.com/Peppe37/Notcholino.git
cd Notcholino
swift run notcholino new extension weather Weather ~/Code
```

`weather` is the id (2 to 24 lowercase letters and digits), `Weather` the name. Write `plugin` in place of `extension` for a button. You only need the clone for this step: the new project gets the SDK by itself.

```sh
cd ~/Code/Weather
swift run notcholino check       # does it load, and what would the app show
swift run notcholino preview     # see an extension's page, or a plugin's own panel, in a window
swift run notcholino install     # put it where Notcholino loads it, then quit and reopen the app
```

For a plugin, `check` can also press its options: `swift run notcholino check add add reset` (`tap` is a click on the button).
An extension you build yourself loads only with **Developer mode** on, in Settings → Add functions → For developers.

## What is in the project

| File | What it is |
| --- | --- |
| `Sources/<Name>/` | Your code. Any number of Swift files, all in this folder. |
| `plugin.json` | Name, version, and everything its page in the store shows. |
| `CHANGELOG.md` | A section for each version. |
| `media/` | At least one picture, PNG or JPEG, under 600 KB. |

What you can do is in the two guides: [plugins](../plugins/GUIDE.md) and [extensions](../extensions/GUIDE.md). Keep the `#if canImport(NotcholinoSDK)` around the import: the store builds your source together with the API, without the package.

## Send it to the store

Fork Notcholino, clone your fork, and from your project:

```sh
swift run notcholino share ~/Code/Notcholino
```

It copies what the store needs into `community/`, and runs the same check as the pull request. Then commit and open the pull request. [community/README.md](../community/README.md) says what is reviewed and why.

## Good to know

- Only Swift files directly in `Sources/<Name>/` are sent to the store, and it takes no other packages: what you publish must be readable in full.
- The SDK is part of this repository, so what you make with it is under the [GPL-3.0](../LICENSE), like the app.
- To change the SDK itself, set `NOTCHOLINO_SDK=/path/to/your/clone` before `notcholino new`, and the project uses that.
