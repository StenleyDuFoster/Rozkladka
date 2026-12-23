# Rozkladka

Rozkladka fixes text you typed in the wrong keyboard layout, directly where you typed it. If you meant to write `привіт світ` but got `ghbdsn cdsn`, press **Control–Command–R** to fix it and keep typing. The shortcut corrects the entire active text field or just the fragment you select.

Rozkladka lives in the macOS menu bar and uses the keyboard layouts you already have enabled. It supports English, Ukrainian, and Russian for its interface.

[Download for macOS](https://github.com/StenleyDuFoster/Rozkladka/releases) · [Install with Homebrew](#homebrew) · [How to use it](#how-to-use-it)

## Install

Rozkladka runs on **macOS 13 or later**. The download supports Apple silicon and Intel Macs.

### GitHub Releases

1. Download the `Rozkladka-*.zip` asset from [GitHub Releases](https://github.com/StenleyDuFoster/Rozkladka/releases).
2. Extract it and move **Rozkladka.app** into **Applications**.
3. Open Rozkladka from Applications. The welcome window explains the shortcut, context menu, and permissions.

### Homebrew

```sh
brew tap stenleydufoster/rozkladka https://github.com/StenleyDuFoster/Rozkladka.git
brew install --cask stenleydufoster/rozkladka/rozkladka
```

Open Rozkladka from **Applications** after installation. To update an existing Homebrew installation:

```sh
brew update
brew upgrade --cask stenleydufoster/rozkladka/rozkladka
```

GitHub and Homebrew currently distribute an ad-hoc-signed preview. macOS may ask you to approve the app on first launch. [Opening downloaded apps on macOS](https://support.apple.com/en-us/102445)

### Build from source

Install Xcode or macOS Command Line Tools with Swift 6, then run:

```sh
git clone https://github.com/StenleyDuFoster/Rozkladka.git
cd Rozkladka
Scripts/package.sh
```

Extract the universal ZIP from `dist/`, move the app into **Applications**, and open it.

## How to use it

### Fix the entire field or a selection

1. Enable the layouts you use in **System Settings → Keyboard → Text Input**.
2. In Rozkladka, allow **Accessibility** for the keyboard shortcut. The guide opens the system permission list and shows the copy of Rozkladka you should add.
3. Click inside the editable field and press **Control–Command–R** while the layout you used to type the text is still active. Select a fragment first if you only want to correct that part.
4. If Rozkladka offers multiple targets, pick the intended layout from the preview.

For example, with **ABC** active, type `ghbdsn cdsn` in a text field in TextEdit. Run the shortcut and choose **Ukrainian – PC** if prompted. With the cursor anywhere in that field, Rozkladka changes it to `привіт світ`. If you select only `ghbdsn`, the result is `привіт cdsn`.

### Fix selected text with the right mouse button

Select text in an editable field, right-click it, and choose **Services → Fix Keyboard Layout**. You can also use **Services** in the editor’s app menu. This works without Rozkladka’s Accessibility permission in apps that support returning replacement text through macOS Services.

If you usually correct into one layout, set it as **Target layout** under **Right-click to correct**. The context action then uses that target directly when available.

### Keep your current input layout

By default, Rozkladka switches macOS to the target layout after fixing the text so you can keep typing in it. Turn off **Switch input layout after correction** under **Preferred layouts** if you want to replace the text and keep your current input layout. This applies to both the shortcut and the context menu.

<p><img src="docs/images/settings.png" alt="Rozkladka settings showing Accessibility status, the keyboard shortcut, preferred layouts, and the switch input layout checkbox" width="600"></p>

## Make it yours

| Setting | What it does |
| --- | --- |
| **Keyboard shortcut** | Record a combination with Control or Command. It follows the same physical key across layouts. |
| **Preferred layouts** | Choose a preferred enabled variant for each language, such as Ukrainian – PC or Dvorak. |
| **Custom Layouts** | Copy a system layout and edit individual keys. |
| **Startup** | Open Rozkladka in the menu bar when you sign in to macOS. |

### Create or edit a custom layout

1. Choose **Settings → Custom Layouts…** from the Rozkladka menu bar icon.
2. Copy an enabled system layout or choose an existing custom layout to edit.
3. Give it a name and assign characters in the **unmodified**, **Shift**, **Option**, and **Option + Shift** columns.
4. Save the layout and enable it in **System Settings → Keyboard → Text Input**. If it does not appear yet or macOS still has the old mapping, sign out and back in.

<p><img src="docs/images/custom-layout-editor.png" alt="Rozkladka custom keyboard layout editor with a name field and editable character columns for each key" width="680"></p>

## Compatibility and privacy

Rozkladka remaps characters according to their key positions. It does not translate between languages. It processes text locally when you invoke a correction, keeps no typing history, and skips password fields. Direct macOS keyboard layouts are supported. Composition-based input methods such as Pinyin and Kana–Kanji require a different mechanism.

The shortcut depends on the active editor’s Accessibility support. In web-based editors that expose a selection without an Accessibility replacement action, Rozkladka pastes into the verified selection and restores your clipboard if it has not changed. The right-click command only appears in editors that expose macOS Services in their contextual menu. If Accessibility stops working after replacing an ad-hoc-signed build, remove the old Rozkladka entry and add the current app again under **Privacy & Security → Accessibility**.

## Development

Run `swift run RozkladkaChecks` to check layout conversion, preferences, and localizations. The Homebrew cask is in [Casks/rozkladka.rb](Casks/rozkladka.rb).

Run `swift run RozkladkaUISmoke` from a macOS desktop to exercise the global shortcut against native text controls. See the [UI regression matrix](Tests/UI/README.md) for setup, browser fixtures, and app-specific scenarios.

[Apache License 2.0](LICENSE)
