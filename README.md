# Rozkladka

Rozkladka fixes text typed in the wrong keyboard layout on macOS. With ABC active, type `ghbdsn` and press **⌃⌘R** to get `привіт` using Ukrainian – PC. Rozkladka switches to the target layout so you can keep typing.

## Install

Download the universal [macOS ZIP](https://github.com/StenleyDuFoster/Rozkladka/releases) for Apple silicon and Intel. Unzip it and move `Rozkladka.app` to **Applications**. Rozkladka requires macOS 13 or later.

### Homebrew

```sh
brew tap stenleydufoster/rozkladka https://github.com/StenleyDuFoster/Rozkladka.git
brew install --cask stenleydufoster/rozkladka/rozkladka
```

The current preview build is ad-hoc signed. macOS may require approval on first launch.

## Use

- **Keyboard shortcut.** Enable at least two layouts in macOS. Select text or place the cursor after a word, then press **⌃⌘R** before switching layouts manually. Pick a target if Rozkladka shows a preview. The shortcut reads and replaces text in the active app using Accessibility. The setup guide lets you drag the exact copy of Rozkladka into the macOS permission list.
- **Context menu.** In an editable field, select text and choose **Services → Fix Keyboard Layout**. This works without Accessibility in apps that support macOS text services.
- **Settings.** Click the keyboard icon in the menu bar to change the shortcut, choose a preferred layout for each language, set a target for the context menu, or enable launch at login. The **Accessibility** section shows whether macOS has granted access. The interface is available in English, Ukrainian, and Russian.

### Custom layouts

Open **Settings → Custom Layouts…**. Copy an enabled macOS layout or choose an existing custom layout to edit. The editor works with direct character mappings on the unmodified, Shift, Option, and Option–Shift layers. Save the layout and enable it under **System Settings → Keyboard → Text Input**. If the new or updated layout is missing, sign out and back in.

## Privacy and compatibility

Rozkladka processes text locally when you invoke a correction. It keeps no typing history and skips password fields. It reads keyboard layouts from macOS, including custom layouts that expose Unicode key mappings. Composition-based input methods such as Pinyin and Kana–Kanji are outside the current layout coverage. Whether text can be replaced depends on the active editor.

## Development

Build with Swift 6 using `Scripts/package.sh`. The app ZIP is written to `dist/`. Run `swift run RozkladkaChecks` to check conversion, layout preferences, and localizations.

Licensed under the [Apache License 2.0](LICENSE).
