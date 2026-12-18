import Foundation
import SwiftUI

@main
struct FinderTests {
  @MainActor static func main() async throws {
    if CommandLine.arguments.contains("--preview") {
      let tmp = try temporaryFolder().resolvingSymlinksInPath()
      defer { try? FileManager.default.removeItem(at: tmp) }
      let model = Workspace()
      await model.connect(demo: true, sampleDirectory: tmp)
      for _ in 0..<120 where model.scanning || model.awaitingResults {
        try await Task.sleep(for: .milliseconds(40))
      }
      try check(model.results.count == 6, "real indexed screenshot")
      try preview(FinderView(model: model), width: 1070, height: 660, dark: true)
      return
    }
    let tmp = try temporaryFolder().resolvingSymlinksInPath()
    defer { try? FileManager.default.removeItem(at: tmp) }
    let folder = tmp.appendingPathComponent("User files", isDirectory: true)
    let other = tmp.appendingPathComponent("Outside", isDirectory: true)
    let fm = FileManager.default
    for url in [
      folder, other, folder.appendingPathComponent(".hidden"),
      folder.appendingPathComponent("node_modules"), folder.appendingPathComponent("Nested"),
    ] {
      try fm.createDirectory(at: url, withIntermediateDirectories: true)
    }
    func put(_ path: String, _ text: String = "fixture") throws {
      try Data(text.utf8).write(to: folder.appendingPathComponent(path))
    }
    for file in [
      "note", "note.txt", "other note.md", ".secret.txt", ".hidden/invisible",
      "node_modules/code.txt", "Nested/Café.TXT", "100%_real.md",
    ] { try put(file) }
    try Data().write(to: other.appendingPathComponent("outsider.txt"))
    try fm.createSymbolicLink(at: folder.appendingPathComponent("Link"), withDestinationURL: other)
    try fm.setAttributes(
      [.modificationDate: Date(timeIntervalSince1970: 100)],
      ofItemAtPath: folder.appendingPathComponent("note").path)
    let db = try FileIndex(file: tmp.appendingPathComponent("db/index.sqlite"))
    try check(!Scanner.canIndex(folder.appendingPathComponent(".hidden")), "hidden root")
    try check(!Scanner.canIndex(folder.appendingPathComponent("note")), "regular file as root")
    try check(!Scanner.canIndex(folder.appendingPathComponent("Link")), "root replaced by link")
    let package = tmp.appendingPathComponent("Example.app")
    try fm.createDirectory(at: package, withIntermediateDirectories: false)
    try check(!Scanner.canIndex(package), "skip package contents even if selected directly")
    try await db.add(folder)
    do {
      try await db.add(folder.appendingPathComponent("Nested"))
      throw Failure(description: "overlap accepted")
    } catch is IndexError { try check(true, "overlap rejected") }
    func scan() async throws {
      try await Scanner.scan(folder: folder.path, excluding: ["node_modules"], into: db) { _ in
        try Task.checkCancellation()
      }
    }
    try await scan()
    try check(
      try await db.folders().first?.count == 5, "avoid hidden files, excluded folders and links")
    let ranked = try await db.find(Search(text: "NOTE")).map(\.name)
    try check(ranked == ["note", "note.txt", "other note.md"], "exact, prefix and substring")
    try check(
      try await db.find(Search(text: "cafe", ext: ".txt")).count == 1, "accent and extension")
    try check(try await db.find(Search(text: "%_")).count == 1, "literal percent and underscore")
    try check(try await db.find(Search(days: 1)).count == 4, "recent files only")
    try await db.add(other)
    try await Scanner.scan(folder: other.path, excluding: [], into: db) { _ in }
    try check(
      try await db.find(Search(root: other.path)).map(\.name) == ["outsider.txt"], "root filter")
    try fm.removeItem(at: folder.appendingPathComponent("note.txt"))
    try put("note", "new")
    try await scan()
    let after = try await db.find(Search(text: "note"))
    try check(after.count == 2 && after[0].bytes == 3, "update and prune")
    let reopened = try FileIndex(file: tmp.appendingPathComponent("db/index.sqlite"))
    try check(try await reopened.find(Search()).count == 5, "persist across launches")
    do {
      try await Scanner.scan(folder: folder.path, excluding: [], into: db) { _ in
        throw CancellationError()
      }
      throw Failure(description: "ignored cancellation")
    } catch is CancellationError { try check(true, "stop at checkpoint") }
    try fm.moveItem(at: folder, to: tmp.appendingPathComponent("Missing"))
    do {
      try await scan()
      throw Failure(description: "offline not reported")
    } catch is IndexError { try check(true, "offline reported") }
    try check(try await db.find(Search(root: folder.path)).count == 4, "offline cache")
    try await db.remove(folder.path)
    try check(try await db.find(Search()).count == 1, "forget single folder")
    try await db.clear()
    try check(try await db.find(Search()).isEmpty, "clear index")
    try await db.add(other)
    let batch = (0..<1000).map { number in
      Entry(
        path: other.path + "/Item-\(number).md",
        modified: Date(timeIntervalSince1970: Double(1000 + number)), bytes: Int64(number))
    }
    try await db.start()
    try await db.ingest(batch, root: other.path)
    try await db.complete(other.path)
    let limited = try await db.find(Search(root: other.path))
    try check(
      limited.count == 250 && limited.first?.bytes == 999 && limited.last?.bytes == 750,
      "bounded results in most recent order")
    let narrowed = try await db.find(Search(text: "ITEM-17.", ext: ".md", root: other.path))
    try check(narrowed.map(\.bytes) == [17], "combined filters reach older results")
    try check(
      try await db.find(Search(text: "item-17.", ext: "txt", root: other.path)).isEmpty,
      "extension filters apply alongside text and folder")
    try check(
      fm.fileExists(atPath: other.appendingPathComponent("outsider.txt").path), "keep real file")
    try check(Scanner.excluded(URL(fileURLWithPath: "/System/Library")), "exclude system")
    let sample = try SampleLibrary(in: tmp.appendingPathComponent("demo"))
    let exampleIndex = try FileIndex(file: sample.index)
    for url in sample.roots {
      try await exampleIndex.add(url)
      try await Scanner.scan(folder: url.path, excluding: [], into: exampleIndex) { _ in }
    }
    try check(try await exampleIndex.find(Search()).count == 12, "example folders")
    let hits = try await exampleIndex.find(Search(text: "PROJECT"))
    try check(hits.count == 6 && hits.first?.ext == "md", "case-insensitive demo query")
    try check(
      try await exampleIndex.find(Search(text: "project", ext: ".md")).count == 3, "demo extension")
    try check(
      try await exampleIndex.find(Search(text: "project", days: 1)).count == 1, "demo dates")
    let demo = Workspace()
    await demo.connect(demo: true, sampleDirectory: tmp.appendingPathComponent("live"))
    for _ in 0..<120 where demo.scanning || demo.awaitingResults {
      try await Task.sleep(for: .milliseconds(40))
    }
    try check(demo.demo && demo.results.count == 6 && demo.chosen != nil, "live isolated search")
    demo.readPreview()
    try check(demo.previewText?.contains("Orbit") == true, "sample text preview")
    if let chosen = demo.chosen {
      demo.previewText = nil
      try fm.removeItem(at: chosen.url)
      try fm.createSymbolicLink(
        at: chosen.url, withDestinationURL: other.appendingPathComponent("outsider.txt"))
      demo.readPreview()
      try check(
        demo.warning != nil && demo.previewText == nil, "replaced file cannot escape the root")
    }
    try check(fileCount(1) == "1 file" && fileCount(12) == "12 files", "English file counts")
    try check(
      fileSize(312).contains("bytes") && fileSize(50000).lowercased().contains("kb"), "English file sizes")
    try check(
      demo.folders.map(\.name) == ["Design", "Documents", "Engineering"], "English demo folders")
    finish()
  }
}
