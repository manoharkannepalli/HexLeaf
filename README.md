<img src="docs/HexLeaf.png" alt="HexLeaf icon" width="96" align="right">

# HexLeaf

A free, native macOS text editor with the classic tabbed workflow of Notepad++. Edit notes and code, search a folder with regular expressions, and pick up unsaved tabs after a restart. Built in Swift with AppKit and TextKit. No account, browser runtime or third-party packages required.

**[Download installer](https://github.com/manoharkannepalli/HexLeaf/releases/download/v0.5.0/HexLeaf.pkg)** · [Download app ZIP](https://github.com/manoharkannepalli/HexLeaf/releases/download/v0.5.0/HexLeaf.zip) · [Release notes and checksums](https://github.com/manoharkannepalli/HexLeaf/releases/tag/v0.5.0) · [Build from source](#build-and-test)

## Install

Version 0.5.0 is a development preview for macOS 13 or later. The universal app contains Apple Silicon and Intel binaries. Tested on Apple Silicon. Intel hardware is unverified.

> **Before installing** — The app is ad hoc signed. The installer is unsigned and the release is not Apple-notarized. macOS may block downloaded copies. If that happens, use the source build below. Keep your Mac's security settings enabled.

1. Choose **HexLeaf.pkg** under [release assets](https://github.com/manoharkannepalli/HexLeaf/releases/tag/v0.5.0). GitHub's automatic “Source code” archives are for developers.
2. Double-click the package and follow the Installer prompts. Alternatively, unzip **HexLeaf.zip** and drag **HexLeaf.app** to Applications. You only need one download.
3. Open **Applications → HexLeaf**. No developer tools are needed for a packaged install.
4. On first launch HexLeaf creates a local Keychain item for draft recovery. After an update, macOS may ask for permission to read it. Only approve a prompt you expect from a build you trust. Never send anyone your password.

To verify a download, run `shasum -a 256 ~/Downloads/HexLeaf.pkg` in Terminal, substituting the ZIP filename if needed. Compare the result with **SHA256SUMS.txt** on the release page.

## First five minutes

- **Write a note.** Press ⌘N, type something and press ⌘S to choose the filename and folder. Use ⌘O for existing files.
- **Edit code.** Open a Swift, Python or JavaScript file to see basic syntax highlighting, or select a language in the Language menu. Use ⌘L to jump to a line.
- **Search a project.** Press ⇧⌘F, enter a word, browse to a folder and set Filters to `*.swift;*.txt`. Click Find All, then double-click a result to jump to it.
- **Resume later.** Quit with ⌘Q to keep the session. Closing an individual tab with ⌘W asks what to do with unsaved edits. Save important work to a file even when recovery is on.

## Edit

The classic light interface uses a single window with rectangular document tabs. An orange edge marks the active tab. A red disk indicates unsaved edits. Use the toolbar arrows to cycle through documents. Double-click empty tab space to create a new document.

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

UTF-8 and BOM-marked UTF-16 are supported. Uniform LF, CRLF and CR endings are preserved. Mixed endings are best avoided. This early release lacks code folding, plugins, macros, multi-cursor editing and full language grammars.

## Session recovery

Quit with ⌘Q or close the window to preserve the open tabs, active document, text selections, language, zoom and wrapping. Closing an individual modified tab with ⌘W still asks whether to save or discard. Save with ⌘S to write the actual document.

After edits the app checkpoints about once per second, when switching away and on quit. An abrupt exit may lose recent changes since the last successful checkpoint. Clean files reopen from disk. Unsaved edits open from local drafts even if the original is gone. Undo history is not restored.

Drafts and the session index are encrypted with AES-GCM using a key in your login Keychain. Keep the key available to recover unsaved work. The app replaces its session index atomically and removes obsolete drafts after successful checkpoints. A failed checkpoint blocks normal quit. Only one running copy can own a session. Run `./smoke.sh` in a Mac desktop session to exercise editing and recovery with isolated temporary data.

## Find in Files

Press ⇧⌘F, enter text, choose a folder with Browse and click Find All. Set Filters to `*` for all filenames or use semicolon-separated patterns such as `*.swift;*.txt`. Choose whether to include subfolders, match case or use a regular expression. Double-click a result to select the match in the editor. Use Stop to cancel.

Search runs locally in the background and includes unsaved edits to files in the folder. Untitled tabs have no folder and are excluded. Hidden items, symlinks and package contents are excluded. Unreadable files, unsupported encodings, binary data and disk files over 8 MiB are skipped. Results stop at 5,000 matches. The panel never writes to the files it searches.

## Security and upgrades

HexLeaf uses the macOS App Sandbox and Hardened Runtime. Choose files and search folders using Open or Browse. Security-scoped bookmarks let the app request access again on restart. If access expires, reopen the file or use Save As. The app has no network entitlement. Documents are limited to 32 MiB when opened, and recovery drafts are limited to 128 MiB each. Regular-expression searches use cooperative cancellation and time budgets of three seconds in a tab and two seconds per file in a folder. Replacement output and match counts are limited.

The internal bundle identifier and sandbox recovery path retain the original SprigText++ identity. Before switching from unsandboxed versions 0.4 and earlier, save your work and quit the old app. Its plaintext recovery directory stays outside the sandbox and is not automatically imported or removed. Earlier versions may also have stored a search pattern in preferences. Local ad hoc builds can trigger Keychain prompts after updates. The app encrypts its own recovery files, not the documents you save.

## Update or uninstall

Save important files and quit HexLeaf before installing an update. To remove the application, quit and move HexLeaf from Applications to the Trash. This leaves the Keychain item and recovery container in place. Removing either can prevent recovery of unsaved work.

## Feedback and license

[Report a bug or request a feature](https://github.com/manoharkannepalli/HexLeaf/issues). Include your macOS version, processor type and steps to reproduce. Use sample text and remove private paths, credentials and document contents from reports.

HexLeaf is an independent project, unaffiliated with Notepad++. You may use, modify and share it under the [MIT license](LICENSE).
