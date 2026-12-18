import SwiftUI

@MainActor
final class Workspace: ObservableObject {
  @Published var folders = [Folder]()
  @Published var search = Search() {
    didSet {
      if db != nil && search != oldValue { awaitingResults = true }
      refresh()
    }
  }
  @Published private(set) var awaitingResults = false
  @Published var results = [Entry]()
  @Published var selection: String?
  @Published var progress = ""
  @Published var scanning = false
  @Published var paused = false
  @Published var warning: String?
  @Published var previewText: String?
  @Published var exclude = "node_modules, DerivedData"
  @Published var disk = ""
  @Published private(set) var demo = false
  private var db: FileIndex?
  private var lookup: Task<Void, Never>?
  private var traversal: Task<Void, Never>?
  private var lastRefresh = Date.distantPast
  private var offline = [String]()

  var chosen: Entry? { awaitingResults ? nil : results.first { $0.path == selection } }
  var folder: Folder? { folders.first { $0.path == search.root } }

  func connect(demo requested: Bool = false, sampleDirectory: URL? = nil) async {
    guard db == nil else { return }
    do {
      if requested {
        let folder =
          sampleDirectory
          ?? FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
          .appendingPathComponent("FileFinder-" + UUID().uuidString)
        let sample = try SampleLibrary(in: folder)
        let index = try FileIndex(file: sample.index)
        for root in sample.roots { try await index.add(root) }
        demo = true
        db = index
        search.text = "project"
      } else {
        exclude = UserDefaults.standard.string(forKey: "finder.exclusions") ?? exclude
        db = try FileIndex(file: FileIndex.location())
      }
      await reload()
      rebuild()
    } catch { warning = error.localizedDescription }
  }

  private func reload() async {
    guard let db else { return }
    do {
      folders = try await db.folders()
      let size = ["", "-wal", "-shm"].reduce(Int64(0)) { sum, suffix in
        let url = URL(fileURLWithPath: db.file.path + suffix)
        let n = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        return sum + Int64(n ?? 0)
      }
      disk = fileSize(size)
      refresh()
    } catch { warning = error.localizedDescription }
  }

  func refresh() {
    lookup?.cancel()
    let filter = search
    guard let db else { return }
    lookup = Task {
      do {
        try await Task.sleep(for: .milliseconds(130))
        let matches = try await db.find(filter)
        try Task.checkCancellation()
        results = matches
        awaitingResults = false
        if !matches.contains(where: { $0.path == selection }) { selection = matches.first?.path }
        previewText = nil
      } catch is CancellationError {} catch {
        guard !Task.isCancelled else { return }
        results = []
        selection = nil
        awaitingResults = false
        warning = error.localizedDescription
      }
    }
  }

  func leaveDemo() {
    guard demo, !scanning else { return }
    lookup?.cancel()
    demo = false
    awaitingResults = false
    db = nil
    search = Search()
    results = []
    selection = nil
    folders = []
    previewText = nil
    warning = nil
    disk = ""
    exclude = "node_modules, DerivedData"
    Task { await connect() }
  }

  func add() {
    guard let db, !scanning else { return }
    let picker = NSOpenPanel()
    picker.canChooseFiles = false
    picker.canChooseDirectories = true
    picker.allowsMultipleSelection = true
    picker.message = "Allow access to index names and file metadata inside the selected folders."
    picker.prompt = "Index folders"
    guard picker.runModal() == .OK else { return }
    let urls = picker.urls
    Task {
      var issues = [String]()
      for url in urls {
        do { try await db.add(url) } catch { issues.append(error.localizedDescription) }
      }
      await reload()
      rebuild()
      if !issues.isEmpty { warning = issues.joined(separator: "\n") }
    }
  }

  func forget(_ path: String?) {
    guard let db, !scanning else { return }
    let alert = NSAlert()
    alert.messageText =
      path == nil
      ? "Clear the entire index?"
      : "Remove this folder from the index?"
    alert.informativeText = "Only local search records are removed. Your files stay where they are."
    alert.addButton(withTitle: "Cancel")
    alert.addButton(withTitle: "Remove").hasDestructiveAction = true
    guard alert.runModal() == .alertSecondButtonReturn else { return }
    Task {
      do {
        if let path { try await db.remove(path) } else { try await db.clear() }
        warning = nil
        search = Search()
        await reload()
      } catch { warning = error.localizedDescription }
    }
  }

  func rebuild() {
    guard !scanning, let db, !folders.isEmpty else { return }
    scanning = true
    paused = false
    warning = nil
    offline.removeAll()
    lastRefresh = Date.distantPast
    if !demo { UserDefaults.standard.set(exclude, forKey: "finder.exclusions") }
    let ignored = Set(exclude.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
    let locations = folders
    traversal = Task.detached(priority: .utility) { [weak self] in
      for folder in locations {
        if Task.isCancelled { break }
        do {
          try await Scanner.scan(folder: folder.path, excluding: ignored, into: db) {
            [weak self] n in
            guard let self else { throw CancellationError() }
            try await self.checkpoint(folder.name, count: n)
          }
        } catch is CancellationError { break } catch {
          await self?.report(error.localizedDescription)
        }
      }
      await self?.completed()
    }
  }

  private func report(_ message: String) { offline.append(message) }

  private func checkpoint(_ name: String, count: Int) async throws {
    progress = name + " · " + fileCount(count)
    if Date().timeIntervalSince(lastRefresh) > 1 {
      lastRefresh = Date()
      await reload()
    }
    while paused { try await Task.sleep(for: .milliseconds(150)) }
    try Task.checkCancellation()
  }

  private func completed() async {
    scanning = false
    paused = false
    progress = ""
    if !offline.isEmpty { warning = offline.joined(separator: "\n") }
    await reload()
  }

  func stop() { traversal?.cancel() }

  private func accessible(_ entry: Entry) -> Bool {
    let path = entry.url.resolvingSymlinksInPath().path
    // The directory enumerator can return /private/var for a root stored under /var.
    // Normalize that alias, but still refuse a file or ancestor replaced with a symlink.
    if path != entry.url.standardizedFileURL.path
      || !folders.contains(where: { path.hasPrefix($0.path + "/") })
      || (try? entry.url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) != true
    {
      warning = "This file is unavailable or has moved. Reconnect its folder or refresh the index."
      return false
    }
    return true
  }

  func submitSearch() {
    // Return pressed during debounce must never open the previous query's selection.
    let requested = search
    Task {
      await lookup?.value
      guard search == requested else { return }
      open(reveal: false)
    }
  }

  func open(reveal: Bool) {
    guard let item = chosen, accessible(item) else { return }
    if reveal {
      NSWorkspace.shared.activateFileViewerSelecting([item.url])
    } else if !NSWorkspace.shared.open(item.url) {
      warning = "macOS could not open this file."
    }
  }

  func readPreview() {
    guard let item = chosen, accessible(item) else { return }
    do {
      let handle = try FileHandle(forReadingFrom: item.url)
      defer { try? handle.close() }
      let bytes = try handle.read(upToCount: 4096) ?? Data()
      previewText =
        bytes.isEmpty ? "Empty file" : String(decoding: bytes, as: UTF8.self)
    } catch {
      warning = "Preview unavailable. Check access to this file."
    }
  }
}
