import SwiftUI
import UniformTypeIdentifiers

struct Floating: ViewModifier {
  @Environment(\.accessibilityReduceTransparency) private var opaque
  @Environment(\.colorSchemeContrast) private var contrast
  var radius: CGFloat = 28
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    if opaque || contrast == .increased {
      content.background(Color(uiColor: .secondarySystemBackground), in: shape)
    } else if #available(iOS 26, *) {
      content.glassEffect(.regular, in: shape)
    } else {
      content.background(.regularMaterial, in: shape)
    }
  }
}

struct Glyph: View {
  var name: String
  var title: String
  var selected = false
  init(_ name: String, _ title: String, _ selected: Bool = false) {
    self.name = name
    self.title = title
    self.selected = selected
  }
  var body: some View {
    Image(systemName: UIImage(systemName: name) == nil ? "circle" : name)
      .font(.system(size: 18, weight: .medium))
      .frame(minWidth: 44, minHeight: 44)
      .background(selected ? Color.blue : Color.clear, in: Circle())
      .foregroundStyle(selected ? Color.white : Color.primary)
      .contentShape(Rectangle())
      .accessibilityLabel(Text(tr(title)))
      .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

struct Cover: View {
  var url: URL?
  @State private var image: UIImage?
  var body: some View {
    GeometryReader { area in
      ZStack {
        LinearGradient(
          colors: [.indigo.opacity(0.64), .black], startPoint: .topLeading,
          endPoint: .bottomTrailing)
        if let image {
          Image(uiImage: image).resizable().scaledToFill()
            .frame(width: area.size.width, height: area.size.height).clipped()
        } else {
          Image(systemName: "cube.transparent").font(.largeTitle).foregroundStyle(
            .white.opacity(0.8))
        }
      }.clipped()
    }
    .task(id: url) {
      image = nil
      if let url,
        let data = await Task.detached(
          priority: .utility,
          operation: {
            try? Data(contentsOf: url, options: .mappedIfSafe)
          }
        ).value
      {
        image = UIImage(data: data)
      }
    }
    .accessibilityHidden(true)
  }
}

struct LibraryRoot: View {
  @EnvironmentObject var session: SessionModel
  @AppStorage("lastProject") private var last = ""
  @AppStorage("quiet") private var quiet = false
  @State private var tab = 0
  @State private var picker = false
  @State private var search = ""
  @State private var stars = false
  @State private var alphabetical = false
  @State private var choosing = false
  @State private var selection = Set<String>()
  @State private var shareSelection = false
  private var kora: URL? { Bundle.main.url(forResource: "Kora", withExtension: "blend") }
  private var featured: Project? {
    last.isEmpty ? session.projects.first : session.projects.first { $0.id == last }
  }
  private var filtered: [Project] {
    let list = session.projects.filter { project in
      (!stars || session.favorites.contains(project.id))
        && (search.isEmpty || project.title.localizedCaseInsensitiveContains(search)
          || (session.tags[project.id] ?? []).contains(where: {
            $0.localizedCaseInsensitiveContains(search)
          }))
    }
    return alphabetical
      ? list.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } : list
  }
  var body: some View {
    TabView(selection: $tab) {
      Tab("Home", systemImage: "house.fill", value: 0) { home }
      Tab("Library", systemImage: "square.grid.2x2", value: 1) { library }
      Tab("Assets", systemImage: "shippingbox", value: 2) {
        NavigationStack {
          ScrollView {
            VStack(alignment: .leading, spacing: 20) {
              Text("Editable templates").font(.headline)
              template
            }.padding(16)
          }.navigationTitle("Assets")
        }
      }
    }.tint(.blue)
      .fileImporter(
        isPresented: $picker,
        allowedContentTypes: [.data, .zip]
      ) { result in
        switch result {
        case .success(let url): session.accept(url)
        case .failure(let e): session.report(e)
        }
      }
      .sheet(isPresented: $shareSelection) {
        ShareSheet(items: session.projects.filter { selection.contains($0.id) }.map(\.url))
      }
  }

  @ViewBuilder private var template: some View {
    if let kora {
      Button {
        session.accept(kora)
      } label: {
        ZStack(alignment: .bottomLeading) {
          Cover(url: Bundle.main.url(forResource: "Kora", withExtension: "png")).aspectRatio(
            1, contentMode: .fit)
          LinearGradient(
            colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
          Label("Kora", systemImage: "plus.circle.fill").font(.title2.bold()).foregroundStyle(
            .white
          ).padding(20)
        }.clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
      }.buttonStyle(.plain).accessibilityIdentifier("madar.kora")
    }
  }

  private var home: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          if !last.isEmpty && featured == nil {
            Text("Project missing").foregroundStyle(.secondary)
            Button("Relink a copy", systemImage: "folder") { picker = true }
          }
          if let item = featured {
            Button {
              session.open(item)
            } label: {
              ZStack(alignment: .bottomLeading) {
                Cover(url: item.cover)
                LinearGradient(
                  colors: [.clear, .black.opacity(0.88)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 8) {
                  Text(item.title).font(.largeTitle.bold()).lineLimit(2).minimumScaleFactor(0.65)
                  Text(item.modified, style: .relative).font(.subheadline).opacity(0.8)
                  Label("Continue", systemImage: "play.fill").font(.headline)
                    .padding(.horizontal, 20).frame(minHeight: 48).background(.white, in: Capsule())
                    .foregroundStyle(.black)
                }.foregroundStyle(.white).padding(20)
              }.frame(height: 360).clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
            }.buttonStyle(.plain)
          }
          ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { primary }
            VStack(spacing: 12) { primary }
          }
          if session.projects.count > (featured == nil ? 0 : 1) {
            Button {
              tab = 1
            } label: {
              HStack {
                Text("Recent").font(.title2.bold())
                Image(systemName: "chevron.forward")
              }
              .foregroundStyle(.primary).frame(minHeight: 44)
            }.buttonStyle(.plain)
            ScrollView(.horizontal) {
              LazyHStack(spacing: 12) {
                ForEach(session.projects.filter { $0.id != featured?.id }.prefix(8)) { item in
                  tile(item).frame(width: 166)
                }
              }
            }.scrollIndicators(.hidden)
          }
          Text("Templates").font(.title2.bold())
          template
        }.padding(.horizontal, 16).padding(.bottom, 32)
      }
      .navigationTitle("Madar")
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Menu {
            IntelligenceButton()
            Toggle("Haptics", isOn: Binding(get: { !quiet }, set: { quiet = !$0 }))
            Button("Refresh", systemImage: "arrow.clockwise") { session.refresh() }
          } label: {
            Glyph("ellipsis", "Settings")
          }
        }
      }
    }
  }
  @ViewBuilder private var primary: some View {
    Button {
      session.run { try await session.load(nil) }
    } label: {
      Label("New project", systemImage: "plus").font(.headline).fixedSize().frame(
        maxWidth: .infinity, minHeight: 44)
    }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).accessibilityIdentifier(
      "madar.new")
    Button {
      picker = true
    } label: {
      Label("Open file", systemImage: "folder").font(.headline).fixedSize().frame(
        maxWidth: .infinity, minHeight: 44)
    }.buttonStyle(.bordered).buttonBorderShape(.capsule).accessibilityIdentifier("madar.open")
  }
  private var library: some View {
    NavigationStack {
      ScrollView {
        if filtered.isEmpty {
          ContentUnavailableView(
            "No matching projects", systemImage: "folder",
            description: Text("Open a blend file or ZIP to get started."))
          Button("Open file") { picker = true }.buttonStyle(.borderedProminent)
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: 12)], spacing: 20) {
          ForEach(filtered) { item in tile(item) }
        }.padding(16)
      }
      .navigationTitle("Library")
      .searchable(text: $search, prompt: "Search projects")
      .toolbar {
        ToolbarItemGroup(placement: .topBarLeading) {
          Button {
            choosing.toggle()
            selection = []
          } label: {
            Text(choosing ? tr("Done") : tr("Select"))
          }
          if choosing && !selection.isEmpty {
            Button {
              shareSelection = true
            } label: {
              Glyph("square.and.arrow.up", "Share")
            }
          }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
          Menu {
            Toggle("Favorites", isOn: $stars)
            Toggle("Sort by name", isOn: $alphabetical)
          } label: {
            Glyph("line.3.horizontal.decrease", "Filter")
          }
          Menu {
            Button("New project", systemImage: "plus") {
              session.run { try await session.load(nil) }
            }
            IntelligenceButton()
            Button("Open blend or ZIP", systemImage: "folder") { picker = true }
          } label: {
            Glyph("plus", "Add")
          }
        }
      }
      .refreshable { session.refresh() }
    }
  }
  private func tile(_ item: Project) -> some View {
    Button {
      if tab == 1 && choosing {
        if !selection.insert(item.id).inserted { selection.remove(item.id) }
      } else {
        session.open(item)
      }
    } label: {
      VStack(alignment: .leading, spacing: 6) {
        Cover(url: item.cover).aspectRatio(1.35, contentMode: .fit)
          .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
          .overlay(alignment: .topTrailing) {
            if selection.contains(item.id) || session.favorites.contains(item.id) {
              Image(systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "star.fill")
                .foregroundStyle(.white).padding(8).background(.black.opacity(0.45), in: Circle())
                .padding(6)
            }
          }
        Text(item.title).font(.headline).lineLimit(1).truncationMode(.middle)
        Text(item.modified, style: .date).font(.caption).foregroundStyle(.secondary)
      }
    }.buttonStyle(.plain).contextMenu {
      Button("Favorites", systemImage: "star") { session.star(item.id) }
      if FileManager.default.fileExists(atPath: item.previous.path) {
        Button("Restore previous save", systemImage: "clock.arrow.circlepath") {
          session.restore(item, previous: true)
        }
      }
      ShareLink(item: item.url)
    }
  }
}
