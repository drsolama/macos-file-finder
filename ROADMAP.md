# macOS File Finder

A desktop search tool for finding files on a Mac quickly. It indexes user-selected folders in the background and updates results as the user types, with filters that help narrow large result sets.

## Product goals

- Make local file search responsive and easy to refine.
- Give users control over which folders are indexed and how the index is managed.
- Keep indexing status visible and behave predictably when permissions or folders change.

## Version roadmap

### Version 0.1 — Filename search

- Offer first-run setup to choose folders for indexing.
- Request macOS permissions only when needed and explain why they are required.
- Build a local index of file names, paths, extensions, and modification times.
- Search as the user types and rank exact or prefix matches ahead of weaker matches.
- Open a result or reveal its location in Finder.
- Show indexing progress, pause/resume controls, and a way to rebuild the index.
- Exclude system and hidden folders by default.

### Version 0.2 — Filters and previews

- Filter by file type, folder, and modified date.
- Add quick preview for supported file types and show file metadata.
- Support include and exclude rules for selected folders.
- Refresh changed files incrementally and report when a folder cannot be reached.
- Add keyboard navigation and shortcuts for opening results.

### Version 1.0 — Search refinements

- Add optional content search for supported document types, with clear controls over what is indexed.
- Add saved searches and recent queries stored locally.
- Improve typo tolerance, ranking, and query syntax for filters.
- Add index size information, retention controls, and a command to clear indexed data.
- Improve accessibility and performance on large folders.

### Version 2.0 — Power-user tools

- Add customizable ranking and keyboard-first workflows.
- Add smart collections and duplicate-file discovery as opt-in features.
- Explore Finder services or global shortcuts.
- Offer export/import of search settings without exporting indexed file contents by default.

## Typical workflow

Choose folders during setup, wait for the initial scan, then type a filename or refine results with filters. Open a result directly or reveal it in Finder. Search remains local and should continue to provide available results while a selected folder is offline.

## Privacy and performance

Index only the information needed for enabled search features. Content indexing should be opt-in and easy to disable. Make background activity and index storage visible, and avoid scanning locations the user did not select.
