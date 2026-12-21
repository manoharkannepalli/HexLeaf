<img src="docs/HexLeaf.png" alt="HexLeaf icon" width="96" align="right">

# HexLeaf

A free, native macOS text editor with the classic tabbed workflow of Notepad++. Edit notes and code, search a folder with regular expressions, and pick up unsaved tabs after a restart. Built in Swift with AppKit and TextKit. No account, browser runtime or third-party packages required.

**[Download installer](https://github.com/manoharkannepalli/HexLeaf/releases/download/v0.8.0/HexLeaf.pkg)** · [Download app ZIP](https://github.com/manoharkannepalli/HexLeaf/releases/download/v0.8.0/HexLeaf.zip) · [Release notes and checksums](https://github.com/manoharkannepalli/HexLeaf/releases/tag/v0.8.0) · [Build from source](#build-and-test)

> **Upgrading from 0.5.0 or earlier?** Save every important tab to a file and quit the old app first. HexLeaf 0.5.1 starts a separate session and cannot reopen older encrypted drafts. It keeps new recovery copies **unencrypted** in your local app container. No recovery key or Keychain password is required.

## Version 0.8.0

| Task | How to use it |
| --- | --- |
| Navigate | ⇧⌘P opens the command palette. ⌘P searches open tabs. Filter with text, use the arrow keys and press Return. Search → Function List recognizes common declarations in files up to 2 MiB. |
| Navigate visually | Enable View → Minimap and click or drag to jump. Double-click a row in Vertical Tabs to switch. On the horizontal strip, middle-click closes a tab and double-clicking empty space opens one. Right-click for labels and colors. Cursor and scroll positions restore with the session. |
| Arrange the workspace | Drag files or folders onto the editor. View offers current-line highlighting, toolbar button visibility, Always on Top and Focus Width for distraction-free mode. |
| Repeat edits | Choose Edit → Record Macro, make text edits in one tab, then choose it again to stop. Play Macro repeats those edits relative to the cursor. The recording stays in memory. It supports up to 500 edits and 65,536 UTF-16 units of inserted text. Playback is limited to 2,097,152 units in the target document. |
| Save snippets | Select text, use Edit → Save Selection as Snippet, then assign the Insert command in HexLeaf → Keyboard Shortcuts. Use Snippets to insert or Edit → Manage Snippets to remove. Snippets are stored unencrypted in preferences. |
| Inspect files | File → Open Large File reads 32 KiB UTF-8 pages. Jump by byte offset. A split multibyte character can appear as a replacement character at a page boundary. Follow Log refreshes the final page every second, including after truncation. Hex Viewer reads 4 KiB pages. All three are read-only. Files of 8 MiB or more prompt before normal editing. |
| Inspect data | Tools → JSON Tree displays indented keys and array indices. Validate JSON is under Edit. Decode JWT shows unverified header and claims locally. It does not verify signatures. The color picker displays HEX and RGB in its title. |
| Convert data | Tools converts CSV with unique headers to JSON strings, flat JSON object arrays to CSV, CSV to Markdown tables, six-digit HEX to RGB and back, and the five basic HTML escapes. Select up to 512 KiB or use the entire tab. CSV values are preserved, including formula-like text. Inspect untrusted values before opening in a spreadsheet. |
| Search | Search → Regex Playground highlights up to 2,000 matches on a copy of the selection or document. Highlight Duplicate Lines marks repeated nonempty lines until the selection changes. |
| Check for updates | HexLeaf → Check for Updates shows the installed version and opens GitHub releases in your browser for manual comparison. |

### Privacy and history

- ⇧⌘N opens a private tab. It skips HexLeaf recovery, file versions, snippet creation, macro recording and clipboard history. Quit prompts for unsaved private edits. A crash loses them. Explicit saves and system clipboard copies can persist outside the app.
- File → Read Only locks editing and saving in that tab. It does not change disk permissions.
- Both histories default to off. Enable them in HexLeaf → History Settings. Clipboard history retains up to 20 copies or cuts made in regular tabs, in memory only. Auto-clear runs after inactivity in minutes. Zero disables expiry. Clearing history leaves the system clipboard alone.
- File history keeps unencrypted pre-save copies for existing files up to 2 MiB, with five copies per path and 25 overall. File → File History opens a version in a new private tab. Save it explicitly to restore. Clearing all versions is separate from disabling future snapshots.

## Version 0.7.0

| Task | How to use it |
| --- | --- |
| Work across files | Open a folder with ⇧⌘O. Double-click items in the sidebar. Use View → Split Editor or Compare Tabs for two open files. Choose Single Pane to finish. |
| Edit multiple places | Select text and press ⇧⌘E to add the next match. ⌥⌘-click adds a cursor, ⌥-drag selects columns and Escape returns to one cursor. |
| Finish a word | Type at least three letters at the end of a line and press Tab to accept a suggestion from this document. Use ⌘/ for manual completion. |
| Manage tabs | Right-click to pin, drag within a group to reorder, or press ⇧⌘T to reopen a closed file. Discarded edits stay discarded. File → Open Recent lists recent files. |
| Check disk changes | When HexLeaf reports a change, save important edits separately before using File → Reload from Disk. |
| Adjust the editor | Use ⌘, for fonts, themes, indentation and recovery timing. HexLeaf → Keyboard Shortcuts lets you reassign commands. View → Show Hidden Characters reveals whitespace. ⇧⌘I toggles Distraction Free. |
| Preview data | View → Markdown Preview renders basic formatting locally. CSV Table displays quoted fields and multiline values. Previews accept up to 2 MiB. Comparison accepts up to 2 MiB and 5,000 lines combined. |
| Transform text | Select text or use the whole document in Tools. Format or validate XML, format common SQL clauses, encode or decode Base64 and URL components, insert a UUID, convert Unix timestamps, trim spaces, remove empty lines or change case. |

## Version 0.6.0


| Feature | How to use it |
| --- | --- |
| Paired delimiters | Type an opening bracket or straight quote to insert its partner. Wrap selected text or use Backspace inside an empty pair. |
| Indentation | Return copies leading whitespace. After an opener or a Python colon, it adds four spaces or continues tabs. |
| Occurrences | Select text to highlight exact matches in green. Limited to 512 UTF-16 units and the first 5,000 non-overlapping matches. |
| Dark mode | Choose View → Dark Mode. HexLeaf remembers the setting. |
| Code folding | Option-click a line number or use ⌥⌘[ to toggle a multiline bracketed block. Click the orange marker to expand. ⌥⌘] expands all. |
| Bookmarks | Click a line number or press ⌘B. Use ⌘J for next and ⇧⌘B for previous. Marks reopen with your session. |
| JSON | Edit → Validate JSON checks syntax. Edit → Format JSON (⇧⌘J) uses two spaces and preserves key order, repeated keys and number spelling. |
| Remove duplicates | Edit → Remove Duplicate Lines keeps the first copy of each exact line in its original order. |

JSON tools use the selection or the entire tab, with a 4 MiB input and 128-level nesting limit. Duplicate removal uses complete selected lines or the whole tab, up to 4,194,304 UTF-16 units. Undo either edit with ⌘Z.

Folding recognizes paired braces, parentheses and square brackets up to two million UTF-16 units. It uses simple quote and comment rules. It does not parse indentation-only blocks or all language-specific strings. Editing or navigating into hidden text expands folds. Saving always includes hidden lines.

## Install


Version 0.8.0 is a development preview for macOS 13 or later. The universal app contains Apple Silicon and Intel binaries. Tested on Apple Silicon. Intel hardware is unverified.

> **Before installing** — The app is ad hoc signed. The installer is unsigned and the release is not Apple-notarized. macOS may block downloaded copies. If that happens, use the source build below. Keep your Mac's security settings enabled.

1. Choose **HexLeaf.pkg** under [release assets](https://github.com/manoharkannepalli/HexLeaf/releases/tag/v0.8.0). GitHub's automatic “Source code” archives are for developers.
2. Double-click the package and follow the Installer prompts. Alternatively, unzip **HexLeaf.zip** and drag **HexLeaf.app** to Applications. You only need one download.
3. Open **Applications → HexLeaf**. No developer tools are needed for a packaged install.
4. Press ⌘N to create a tab. Quit with ⌘Q and reopen the app to restore your tabs.

To verify a download, run `shasum -a 256 ~/Downloads/HexLeaf.pkg` in Terminal, substituting the ZIP filename if needed. Compare the result with **SHA256SUMS.txt** on the release page.

## First five minutes

- **Write a note.** Press ⌘N, type something and press ⌘S to choose the filename and folder. Use ⌘O for existing files.
- **Edit code.** Open a Swift, Python or JavaScript file to see basic syntax highlighting, or select a language in the Language menu. Use ⌘L to jump to a line.
- **Search a project.** Press ⇧⌘F, enter a word, browse to a folder and set Filters to `*.swift;*.txt`. Click Find All, then double-click a result to jump to it.
- **Resume later.** Quit with ⌘Q to keep the session. Closing an individual tab with ⌘W asks what to do with unsaved edits. Save important work to a file even when recovery is on.

## Edit

The classic interface uses a single window with rectangular document tabs. An orange edge marks the active tab. A red disk indicates unsaved edits. Use the toolbar arrows to cycle through documents. Double-click empty tab space to create a new document.

| Action | Shortcut |
| --- | --- |
| New tab, open files, close tab | ⌘N, ⌘O, ⌘W |
| Save, Save As | ⌘S, ⇧⌘S |
| Find, Replace | ⌘F, ⌥⌘F |
| Find in Files | ⇧⌘F |
| Next or previous match | ⌘G, ⇧⌘G |
| Regular expression search and replace | ⌘R |
| Go to line | ⌘L |
| Duplicate or delete line | ⌘D, ⇧⌘D |
| Zoom in, out, reset | ⌘=, ⌘−, ⌘0 |

Use File → Save All for multiple tabs. Edit → Sort Lines sorts the selected lines. View → Word Wrap toggles horizontal scrolling. Language selects basic keyword, comment, number and string coloring. Regular expressions use Foundation syntax and $1-style replacements. Replace All affects the entire current tab.

## Build and test

Install Apple's Command Line Tools with `xcode-select --install`. When installation finishes, run the following in Terminal from a folder where you want a new checkout. If you already downloaded and extracted the source, open that folder in Terminal and skip the first two commands.

```sh
git clone https://github.com/manoharkannepalli/HexLeaf.git
cd HexLeaf
./test.sh
./build.sh
open 'build/HexLeaf.app'
```

The build produces an app, installer and ZIP under `build/`. GitHub Actions also builds and tests on pushes and pull requests. Download the workflow artifact to inspect the outputs before publishing a release.

## Scope

Swift, AppKit and TextKit render native controls and text. No external packages, browser engine or network service. Each open tab holds its document and undo history in memory. Highlighting pauses at 250,000 UTF-16 code units. Large files and complex regular expressions may still block the UI.

UTF-8 and BOM-marked UTF-16 are supported. Uniform LF, CRLF and CR endings are preserved. Mixed endings are best avoided. This early release lacks plugins and full language grammars.

## Session recovery

Quit with ⌘Q or close the window to preserve the open tabs, active document, text selections, language, zoom and wrapping. Closing an individual modified tab with ⌘W still asks whether to save or discard. Save with ⌘S to write the actual document.

After edits the app checkpoints about once per second by default, when switching away and on quit. An abrupt exit may lose recent changes since the last successful checkpoint. Clean files reopen from disk. Unsaved edits open from local drafts even if the original is gone. Undo history is not restored.

HexLeaf saves drafts as plain UTF-8 text in a private folder with owner-only file permissions. Anyone with access to your Mac account may be able to read them. Avoid editing sensitive material if local recovery copies are unsuitable. The app replaces its session index atomically and removes obsolete drafts after successful checkpoints. A failed checkpoint blocks normal quit. Only one running copy can own a session. Run `./smoke.sh` in a Mac desktop session to exercise editing and recovery with isolated temporary data.

## Find in Files

Press ⇧⌘F, enter text, choose a folder with Browse and click Find All. Set Filters to `*` for all filenames or use semicolon-separated patterns such as `*.swift;*.txt`. Choose whether to include subfolders, match case or use a regular expression. Double-click a result to select the match in the editor. Use Stop to cancel.

Search runs locally in the background and includes unsaved edits to files in the folder. Untitled tabs have no folder and are excluded. Hidden items, symlinks and package contents are excluded. Unreadable files, unsupported encodings, binary data and disk files over 8 MiB are skipped. Results stop at 5,000 matches. The panel never writes to the files it searches.

## Security and upgrades

HexLeaf uses the macOS App Sandbox and Hardened Runtime. Choose files and search folders using Open or Browse. Security-scoped bookmarks let the app request access again on restart. If access expires, reopen the file or use Save As. The app has no network entitlement. Editable documents are limited to 32 MiB when opened, and recovery drafts are limited to 128 MiB each. Regular-expression searches use cooperative cancellation and time budgets of three seconds in a tab and two seconds per file in a folder. Replacement output and match counts are limited.

The new app identifier is `org.hexleaf.localeditor`. Recovery files live in `~/Library/Containers/org.hexleaf.localeditor/Data/Library/Application Support/HexLeaf/Recovery/`. HexLeaf leaves previous recovery folders and Keychain items untouched. If you still need a draft from 0.5.0, open it in [the previous version](https://github.com/manoharkannepalli/HexLeaf/releases/tag/v0.5.0) and save it to a file before upgrading.

## Update or uninstall

Save important files and quit HexLeaf before installing an update. To remove the application, quit and move HexLeaf from Applications to the Trash. The recovery container can remain on disk after uninstalling. Removing it deletes any unsaved tabs stored there.

## Feedback and license

[Report a bug or request a feature](https://github.com/manoharkannepalli/HexLeaf/issues). Include your macOS version, processor type and steps to reproduce. Use sample text and remove private paths, credentials and document contents from reports.

HexLeaf is an independent project, unaffiliated with Notepad++. You may use, modify and share it under the [MIT license](LICENSE).
