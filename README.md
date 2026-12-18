# macOS File Finder

Search filenames across folders you select on your Mac. A local SQLite index keeps matches available while a drive is disconnected. No account or indexing service is required.

![Folder filters, live filename results and actions to preview, reveal and open](docs/preview.png)

## Run

Use macOS 14+ and Xcode Command Line Tools with Swift 5.9 or newer.

```sh
make test
make run
```

`make app` creates a locally signed `build/FileFinder.app` and ZIP for the current Mac. This is an ad-hoc build without Apple notarization. The test suite creates isolated folders, an index and a simulated offline drive. `make preview` renders the indexed demo files in a graphical login session.

## Try the demo

Run `make demo` to search 12 small example files in three temporary folders. It uses a separate SQLite index and leaves your regular folder list and exclusions alone. The sample query `project` finds six files. Filter by `md` to see three, or select **Design** as well to see one. Select a result and press **Preview** to read its text. Choose **Exit demo** to switch to your regular index and select your own folders.

## Search

1. Choose folders with **⌘O**. macOS may request access to the selected locations. Only pick folders you want indexed. Adding overlapping roots is blocked.
2. Start typing with **⌘F**. Enter an extension with or without a dot, choose a time range or restrict results to a folder. Search ignores case and diacritics. Exact names come first, followed by prefixes and substrings. Within each group, recent files come first. Refine the query to narrow the first 250 hits.
3. Select a row with a click or the arrow keys. Double-click to open it. Right-click for Open and Reveal in Finder. Press **Return** to open or **⌘↩** to reveal in Finder. The Preview button reads up to 4 KiB from selected text files on demand. Preview text stays out of the database.
4. **⌘R** refreshes locations. Use Pause, Resume or Stop during a scan. The gear menu lets you exclude exact names separated by commas or clear the index. Removing a location only removes its search records.

## Index behavior

The app scans at launch and every five minutes while the window is open. It walks each selected directory, batches updates, and removes stale records after a complete traversal. If permissions change, a scan stops or a volume disappears, some cached records may be stale. Restore access and rebuild. Search remains available during scans.

The database in `~/Library/Application Support/Local File Finder/` contains folder and file paths, normalized filenames, extensions, sizes and modification times. It is local and unencrypted. Hidden items, symlinks, packages and common system directories are skipped. The default name exclusions are `node_modules` and `DerivedData`. The app does not request Full Disk Access. Metadata on large or network volumes can take time to enumerate.

[Roadmap](ROADMAP.md) · [MIT license](LICENSE)
