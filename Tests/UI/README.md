# macOS UI regression matrix

Use scratch documents and drafts with the synthetic values from this matrix. Leave
network-backed drafts unsent. Record the macOS and application versions, actual
text, shortcut or Service status, caret/selection, and PASS, FAIL, BLOCKED, or N/A.

Start with ABC (U.S. also works for the examples) and Ukrainian – PC enabled.
Trigger Control–Command–R, or the configured shortcut, and choose Ukrainian – PC
if offered a menu. Before each test, return to ABC unless the case says otherwise.
Use `ghbdsn cdsn` → `привіт світ` unless another input is listed. Brackets in the
matrix denote the selection, and are omitted from the test data.

## Local browser fixture

Open [fields.html](fields.html) locally in Chrome and Safari. It provides 26 cases
per browser, including search, textarea, telephone, URL, email, password,
readonly, disabled, rich text, multiline, and UTF-16 selection offsets.
Use Prepare → shortcut → Check. Reset before preparing a case again. For the
disabled case, Prepare leaves focus outside the input. Its text must stay unchanged.
W25 records compatibility because sanitized controls and their AX contracts vary.
A fixture PASS compares field contents and, for W14, the bold span. Also check
focus, and verify that the browser did not navigate or submit.

## Native, Electron, IDE, and application-specific fields

| ID | App and field | Steps and expected result |
| --- | --- | --- |
| A01 | TextEdit plain text | Caret between two letters, no selection. Convert the whole document. |
| A02 | TextEdit plain text | `[ghbdsn] cdsn` becomes `привіт cdsn`. |
| A03 | TextEdit plain text | `ghbdsn [ghbdsn]` becomes `ghbdsn привіт`. |
| A04 | TextEdit plain text | Select the second line of a two-line document. Preserve the first line and trailing newline. |
| A05 | TextEdit plain text | `👩🏽‍💻 [ghbdsn] 🌍` becomes `👩🏽‍💻 привіт 🌍`. |
| A06 | TextEdit rich text | Select a bold word surrounded by plain text. Check the bold run and adjacent styles. |
| A07 | TextEdit Find | Enter `ghbdsn` in the search bar. Correct only the query. |
| A08 | TextEdit Replace | Enter `ghbdsn` in Replace With. Correct that field without performing a replacement in the document. |
| A09 | Pages body | Convert a selected word in a formatted paragraph. Preserve text and styles outside the selection. |
| A10 | Pages table | Enter cell edit mode. Correct cell text while leaving neighboring cells unchanged. |
| A11 | Numbers cell | Enter edit mode in a plain text cell. Correct only the cell. |
| A12 | Notes body | Select a word in a scratch note. Preserve the surrounding checklist or paragraph. |
| A13 | Notes search | Correct the query without changing the note body. |
| A14 | Finder search | Correct just the search field. |
| A15 | Finder rename field | Use a disposable file. Correct the selected base name, preserve the extension, then Escape. |
| A16 | Safari address bar | Correct the selected text and check that no navigation occurs. |
| A17 | Chrome omnibox | Correct the whole string and check that no navigation occurs. |
| A18 | Codex composer | Correct the whole multiline draft. Composer updates and nothing sends. |
| A19 | Codex composer | Correct the first word only. Verify undo restores the exact original draft when the editor supports undo. |
| A20 | Codex composer | Select across a line break and around emoji. Preserve unselected characters. |
| A21 | Codex composer | Correct a selection with a plain-text clipboard sentinel. Paste elsewhere afterward and check the sentinel. |
| A22 | Codex composer | Repeat A21 with a copied image or formatted text. Verify the clipboard format and data survive. |
| A23 | Telegram draft | Correct full and partial selections in an unsent synthetic draft. |
| A24 | Telegram search | Correct the query with no effect on the current draft. |
| A25 | Slack draft | Correct a selected word next to formatted content and verify formatting outside the selection. |
| A26 | Slack search | Correct the query without opening a channel or changing a draft. |
| A27 | Discord draft | Correct multiple lines without sending. |
| A28 | VS Code editor | Correct one selected word in an untitled file, then check undo and redo. |
| A29 | VS Code Find | Correct the find query without altering the file. |
| A30 | VS Code multiple cursors | Select separate words using multiselect. Verify no partial or cross-range edit if unsupported. |
| A31 | Android Studio editor | Correct a selection in a scratch file, then check undo. |
| A32 | Android Studio Find | Correct the query without editing the source. |
| A33 | Obsidian source editor | Correct a selected Markdown word while preserving markup outside it. |
| A34 | Obsidian reading view | Select visible text. The shortcut leaves the note unchanged. |
| A35 | Terminal prompt | Use an idle prompt and type synthetic text without Return. Check the visible input and verify nothing executes. |
| A36 | Preview PDF page | Select visible text in a local scratch PDF. The shortcut leaves the document unchanged. |
| A37 | Calculator | Focus the display, invoke the shortcut, and verify the current calculation stays unchanged. |

