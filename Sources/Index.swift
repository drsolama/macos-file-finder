import Foundation
import SQLite3

struct IndexError: LocalizedError {
  var errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

func folded(_ text: String) -> String {
  text.folding(
    options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
}

struct Entry: Identifiable {
  let path: String
  let modified: Date
  let bytes: Int64
  var id: String { path }
  var url: URL { URL(fileURLWithPath: path) }
  var name: String { url.lastPathComponent }
  var ext: String { url.pathExtension.lowercased() }
}

struct Search: Equatable {
  var text = ""
  var ext = ""
  var root = ""
  var days = 0
}

struct Folder: Identifiable {
  let path: String
  let count: Int
  var id: String { path }
  var name: String { URL(fileURLWithPath: path).lastPathComponent }
}

private final class Statement {
  private let db: OpaquePointer
  let raw: OpaquePointer

  init(_ db: OpaquePointer, _ sql: String) throws {
    self.db = db
    var result: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &result, nil) == SQLITE_OK, let result else {
      throw IndexError(String(cString: sqlite3_errmsg(db)))
    }
    raw = result
  }

  deinit { sqlite3_finalize(raw) }

  func bind(_ items: [String]) throws {
    sqlite3_reset(raw)
    guard sqlite3_bind_parameter_count(raw) == items.count else {
      throw IndexError("Invalid index query.")
    }
    for (index, value) in items.enumerated() {
      if sqlite3_bind_text(
        raw, Int32(index + 1), value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        != SQLITE_OK
      {
        throw IndexError("Could not bind search arguments.")
      }
    }
  }

  @discardableResult
  func step() throws -> Bool {
    let code = sqlite3_step(raw)
    if code == SQLITE_ROW { return true }
    if code == SQLITE_DONE { return false }
    throw IndexError(String(cString: sqlite3_errmsg(db)))
  }

  func string(_ i: Int32) -> String { String(cString: sqlite3_column_text(raw, i)) }
}

actor FileIndex {
  private let db: OpaquePointer
  let file: URL

  static func location() throws -> URL {
    let base = try FileManager.default.url(
      for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
    return base.appendingPathComponent("Local File Finder", isDirectory: true)
      .appendingPathComponent("index.sqlite")
  }

  init(file: URL) throws {
    self.file = file
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    var connection: OpaquePointer?
    guard sqlite3_open(file.path, &connection) == SQLITE_OK, let connection else {
      sqlite3_close(connection)
      throw IndexError(
        "Cannot open the local search index.")
    }
    sqlite3_busy_timeout(connection, 3000)
    let schema = """
      PRAGMA journal_mode=WAL;
      PRAGMA foreign_keys=ON;
      PRAGMA secure_delete=ON;
      CREATE TABLE IF NOT EXISTS folders(path TEXT PRIMARY KEY);
      CREATE TABLE IF NOT EXISTS files(
          path TEXT PRIMARY KEY, root TEXT NOT NULL REFERENCES folders(path) ON DELETE CASCADE,
          name TEXT NOT NULL, ext TEXT NOT NULL, modified REAL NOT NULL, bytes INTEGER NOT NULL
      );
      CREATE INDEX IF NOT EXISTS byRoot ON files(root);
      CREATE INDEX IF NOT EXISTS byType ON files(ext);
      CREATE INDEX IF NOT EXISTS byRecency ON files(modified DESC, name, path);
      CREATE TEMP TABLE seen(path TEXT PRIMARY KEY);
      """
    guard sqlite3_exec(connection, schema, nil, nil, nil) == SQLITE_OK else {
      sqlite3_close(connection)
      throw IndexError("Cannot initialize the local search index.")
    }
    db = connection
  }

  deinit { sqlite3_close(db) }

  private func execute(_ sql: String, _ values: [String] = []) throws {
    let statement = try Statement(db, sql)
    try statement.bind(values)
    try statement.step()
  }

  func folders() throws -> [Folder] {
    let query = try Statement(
      db,
      "SELECT path, (SELECT count(*) FROM files WHERE root=folders.path) FROM folders ORDER BY path"
    )
    var result = [Folder]()
    while try query.step() {
      result.append(Folder(path: query.string(0), count: Int(sqlite3_column_int64(query.raw, 1))))
    }
    return result
  }

  func add(_ url: URL) throws {
    let normalized = url.resolvingSymlinksInPath().standardizedFileURL
    let path = normalized.path
    guard Scanner.canIndex(normalized)
    else {
      throw IndexError(
        "Select an accessible user folder outside system locations.")
    }
    for existing in try folders()
    where existing.path == path || path.hasPrefix(existing.path + "/")
      || existing.path.hasPrefix(path + "/")
    {
      throw IndexError(
        "That folder overlaps a location already selected.")
    }
    try execute("INSERT INTO folders(path) VALUES(?)", [path])
  }

  func remove(_ path: String) throws { try execute("DELETE FROM folders WHERE path=?", [path]) }

  func clear() throws {
    try execute("DELETE FROM folders")
    try execute("DELETE FROM seen")
    try execute("VACUUM")
    sqlite3_wal_checkpoint_v2(db, nil, SQLITE_CHECKPOINT_TRUNCATE, nil, nil)
  }

  // Only one traversal runs at a time. A temporary set lets us prune vanished files
  // after a complete scan without dropping cached entries when a drive goes offline.
  func start() throws { try execute("DELETE FROM seen") }

  func ingest(_ entries: [Entry], root: String) throws {
    let update = try Statement(
      db,
      """
      INSERT INTO files(path,root,name,ext,modified,bytes) VALUES(?,?,?,?,?,?)
      ON CONFLICT(path) DO UPDATE SET modified=excluded.modified,bytes=excluded.bytes
      WHERE modified != excluded.modified OR bytes != excluded.bytes
      """)
    let mark = try Statement(db, "INSERT OR IGNORE INTO seen(path) VALUES(?)")
    try execute("BEGIN IMMEDIATE")
    do {
      for entry in entries {
        try update.bind([
          entry.path, root, folded(entry.name), folded(entry.ext),
          String(entry.modified.timeIntervalSince1970), String(entry.bytes),
        ])
        try update.step()
        try mark.bind([entry.path])
        try mark.step()
      }
      try execute("COMMIT")
    } catch {
      try? execute("ROLLBACK")
      throw error
    }
  }

  func complete(_ root: String) throws {
    try execute("DELETE FROM files WHERE root=? AND path NOT IN (SELECT path FROM seen)", [root])
  }

  func find(_ filter: Search) throws -> [Entry] {
    let text = folded(filter.text.trimmingCharacters(in: .whitespacesAndNewlines))
    let ext = folded(
      filter.ext.trimmingCharacters(
        in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))))
    let boundary =
      filter.days == 0 ? -1e14 : Date().timeIntervalSince1970 - Double(filter.days * 86400)
    // Keep an empty search on the recency index. Concrete predicates also let
    // SQLite choose the folder or extension index when those filters are set.
    var sql = "SELECT path,modified,bytes FROM files WHERE modified>=?"
    var arguments = [String(boundary)]
    if !filter.root.isEmpty {
      sql += " AND root=?"
      arguments.append(filter.root)
    }
    if !ext.isEmpty {
      sql += " AND ext=?"
      arguments.append(ext)
    }
    if !text.isEmpty {
      sql +=
        " AND instr(name,?)>0 ORDER BY CASE WHEN name=? THEN 0 WHEN instr(name,?)=1 THEN 1 ELSE 2 END,"
      arguments.append(contentsOf: [text, text, text])
    } else {
      sql += " ORDER BY"
    }
    let statement = try Statement(db, sql + " modified DESC, name ASC, path ASC LIMIT 250")
    try statement.bind(arguments)
    var entries = [Entry]()
    while try statement.step() {
      entries.append(
        Entry(
          path: statement.string(0),
          modified: Date(timeIntervalSince1970: sqlite3_column_double(statement.raw, 1)),
          bytes: sqlite3_column_int64(statement.raw, 2)))
    }
    return entries
  }
}
