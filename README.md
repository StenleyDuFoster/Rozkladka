# Rozkladka

A macOS menu bar utility that fixes text typed with the wrong keyboard layout. Type `ghbdsn` in the US layout and press **Control–Command–R** to get `привіт` and continue typing in Ukrainian – PC. macOS also includes a Ukrainian layout with different positions for `і` and `и`.

## Use

1. Enable at least two keyboard layouts under System Settings → Keyboard → Text Input → Edit.
2. Move Rozkladka to Applications and open it. The welcome window explains the shortcut, context menu, and Accessibility permission. You can turn on **Open Rozkladka at login** there. Enable Rozkladka under Privacy & Security → Accessibility to use the hotkey.
3. In an editable field, select text or put the caret after the word to fix. Press **Control–Command–R**. If several target layouts are enabled, pick one from the preview menu.

Press the shortcut before changing the keyboard layout manually. Without a selection, Rozkladka corrects the previous whitespace-delimited token on the same line, including punctuation. The status menu shows the result or the reason a correction could not run.

### Settings

- **Keyboard shortcut** lets you record a combination that includes Control or Command. Escape cancels recording. If registration fails, the previous shortcut is kept. Reset restores Control–Command–R. The shortcut is bound to the physical key and uses its ABC label, regardless of the active input layout. Press it while Settings is open to see whether Rozkladka receives it.
- **Preferred layouts** lets you choose which enabled variant to use for a language, such as Ukrainian – PC for Ukrainian or Dvorak for English. The preference filters correction targets and uses the active macOS input source to interpret what you typed. Choose **All enabled layouts** to see every variant again. Rozkladka falls back to enabled variants if a saved layout is disabled.
- **Startup** lets you change whether Rozkladka opens in the menu bar after you sign in. The menu bar item also offers **How Rozkladka Works…** to reopen the welcome window.
- The interface follows the app’s macOS language preferences. English, Ukrainian, and Russian are included.

### Right-click a selection

Select text in an editable area, then choose **Services → Fix Keyboard Layout** from the contextual menu or the app’s Services menu. macOS shows the service in apps that can send and replace selected text. If disabled, enable the service in System Settings → Keyboard → Keyboard Shortcuts → Services.

Set a **Target layout** under **Right-click to correct** to apply that layout directly from the context menu. With the chooser setting, Rozkladka uses the same preferred-layout rules as the shortcut.

The Services action receives only the selected text through a system-provided pasteboard. It can run independently of the Accessibility permission used for the keyboard shortcut. Rozkladka does not monitor typing, use the general clipboard, store text history, or send text over the network. The hotkey skips password fields and multi-selections. Compatibility varies across browsers, editors, and terminals.

## Layout coverage

The app reads the enabled macOS layouts and uses their key codes and modifier layers. This includes custom keyboard layouts that expose macOS Unicode layout data. Input methods with composition or candidate selection, such as Japanese Kana–Kanji and Chinese Pinyin, require a different conversion mechanism. Text alone cannot recover dead-key sequences, and a target with competing interpretations is skipped. Whitespace and characters without a direct source mapping, such as pasted emoji, are preserved.

## Build and verify

macOS 13 or later for running the app. A Swift 6 macOS toolchain from Xcode or Command Line Tools is required for building.

```sh
swift run RozkladkaChecks
Scripts/package.sh 0.2.1
```

The packaging script produces a universal Apple silicon and Intel ZIP in `dist/`. For a local build, extract it, move `Rozkladka.app` to `/Applications`, then launch it from Finder. Grant Accessibility access to the copy you actually run. Local packages are ad-hoc signed. If macOS stops recognizing a rebuilt local app, remove its old Accessibility entry and add the current app again.

Automated checks use real macOS layouts and cover case, ambiguity, UTF-16 ranges, layout preferences, and localization keys. For a GUI smoke test, enable US and Ukrainian – PC, then open a plain-text TextEdit document and verify:

- Type `ghbdsn`, press the shortcut, and confirm `привіт` and the Ukrainian input source.
- Type or paste `GhBdsn 🌍` in a sentence while US is active, select that fragment, and verify only the selection changes.
- Type `ghbdsn  ` with two trailing spaces and verify the spaces and caret position after correction.
- With three enabled layouts, dismiss the preview with Escape and confirm the text and input source are untouched.
- Record a new shortcut, use it in TextEdit, and reset it from Settings.
- Enable both Ukrainian variants, choose Ukrainian – PC in Settings, and confirm the other Ukrainian variant is excluded from correction targets.
- In TextEdit, right-click selected text and run **Services → Fix Keyboard Layout**.

## Publish on GitHub and Homebrew

Push this repository to GitHub. It includes a macOS CI workflow that runs the conversion checks and verifies the universal packaging and cask template.

Build the binary you intend to distribute. To provide a release that passes Gatekeeper under standard settings, set your Developer ID Application identity and a notarytool keychain profile. Developer ID signing and notarization use Apple Developer Program credentials. The app can be distributed directly through GitHub Releases.

```sh
SIGN_IDENTITY='Developer ID Application: YOUR NAME (TEAMID)' \
NOTARY_PROFILE='your-notary-profile' \
Scripts/package.sh 0.2.1
```

Use a new version for each changed release ZIP. Publish tag `v0.2.1` and upload both `dist/Rozkladka-0.2.1.zip` and its `.sha256` file to that GitHub Release. Create a separate GitHub repository called `homebrew-tap`, then generate its cask against the **exact uploaded ZIP**:

```sh
mkdir -p ../homebrew-tap/Casks
Scripts/render-cask.sh StenleyDuFoster/Rozkladka 0.2.1 dist/Rozkladka-0.2.1.zip \
  > ../homebrew-tap/Casks/rozkladka.rb
```

Commit and push the cask. Users can then run:

```sh
brew install --cask StenleyDuFoster/tap/rozkladka
```

The generated cask pins the release checksum. Gatekeeper still applies to binaries delivered through Homebrew. Developers can build directly from source while public notarized packages are unavailable.
