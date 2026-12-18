import Foundation

/// Small real files for trying the search without asking for access to a personal folder.
struct SampleLibrary {
  let index: URL
  let roots: [URL]

  init(in directory: URL) throws {
    index = directory.appendingPathComponent("index.sqlite")
    let examples: [(String, [(String, String)])] = [
      (
        "Documents",
        [
          (
            "Project launch plan.md",
            """
            # Project Orbit

            1. Gather the assets and review the mockups.
            2. Approve the copy for the project page.
            3. Test search across several folders.

            We’ll review the results at Friday’s meeting.
            """
          ),
          ("Project estimate.csv", "Stage,Hours\nSketches,12\nDevelopment,40\nTesting,8\n"),
          ("Meeting notes.txt", "Discuss the timeline and prepare the demo."),
          ("Reading list.md", "# Recommended reading"),
        ]
      ),
      (
        "Design",
        [
          ("Project palette.json", "{\n  \"sky\": \"#B2D6FF\",\n  \"ink\": \"#102040\"\n}"),
          ("Website project mockups.md", "# Mockups\n\n- Home page\n- Search screen\n- Settings"),
          ("Typography.txt", "Headings, body text and captions."),
          ("Colors.csv", "Name,Color\nSky,#B2D6FF\nInk,#102040"),
        ]
      ),
      (
        "Engineering",
        [
          (
            "Project tests.log",
            "Index created\nFolder search passed\nRetest complete"
          ),
          (
            "Open project tasks.md",
            "# Tasks\n\n- [x] Filename search\n- [x] Extension filter\n- [x] Preview"
          ),
          ("README.md", "Sample folder for local search."),
          ("Settings.json", "{\"language\": \"en\"}"),
        ]
      ),
    ]
    let manager = FileManager.default
    let now = Date()
    var folders: [URL] = []
    for (i, section) in examples.enumerated() {
      let root = directory.appendingPathComponent(section.0, isDirectory: true)
      try manager.createDirectory(at: root, withIntermediateDirectories: true)
      folders.append(root)
      for (j, file) in section.1.enumerated() {
        let url = root.appendingPathComponent(file.0)
        try Data(file.1.utf8).write(to: url, options: .withoutOverwriting)
        let age = TimeInterval((i * 3 + j) * 86400 + 900)
        try manager.setAttributes(
          [.modificationDate: now.addingTimeInterval(-age)], ofItemAtPath: url.path)
      }
    }
    roots = folders
  }
}
