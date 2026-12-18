import SwiftUI

struct Failure: Error, CustomStringConvertible {
  let description: String
}

private var checks = 0

func check(_ value: Bool, _ label: String, line: Int = #line) throws {
  guard value else { throw Failure(description: "Line \(line) — \(label)") }
  checks += 1
}

func rejects(_ label: String, _ action: () throws -> Void) throws {
  do { try action() } catch {
    try check(true, label)
    return
  }
  throw Failure(description: "Expected to reject \(label)")
}

func finish() { print("Passed \(checks) checks.") }

func temporaryFolder() throws -> URL {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
  return folder
}

@MainActor
func preview<V: View>(_ view: V, width: CGFloat, height: CGFloat, dark: Bool = false) throws {
  _ = NSApplication.shared
  let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
  let rect = NSRect(x: 0, y: 0, width: width, height: height)
  let window = NSWindow(
    contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
  window.appearance = appearance
  let hosting = NSHostingView(
    rootView: view.frame(width: width, height: height).environment(
      \.locale, finderLocale
    ).environment(
      \.colorScheme, dark ? .dark : .light))
  window.contentView = hosting
  hosting.frame = rect
  hosting.layoutSubtreeIfNeeded()
  window.displayIfNeeded()
  guard let rep = hosting.bitmapImageRepForCachingDisplay(in: rect) else {
    throw Failure(description: "No graphics context")
  }
  hosting.cacheDisplay(in: rect, to: rep)
  guard let data = rep.representation(using: .png, properties: [:]) else {
    throw Failure(description: "No PNG")
  }
  try data.write(to: URL(fileURLWithPath: "docs/preview.png"))
}
