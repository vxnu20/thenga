<p align="center">
  <img src="Assets/AppIcon.appiconset/icon_256x256.png" width="128" alt="Thenga icon">
</p>

<h1 align="center">Thenga</h1>

<p align="center">
  A native macOS English ⇄ Malayalam dictionary that lives in your menu bar.<br>
  <b>59,040 words · 192,309 meanings · works offline</b>
</p>

---

## Features

- **Fast search.** Search English words as you type. Type Malayalam (മലയാളം) to find the English words for it.
- **Look up any selection.** Select a word in any app and press **⌃⌥D**. A floating popup shows its meaning next to the pointer. It understands word endings (*running → run*, *studies → study*), ignores surrounding punctuation and suggests close matches. You can change the shortcut in Settings.
- **Services menu.** Right-click selected text › Services › **Look Up in Thenga**. This works without any permissions.
- **Menu bar app.** Closing the window tucks Thenga into the menu bar and removes its Dock icon (minimise works as usual, into the Dock). Click the menu bar icon for a quick-search popover.
- **Native design.** Liquid Glass on macOS 26+, smooth transitions, meanings that animate in one after another, and SF Symbol effects.
- **Word details.** Meanings are grouped by part of speech; click a meaning to copy it. Also includes pronunciation, favourites, recent history, related phrases and idioms, and a word of the day.
- **Light on resources.** No timers or polling. The global hotkey is event driven, views are released while hidden, and lookups use an indexed, read-only SQLite database. Idle CPU is effectively 0%.

## Requirements

- macOS 15 Sequoia or later
- Apple silicon (Intel builds are possible with a universal build; see below)

## Install

Download the latest `Thenga.dmg` from [Releases](../../releases) and drag **Thenga** into **Applications**.

> If the build isn't notarized, macOS will block it the first time you open it. Go to **System Settings › Privacy & Security** and click **Open Anyway**.

To use the **⌃⌥D** selection lookup, allow Thenga in **System Settings › Privacy & Security › Accessibility**. Thenga uses this permission only to read the text you've selected when you press the shortcut.

## Build from source

You need Xcode 26 or later (the full Xcode app; the Command Line Tools alone can't compile the SwiftUI macros).

```sh
git clone https://github.com/vxnu20/thenga.git
cd thenga
scripts/build_app.sh             # builds build/Thenga.app
scripts/build_app.sh --install   # also installs to /Applications and registers the Service
scripts/make_dmg.sh              # builds build/Thenga-<version>.dmg for distribution
```

Command-line lookup, handy for testing:

```sh
build/Thenga.app/Contents/MacOS/Thenga --lookup running
```

### Regenerating the dictionary

`Resources/thenga.db` is prebuilt. To regenerate it from an Olam source database (a `dictionary(english, type, malayalam)` table):

```sh
scripts/build_db.sh path/to/olam.db
```

This produces normalised `words` and `senses` tables, with indexes for English prefix search and Malayalam reverse lookup.

## Project layout

```
Sources/Thenga/
  AppDelegate.swift      app lifecycle, window, menu bar item, hotkey, Services
  Dictionary.swift       SQLite access, search, inflection handling
  AppModel.swift         shared state, history, favourites, settings
  MainView.swift         sidebar + welcome screen
  WordDetailView.swift   word page
  QuickLookupView.swift  compact lookup used by the popup and the menu bar
  LookupPanel.swift      floating, non-activating selection popup
  SelectionReader.swift  reads selected text (Accessibility API, ⌘C fallback)
  HotKey.swift           global hotkey (Carbon)
Resources/               Info.plist, thenga.db
Assets/                  app and menu bar icons
scripts/                 build_app.sh, build_db.sh, make_dmg.sh
```

## Notes

- Development builds are ad-hoc signed, so macOS asks for the Accessibility permission again after every rebuild. Remove the old Thenga entry and add it again.
- **Open at login** works best when the app is in `/Applications`.

## License

The source code is released under the [MIT License](LICENSE).

The dictionary data in `Resources/thenga.db` is derived from [Olam](https://olam.in) and is available under the [Open Database License (ODbL) v1.0](https://opendatacommons.org/licenses/odbl/1-0/). It is not covered by the MIT License (see [DATA_LICENSE](DATA_LICENSE)).