For an editor with incomplete AX support, record whether full-field and selected
correction work independently. Report a missed correction as a compatibility
failure or an explicit unsupported case. In all editors, an unsupported operation
must preserve the contents and avoid sending or executing the text.

## Entry points and state changes

| ID | Setup and action | Expected result |
| --- | --- | --- |
| S01 | TextEdit, select the first word and run Services → Fix Keyboard Layout | Same output as A02. |
| S02 | TextEdit contextual Services menu with a selection | Action corrects only the selection. |
| S03 | TextEdit Service with preferred Ukrainian – PC target | Converts directly to Ukrainian – PC. |
| S04 | TextEdit Service with Accessibility unavailable | Selection replacement still works when TextEdit supplies a writable Service return. |
| S05 | Trigger the shortcut without Accessibility | App reports the permission requirement. Text, layout, and clipboard stay unchanged. |
| S06 | Enable several compatible targets and cancel the preview with Escape | Text and layout stay unchanged. |
| S07 | Enable several compatible targets and choose Ukrainian – PC | Exact conversion and target layout selected. |
| S08 | Move focus to another editor while a preview is pending, where the OS allows it | No edit is applied to either field. |
| S09 | Change the input source while a preview is pending | A stale correction is rejected if the preview remains open. |
| S10 | Disable automatic layout switching | Correction succeeds and ABC stays active. |
| S11 | Enable automatic layout switching | Correction succeeds and subsequent typing uses the target layout. |
| S12 | Start on Ukrainian – PC with `привіт світ`, choose ABC | Result is `ghbdsn cdsn`. |
| S13 | Use French AZERTY as target for ABC `qaz` | Result is `aqw`. |
| S14 | Use a composition-based source, with synthetic text | No conversion from an unsupported source. |
| S15 | Only one direct layout enabled | Reports no target and preserves contents. |
| S16 | Hold shortcut modifiers through the paste timeout in an editor that uses paste | Reports failure, clipboard remains intact, and no paste occurs. |
| S17 | Invoke twice while one conversion preview is active | At most one edit after accepting the preview. |
| S18 | Record a different shortcut and invoke it from two source layouts | The new physical shortcut works in both layouts and the old one stops triggering correction. |
| S19 | Press the shortcut within Rozkladka Settings | Settings detects the shortcut and does not correct a different app. |
| S20 | Use a custom layout that maps a known physical key to a distinct character | Exact custom remap in the editor and correct target source after switching. |
| S21 | Change the selection during a pending correction, where the OS allows it | No replacement is made at the old or the new selection. |
| S22 | Replace a clipboard sentinel yourself while a paste-backed correction is pending | Your newer clipboard content wins. |
| S23 | Press the shortcut on a whitespace-only field or an emoji-only field | No text mutation and no layout change. |
| S24 | Correct with Accessibility restored after an earlier denied attempt | Next invocation succeeds without restarting the editor. |
| S25 | Try to assign a combination already registered globally by another app | Settings reports a conflict. The previous shortcut still triggers correction. |

## Terminal smoke test

Open the build of Rozkladka you want to test, confirm that it has Accessibility
access, and keep its default Control–Command–R shortcut. With only ABC (or U.S.)
and Ukrainian – PC enabled, run:

```sh
swift run RozkladkaChecks
swift run RozkladkaUISmoke
```

The smoke test needs an active desktop and a terminal allowed to post keyboard
events. It brings a synthetic AppKit window forward, runs the real shortcut, and
checks 14 text, search, secure, and multiline field scenarios. Keep the fixture
in focus until the run ends. Exit code 0 means success, 1 means a failed case,
and 2 means the run was blocked or failed its positive control. Chrome, Safari,
and application-specific scenarios are in the matrix above.
