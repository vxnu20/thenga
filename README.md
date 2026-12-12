<p align="center">
  <img src="Assets/AppIcon.appiconset/icon_256x256.png" width="128" alt="Thenga icon">
</p>

<h1 align="center">Thenga</h1>

<p align="center">
  A native macOS English ⇄ Malayalam dictionary that lives in your menu bar.<br>
  <b>59,040 words · 192,309 meanings · works offline</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-blue" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Apple%20silicon-arm64-lightgrey" alt="Apple silicon">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/vxnu20/thenga" alt="MIT License"></a>
</p>

---

## Features

- **Fast search.** Search English words as you type. Type Malayalam (മലയാളം) to find the English words for it.
- **Look up any selection.** Select a word in any app and press **⌃⌥D**. A floating popup shows its meaning next to the pointer. You can change the shortcut in Settings.
- **Services menu.** Right-click selected text › Services › **Look Up in Thenga**.
- **Menu bar app.** Closing the window tucks Thenga into the menu bar and removes its Dock icon. Click the menu bar icon for a quick-search popover.
- **Native design.** Liquid Glass on macOS 26+.
- **Word details.** Meanings are grouped by part of speech; click a meaning to copy it. Also includes pronunciation, favourites, recent history, related phrases and idioms, and a word of the day.
- **Light on resources.** Lookups use an indexed, read-only SQLite database. Idle CPU is effectively 0%.

## Requirements

- macOS 15 Sequoia or later
- Apple silicon

## Install

Download the latest `Thenga.dmg` from [Releases](../../releases) and drag **Thenga** into **Applications**.

> If the build isn't notarized, macOS will block it the first time you open it. Go to **System Settings › Privacy & Security** and click **Open Anyway**.

To use the **⌃⌥D** selection lookup, allow Thenga in **System Settings › Privacy & Security › Accessibility**. Thenga uses this permission only to read the text you've selected when you press the shortcut.

## License

The source code is released under the [MIT License](LICENSE).

The dictionary data in `Resources/thenga.db` is derived from [Olam](https://olam.in) and is available under the [Open Database License (ODbL) v1.0](https://opendatacommons.org/licenses/odbl/1-0/). It is not covered by the MIT License (see [DATA_LICENSE](DATA_LICENSE)).
