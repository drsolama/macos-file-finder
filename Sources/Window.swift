import SwiftUI

struct FinderView: View {
  @ObservedObject var model: Workspace
  @FocusState private var searching: Bool
  @State private var showOptions = false
  @Environment(\.colorScheme) private var scheme
  private var blue: Color {
    scheme == .dark
      ? Color(red: 0.39, green: 0.69, blue: 1) : Color(red: 0.13, green: 0.35, blue: 0.78)
  }

  private func icon(_ ext: String) -> some View {
    let details: (String, Color)
    switch ext {
    case "jpg", "jpeg", "png", "heic", "webp", "gif": details = ("photo", .pink)
    case "csv", "xlsx": details = ("tablecells", .green)
    case "json", "swift", "js": details = ("chevron.left.forwardslash.chevron.right", .purple)
    case "log": details = ("terminal", .orange)
    case "pdf": details = ("doc.richtext", .red)
    default: details = ("doc.text", blue)
    }
    return Image(systemName: details.0).font(.system(size: 16, weight: .medium))
      .foregroundStyle(details.1).frame(width: 34, height: 36)
      .background(details.1.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
  }

  var body: some View {
    HStack(spacing: 0) {
      sidebar.frame(width: 236)
      Divider()
      VStack(alignment: .leading, spacing: 0) {
        filters.padding(20)
        Divider()
        if let warning = model.warning {
          HStack {
            Label(warning, systemImage: "exclamationmark.triangle.fill")
              .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("Dismiss") { model.warning = nil }
          }.padding(14).background(Color.orange.opacity(0.13))
        }
        if model.demo && model.folders.isEmpty {
          ContentUnavailableView(
            "Demo folders removed", systemImage: "folder",
            description: Text(
              "Exit demo to use your own folders."))
        } else if model.folders.isEmpty {
          firstRun
        } else if model.results.isEmpty {
          ContentUnavailableView(
            model.scanning
              ? "Building your index" : "No results",
            systemImage: "doc.text.magnifyingglass",
            description: Text(
              "Check your filters or add another folder."))
        } else {
          matches
        }
        Divider()
        bottom
      }.background(Color(nsColor: .textBackgroundColor))
    }
    .frame(minWidth: 970, minHeight: 590).tint(blue)
    .onChange(of: model.selection) { _, _ in model.previewText = nil }
  }

  private var firstRun: some View {
    VStack(spacing: 15) {
      Image(systemName: "folder.badge.plus").font(.system(size: 52, weight: .light))
        .foregroundStyle(blue)
      Text("Choose where to search").font(.title.bold())
      Text(
        "Select a folder to build a local index of names, paths, dates and sizes. macOS may ask permission to read the folder. File contents stay out of the index."
      )
      .multilineTextAlignment(.center).foregroundStyle(.secondary).frame(maxWidth: 335)
      Button("Choose folders…", action: model.add).controlSize(.large)
        .buttonStyle(
          .borderedProminent)
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label("File Finder", systemImage: "doc.text.magnifyingglass").font(.title2.bold())
        .padding(.horizontal, 18).padding(.top, 22)
      if model.demo {
        Button(
          "Exit demo", systemImage: "arrow.uturn.left", action: model.leaveDemo
        )
        .buttonStyle(.bordered).padding(.horizontal, 18).disabled(model.scanning)
      }
      HStack {
        Text("LOCATIONS").font(.caption.bold()).tracking(1).foregroundStyle(.secondary)
        Spacer()
        Button("Add folders", systemImage: "plus", action: model.add)
          .labelStyle(.iconOnly)
          .help("Add folders").keyboardShortcut("o").disabled(
            model.scanning || model.demo)
      }.padding(.horizontal, 18)
      ScrollView {
        VStack(spacing: 6) {
          folderRow("All folders", "", model.folders.reduce(0) { $0 + $1.count })
          ForEach(model.folders) { folder in
            folderRow(folder.name, folder.path, folder.count).help(folder.path)
          }
        }.padding(.horizontal, 10)
      }
      if let folder = model.folder {
        Button("Remove location", systemImage: "minus.circle") {
          model.forget(folder.path)
        }
        .buttonStyle(.borderless).padding(.horizontal, 18).disabled(model.scanning)
      }
      Divider()
      VStack(alignment: .leading, spacing: 12) {
        Label(
          model.scanning
            ? (model.paused ? "Paused" : "Indexing")
            : "Local index",
          systemImage: model.scanning ? "arrow.triangle.2.circlepath" : "internaldrive"
        )
        .font(.headline)
        if model.scanning {
          Text(model.progress).lineLimit(2).font(.callout.monospacedDigit())
          HStack {
            Button(model.paused ? "Resume" : "Pause") {
              model.paused.toggle()
            }
            Button("Stop", action: model.stop)
          }
        } else {
          Text(fileCount(model.folders.reduce(0) { $0 + $1.count }) + " · " + model.disk).font(
            .callout
          )
          .foregroundStyle(.secondary)
          HStack {
            Button("Rebuild", systemImage: "arrow.clockwise", action: model.rebuild)
              .keyboardShortcut("r").disabled(model.folders.isEmpty)
            Button("Index settings", systemImage: "gearshape") {
              showOptions = true
            }
            .labelStyle(.iconOnly).help("Index settings").popover(
              isPresented: $showOptions
            ) {
              VStack(alignment: .leading, spacing: 12) {
                Text("Exclude exact names").font(.headline)
                TextField("Comma-separated names", text: $model.exclude)
                Text(
                  "Hidden files, packages, symlinks and system folders are always skipped."
                )
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Button("Apply and rebuild") {
                  showOptions = false
                  model.rebuild()
                }
                Divider()
                Button("Clear index…", role: .destructive) {
                  showOptions = false
                  model.forget(nil)
                }.disabled(model.folders.isEmpty)
              }.padding(18).frame(width: 295)
            }
          }
        }
      }.padding([.horizontal, .bottom], 18)
    }.background(Color(nsColor: .windowBackgroundColor))
  }

  private func folderRow(_ title: String, _ path: String, _ count: Int) -> some View {
    Button {
      model.search.root = path
    } label: {
      HStack {
        Image(systemName: path.isEmpty ? "square.grid.2x2" : "folder.fill").foregroundStyle(
          Color.accentColor)
        Text(title).lineLimit(1).truncationMode(.middle)
        Spacer()
        Text(count.formatted(.number.locale(finderLocale))).foregroundStyle(.secondary)
          .monospacedDigit()
      }.padding(10).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .background(
        model.search.root == path ? blue.opacity(0.15) : Color.clear,
        in: RoundedRectangle(cornerRadius: 9)
      )
      .accessibilityAddTraits(model.search.root == path ? .isSelected : [])
  }

  private var filters: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 12) {
        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
        TextField("Search filenames", text: $model.search.text)
          .textFieldStyle(.plain).focused($searching).onSubmit { model.submitSearch() }
        if !model.search.text.isEmpty {
          Button("Clear search", systemImage: "xmark.circle.fill") {
            model.search.text = ""
          }
          .labelStyle(.iconOnly).buttonStyle(.plain)
        }
        Button("⌘F") { searching = true }.keyboardShortcut("f").buttonStyle(.borderless)
          .accessibilityLabel("Focus search")
      }.font(.title3).padding(12)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 11))
        .overlay(
          RoundedRectangle(cornerRadius: 11).stroke(searching ? blue : Color.secondary.opacity(0.3))
        )
      HStack(spacing: 10) {
        Text("Extension").foregroundStyle(.secondary)
        TextField("e.g. pdf", text: $model.search.ext).textFieldStyle(
          .roundedBorder
        ).frame(
          width: 85)
        Picker("Modified", selection: $model.search.days) {
          Text("Any time").tag(0)
          Text("Last day").tag(1)
          Text("Last week").tag(7)
          Text("Last month").tag(30)
        }.frame(width: 223)
        Button("Reset") { model.search = Search() }
        Spacer()
        Text(
          model.awaitingResults
            ? "Searching…"
            : model.results.count == 250
              ? "First 250 results" : fileCount(model.results.count)
        )
        .foregroundStyle(.secondary).monospacedDigit()
      }
    }
  }

  private var matches: some View {
    List(model.results, selection: $model.selection) { item in
      HStack(spacing: 12) {
        icon(item.ext)
        VStack(alignment: .leading, spacing: 5) {
          Text(item.name).font(.headline).lineLimit(1).truncationMode(.middle)
          Text(
            model.demo
              ? item.url.deletingLastPathComponent().lastPathComponent
              : item.url.deletingLastPathComponent().path
          ).foregroundStyle(.secondary).lineLimit(1)
            .truncationMode(.middle)
        }
        Spacer()
        Text(fileSize(item.bytes))
          .monospacedDigit().foregroundStyle(.secondary)
        Text(item.modified, style: .date).frame(width: 134, alignment: .trailing)
      }.padding(.vertical, 7).tag(item.path).contentShape(Rectangle())
    }.listStyle(.inset)
      .contextMenu(forSelectionType: String.self) { ids in
        if let path = ids.first {
          Button("Open") {
            model.selection = path
            model.open(reveal: false)
          }
          Button("Reveal in Finder") {
            model.selection = path
            model.open(reveal: true)
          }
        }
      } primaryAction: { ids in
        guard let path = ids.first else { return }
        model.selection = path
        model.open(reveal: false)
      }
  }

  private var bottom: some View {
    HStack {
      if let item = model.chosen {
        if ["txt", "md", "log", "csv", "json", "swift"].contains(item.ext) {
          Button("Preview", systemImage: "eye", action: model.readPreview)
            .popover(
              isPresented: Binding(
                get: { model.previewText != nil }, set: { if !$0 { model.previewText = nil } })
            ) {
              ScrollView {
                Text(model.previewText ?? "").font(.body.monospaced()).textSelection(.enabled)
                  .frame(maxWidth: .infinity, alignment: .leading)
              }
              .padding().frame(width: 500, height: 320)
            }
        }
        Text(item.name).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
      }
      Spacer()
      Button("Reveal in Finder", systemImage: "folder") {
        model.open(reveal: true)
      }
      .keyboardShortcut(.return, modifiers: .command)
      Button("Open", systemImage: "arrow.up.right") { model.open(reveal: false) }
        .buttonStyle(
          .borderedProminent)
    }.controlSize(.large).padding(16).disabled(model.chosen == nil)
  }
}

#if !TESTING
  @main
  struct SearchApp: App {
    @StateObject private var model = Workspace()
    var body: some Scene {
      Window("macOS File Finder", id: "finder") {
        FinderView(model: model).environment(\.locale, finderLocale).task {
          await model.connect(demo: CommandLine.arguments.contains("--demo"))
          while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(300)) } catch { return }
            if !model.scanning { model.rebuild() }
          }
        }
      }.defaultSize(width: 1070, height: 660)
    }
  }
#endif
