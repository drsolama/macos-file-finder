import Foundation

enum Scanner {
  static func canIndex(_ root: URL) -> Bool {
    guard root.path != "/", !excluded(root),
      root.resolvingSymlinksInPath().path == root.path,
      let info = try? root.resourceValues(forKeys: [.isDirectoryKey, .isHiddenKey, .isPackageKey]),
      info.isDirectory == true, info.isHidden != true, info.isPackage != true
    else { return false }
    return FileManager.default.isReadableFile(atPath: root.path)
  }

  static func excluded(_ url: URL) -> Bool {
    let path = url.standardizedFileURL.path
    let ignored = [
      "/System", "/Library", "/Applications", "/usr", "/bin", "/sbin", "/dev", "/private/var/db",
      FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library").path,
    ]
    return ignored.contains { path == $0 || path.hasPrefix($0 + "/") }
      || url.pathComponents.contains { $0.hasPrefix(".") }
  }

  static func scan(
    folder: String, excluding names: Set<String>, into index: FileIndex,
    progress: @escaping @Sendable (Int) async throws -> Void
  ) async throws {
    let root = URL(fileURLWithPath: folder, isDirectory: true)
    let keys: [URLResourceKey] = [
      .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isHiddenKey, .isPackageKey,
      .contentModificationDateKey, .fileSizeKey,
    ]
    var incomplete = false
    guard canIndex(root),
      let iterator = FileManager.default.enumerator(
        at: root, includingPropertiesForKeys: keys,
        options: [.skipsHiddenFiles, .skipsPackageDescendants],
        errorHandler: { _, _ in
          incomplete = true
          return true
        })
    else {
      throw IndexError("\(root.lastPathComponent) is unavailable. Showing cached results.")
    }
    try await index.start()
    var batch = [Entry]()
    var count = 0
    var visited = 0
    try await progress(0)
    while let file = iterator.nextObject() as? URL {
      try Task.checkCancellation()
      visited += 1
      if visited.isMultiple(of: 120) { try await progress(count) }
      do {
        let info = try file.resourceValues(forKeys: Set(keys))
        if info.isSymbolicLink == true || info.isHidden == true
          || names.contains(file.lastPathComponent) || info.isPackage == true
          || (info.isDirectory == true && excluded(file))
        {
          if info.isDirectory == true { iterator.skipDescendants() }
          continue
        }
        guard info.isRegularFile == true, let modified = info.contentModificationDate,
          let size = info.fileSize
        else { continue }
        batch.append(Entry(path: file.path, modified: modified, bytes: Int64(size)))
        count += 1
      } catch {
        incomplete = true
        iterator.skipDescendants()
      }
      if batch.count == 300 {
        try await index.ingest(batch, root: folder)
        batch.removeAll(keepingCapacity: true)
      }
    }
    if !batch.isEmpty { try await index.ingest(batch, root: folder) }
    try await progress(count)
    try Task.checkCancellation()
    if incomplete || !canIndex(root) {
      throw IndexError(
        "Some entries in \(root.lastPathComponent) were inaccessible. Previous matches were kept.")
    }
    try await index.complete(folder)
  }
}
