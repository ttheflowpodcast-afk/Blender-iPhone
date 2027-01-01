import SwiftUI
import UIKit

struct TouchSurface: UIViewRepresentable {
  var event: (String, [String: Any]) -> Void
  var context: () -> Void
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeUIView(context: Context) -> UIView {
    let view = UIView()
    view.isMultipleTouchEnabled = true
    let target = context.coordinator
    let pick = UITapGestureRecognizer(target: target, action: #selector(Coordinator.tap))
    let focus = UITapGestureRecognizer(target: target, action: #selector(Coordinator.tap))
    focus.numberOfTapsRequired = 2
    pick.require(toFail: focus)
    let one = UIPanGestureRecognizer(target: target, action: #selector(Coordinator.pan))
    one.maximumNumberOfTouches = 1
    let two = UIPanGestureRecognizer(target: target, action: #selector(Coordinator.pan))
    two.minimumNumberOfTouches = 2
    two.maximumNumberOfTouches = 2
    [
      pick, focus, one, two,
      UIPinchGestureRecognizer(target: target, action: #selector(Coordinator.pinch)),
      UILongPressGestureRecognizer(target: target, action: #selector(Coordinator.hold)),
    ].forEach { view.addGestureRecognizer($0) }
    return view
  }
  func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.owner = self }
  @MainActor final class Coordinator: NSObject {
    var owner: TouchSurface
    init(_ owner: TouchSurface) { self.owner = owner }
    @objc func tap(_ g: UITapGestureRecognizer) {
      guard let v = g.view, v.bounds.width > 0, v.bounds.height > 0 else { return }
      if g.numberOfTapsRequired == 2 {
        owner.event("focus", [:])
        return
      }
      let p = g.location(in: v)
      owner.event("pick", ["x": p.x / v.bounds.width, "y": p.y / v.bounds.height])
    }
    @objc func hold(_ g: UILongPressGestureRecognizer) { if g.state == .began { owner.context() } }
    @objc func pan(_ g: UIPanGestureRecognizer) {
      let d = g.translation(in: g.view)
      g.setTranslation(.zero, in: g.view)
      if g.state == .changed {
        owner.event(g.minimumNumberOfTouches == 1 ? "orbit" : "pan", ["x": d.x, "y": d.y])
      }
    }
    @objc func pinch(_ g: UIPinchGestureRecognizer) {
      if g.state == .changed {
        owner.event("zoom", ["value": g.scale])
        g.scale = 1
      }
    }
  }
}

struct PrecisionDrag: UIViewRepresentable {
  var action: (UIGestureRecognizer.State, CGPoint) -> Void
  func makeCoordinator() -> Target { Target(action) }
  func makeUIView(context: Context) -> UIView {
    let v = UIView()
    v.addGestureRecognizer(
      UIPanGestureRecognizer(target: context.coordinator, action: #selector(Target.drag)))
    return v
  }
  func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.action = action }
  static func dismantleUIView(_ uiView: UIView, coordinator: Target) { coordinator.cancel() }
  @MainActor final class Target: NSObject {
    var action: (UIGestureRecognizer.State, CGPoint) -> Void
    var active = false
    init(_ action: @escaping (UIGestureRecognizer.State, CGPoint) -> Void) { self.action = action }
    @objc func drag(_ g: UIPanGestureRecognizer) {
      active = g.state == .began || g.state == .changed
      action(g.state, g.translation(in: g.view?.window))
    }
    func cancel() {
      if active {
        action(.cancelled, .zero)
        active = false
      }
    }
  }
}

struct Editor: View {
  @EnvironmentObject var model: SessionModel
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.scenePhase) private var phase
  let scene: Snapshot
  @State private var inspector = false
  @State private var browser = false
  @State private var nodes = false
  @State private var collapsed = false
  @State private var deleting = false
  @State private var tool = "move"
  @State private var axis = "X"
  @State private var local = false
  @State private var snap = false
  @State private var entry = false
  @State private var saveAs = false
  @State private var input = ""
  @State private var dragging = false
  @State private var lastStep = 0
  @State private var widePanel = false
  @State private var multi = false
  @StateObject private var capture = MotionCamera()
  private var selected: Bool { !scene.active.isEmpty && scene.mode == "OBJECT" }
  private var icon: String {
    tool == "move"
      ? "move.3d" : tool == "scale" ? "arrow.up.left.and.arrow.down.right" : "rotate.3d"
  }
  private var unit: String { tool == "move" ? "m" : tool == "rotate" ? "°" : "×" }
  private var transportBusy: Bool { capture.running || capture.hasTake }
  var body: some View {
    GeometryReader { proxy in
      let wide = proxy.size.width > proxy.size.height
      ZStack {
        TouchSurface(
          event: { op, values in
            if !capture.running && !dragging {
              var args = values
              if op == "pick" { args["extend"] = multi }
              model.send(op, args)
            }
          }, context: { browser = true }
        ).padding(.horizontal, -10).padding(.vertical, -4)
          .ignoresSafeArea().allowsHitTesting(model.panel != .export || !inspector)
        if !collapsed && model.panel == .model && !inspector && selected {
          handle(proxy)
        }
        if model.panel == .camera {
          if let gate = scene.gate, gate.count == 4 {
            let width =
              proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
            let height = proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            Canvas { context, _ in
              let frame = CGRect(
                x: CGFloat(gate[0]) * width - proxy.safeAreaInsets.leading - 10,
                y: CGFloat(gate[1]) * height - proxy.safeAreaInsets.top - 4,
                width: CGFloat(gate[2] - gate[0]) * width,
                height: CGFloat(gate[3] - gate[1]) * height)
              var grid = Path(frame)
              for i in 1...2 {
                let x = frame.minX + frame.width * CGFloat(i) / 3
                let y = frame.minY + frame.height * CGFloat(i) / 3
                grid.move(to: CGPoint(x: x, y: frame.minY))
                grid.addLine(to: CGPoint(x: x, y: frame.maxY))
                grid.move(to: CGPoint(x: frame.minX, y: y))
                grid.addLine(to: CGPoint(x: frame.maxX, y: y))
              }
              context.stroke(grid, with: .color(.white.opacity(0.46)), lineWidth: 0.75)
            }.allowsHitTesting(false).accessibilityHidden(true)
          }
          CameraPanel(scene: scene, camera: capture)
        }
        VStack(spacing: 8) {
          if !transportBusy && !(model.panel == .export && inspector) { top }
          if !collapsed && model.panel == .model && !inspector {
            HStack(alignment: .top) {
              tools
              Spacer()
              VStack(spacing: 8) {
                shading
                AxisCompass(vectors: scene.axes)
              }
            }
          }
          Spacer(minLength: 0)
        }
        if !collapsed && !transportBusy {
          if model.panel == .export && inspector {
            ExportPanel(scene: scene, expanded: $widePanel) {
              inspector = false
              model.panel = .model
            }
            .frame(
              width: wide ? min(410, proxy.size.width * 0.56) : nil,
              height: wide
                ? max(160, proxy.size.height - 8)
                : max(180, proxy.size.height * (widePanel ? 0.88 : 0.62))
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: wide ? .trailing : .bottom)
          } else {
            VStack(spacing: 8) {
              Spacer(minLength: 0)
              if model.panel == .timeline {
                TimelinePanel(scene: scene).frame(maxHeight: wide ? 154 : 244)
              } else if inspector && !wide {
                details.frame(height: proxy.size.height * (widePanel ? 0.71 : 0.40))
              } else if model.panel == .model && selected && !inspector {
                ruler
              }
              dock
            }
            if wide && inspector {
              HStack {
                Spacer()
                details.frame(width: min(350, proxy.size.width * 0.49))
              }.padding(.vertical, 56)
            }
          }
        }
      }.padding(.horizontal, 10).padding(.vertical, 4)
        .onChange(of: proxy.size) { _, _ in
          cancelDrag()
          capture.interrupt()
          if model.panel == .camera { model.send("view", ["kind": "CAMERA"]) }
        }
    }
    .onChange(of: scene.mode) { _, mode in if mode == "EDIT_MESH" { inspector = true } }
    .onChange(of: phase) { _, p in
      if p != .active {
        cancelDrag()
        capture.interrupt()
      }
    }
    .onChange(of: model.panel) { _, _ in model.playing = false }
    .onChange(of: model.chatPanel) { _, next in
      guard let tab = next else { return }
      model.chatPanel = nil
      cancelDrag()
      if model.panel == .camera && tab != .camera { model.send("view", ["kind":"PERSP"]) }
      if tab == .camera { model.send("view", ["kind":"CAMERA"]) }
      inspector = tab == .materials || tab == .export || tab == .model
      collapsed = false
      widePanel = false
      model.panel = tab
    }
    .sheet(isPresented: $browser) { ObjectBrowser(scene: scene).environmentObject(model) }
    .fullScreenCover(isPresented: $nodes) { NodeGraph().environmentObject(model) }
    .alert("Transform by", isPresented: $entry) {
      TextField(unit, text: $input).textInputAutocapitalization(.never).autocorrectionDisabled()
      Button("Apply") {
        if let amount = TransformValue.parse(input, tool: tool, locale: .current) {
          model.send("transform", ["tool": tool, "axis": axis, "local": local, "value": amount])
        } else {
          model.error = tr("error.range")
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text(axis + " · " + unit)
    }
    .alert("Save a copy", isPresented: $saveAs) {
      TextField("Project name", text: $input)
      Button("Save") { model.save(name: input) }.disabled(input.isEmpty)
      Button("Cancel", role: .cancel) {}
    }
    .confirmationDialog("Delete selection?", isPresented: $deleting, titleVisibility: .visible) {
      Button("Delete", role: .destructive) { model.send("delete") }
    }
  }

  private var top: some View {
    HStack(spacing: 6) {
      Button {
        model.back()
      } label: {
        Glyph("chevron.backward", "Back")
      }.modifier(Floating()).accessibilityIdentifier("madar.back")
      if !collapsed {
        Menu {
          ChatButton()
          IntelligenceButton()
          StudioButton()
          Button("Save", systemImage: "square.and.arrow.down") { model.save() }.keyboardShortcut(
            "s")
          Button("Save a copy", systemImage: "doc.on.doc") {
            input = ""
            saveAs = true
          }
          if !scene.file.isEmpty {
            ShareLink(item: model.directory.appendingPathComponent(scene.file)) {
              Label("Share saved copy", systemImage: "square.and.arrow.up")
            }
            Button("Export project ZIP") {
              model.run {
                if let output = try await model.call("export").output {
                  model.share = URL(fileURLWithPath: output)
                }
              }
            }
          }
          if scene.missing > 0 { Text(tr("Missing textures") + " · " + String(scene.missing)) }
          Button("Objects", systemImage: "square.3.layers.3d") { browser = true }
          Button("Focus", systemImage: "scope") { model.send("focus") }
          if !scene.active.isEmpty {
            Button("Duplicate", systemImage: "plus.square.on.square") { model.send("duplicate") }
            Button("Delete", systemImage: "trash", role: .destructive) { deleting = true }
          }
        } label: {
          HStack(spacing: 4) {
            Text(scene.title + (scene.dirty ? " •" : "")).lineLimit(1).truncationMode(.middle)
            Image(systemName: "chevron.down").font(.caption)
          }.font(.subheadline.weight(.semibold)).padding(.horizontal, 10).frame(
            maxWidth: 240, minHeight: 44)
        }.modifier(Floating())
        HStack(spacing: 0) {
          Button {
            model.send("undo")
          } label: {
            Glyph("arrow.uturn.backward", "Undo")
          }.keyboardShortcut("z").accessibilityIdentifier("madar.undo")
          Button {
            model.send("redo")
          } label: {
            Glyph("arrow.uturn.forward", "Redo")
          }.keyboardShortcut("z", modifiers: [.command, .shift]).accessibilityIdentifier(
            "madar.redo")
        }.modifier(Floating())
      } else {
        Spacer()
      }
      Button {
        collapsed.toggle()
      } label: {
        Glyph(
          collapsed ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
          "Focus mode")
      }.modifier(Floating())
    }.buttonStyle(.plain)
  }

  private var tools: some View {
    VStack(spacing: 0) {
      Button {
        browser = true
      } label: {
        Glyph("square.3.layers.3d", "Objects")
      }
      ForEach(["move", "rotate", "scale"], id: \.self) { action in
        Button {
          tool = action
          feedback()
        } label: {
          Glyph(
            action == "move"
              ? "move.3d" : action == "scale" ? "arrow.up.left.and.arrow.down.right" : "rotate.3d",
            action, tool == action)
        }
      }
    }.padding(3).modifier(Floating()).buttonStyle(.plain)
  }
  private var shading: some View {
    Menu {
      ForEach(["SOLID", "WIREFRAME", "MATERIAL"], id: \.self) { kind in
        Button(tr(kind)) { model.send("view", ["kind": kind]) }
      }
      Toggle("Extend selection", isOn: $multi)
      Toggle("Local axes", isOn: $local)
      Toggle("Snap", isOn: $snap)
    } label: {
      Glyph("cube.transparent", "View")
    }.modifier(Floating()).buttonStyle(.plain)
  }
  @ViewBuilder private func handle(_ proxy: GeometryProxy) -> some View {
    if let p = scene.point, p.count == 2, p.allSatisfy({ (0...1).contains($0) }) {
      let x =
        CGFloat(p[0])
        * (proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing)
        - proxy.safeAreaInsets.leading - 10
      let y =
        CGFloat(p[1]) * (proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom)
        - proxy.safeAreaInsets.top - 4
      let hx = min(proxy.size.width - 57, max(86, x + 55))
      let hy = max(83, min(proxy.size.height - 153, y - 34))
      Path { path in
        path.move(to: CGPoint(x: x, y: y))
        path.addLine(to: CGPoint(x: hx, y: hy))
      }.stroke(.orange, lineWidth: 2).allowsHitTesting(false)
      ZStack {
        Circle().fill(.orange)
        Image(systemName: icon).font(.title2).foregroundStyle(.black)
        PrecisionDrag { state, delta in drag(state, delta, false) }
      }.frame(width: 52, height: 52).position(x: hx, y: hy)
        .accessibilityElement(children: .ignore).accessibilityLabel(Text(tr(tool) + " " + axis))
        .accessibilityAction {
          input = ""
          entry = true
        }
    }
  }
  private var ruler: some View {
    HStack(spacing: 0) {
      ForEach(["X", "Y", "Z"], id: \.self) { name in
        Button {
          axis = name
          feedback()
        } label: {
          Text(name).font(.headline).frame(width: 44, height: 44).background(
            name == axis ? Color.orange : .clear, in: Circle()
          ).foregroundStyle(name == axis ? Color.black : Color.primary)
        }
      }
      ZStack {
        HStack(spacing: 0) {
          ForEach(0..<17, id: \.self) { i in
            Rectangle().fill(i == 8 ? Color.orange : Color.secondary).frame(
              width: i == 8 ? 3 : 1, height: i == 8 ? 26 : i % 4 == 0 ? 16 : 8
            ).frame(maxWidth: .infinity)
          }
        }
        PrecisionDrag { state, d in drag(state, d, true) }
      }.frame(minWidth: 44, maxWidth: 150, minHeight: 44, maxHeight: 44)
      Button {
        input = ""
        entry = true
      } label: {
        if tool == "move", let loc = scene.position, let idx = ["X", "Y", "Z"].firstIndex(of: axis)
        {
          Text(loc[idx], format: .number.precision(.fractionLength(2))).monospacedDigit().frame(
            minWidth: 68, minHeight: 44)
        } else {
          Glyph("number", "Transform by")
        }
      }.accessibilityLabel("Transform by").accessibilityIdentifier("madar.number")
    }.environment(\.layoutDirection, .leftToRight).buttonStyle(.plain).padding(3).modifier(
      Floating())
  }
  private func cancelDrag() {
    if dragging {
      model.send("cancel")
      dragging = false
    }
  }
  private func drag(_ state: UIGestureRecognizer.State, _ delta: CGPoint, _ fine: Bool) {
    switch state {
    case .began:
      dragging = true
      lastStep = 0
      model.send("begin", ["axis": axis, "tool": tool, "local": local])
    case .changed, .ended:
      guard dragging else { return }
      var v = Double(fine || axis != "Z" ? delta.x : -delta.y) / (fine ? 800 : 110)
      if snap {
        let n = Int((v * 10).rounded())
        v = Double(n) / 10
        if n != lastStep {
          feedback()
          lastStep = n
        }
      }
      model.send(
        "change", ["value": tool == "scale" ? max(0.001, 1 + v) : tool == "rotate" ? v * 90 : v])
      if state == .ended {
        model.send("commit")
        dragging = false
      }
    default: cancelDrag()
    }
  }
  private var dock: some View {
    HStack(spacing: 1) {
      Menu {
        ForEach(["cube", "sphere", "plane", "torus", "AREA", "POINT", "SUN", "SPOT"], id: \.self) {
          kind in
          Button(tr(kind)) { model.send("add", ["kind": kind]) }
        }
        Button("Add camera") { model.send("camera") }
      } label: {
        Glyph("plus", "Add")
      }
      ForEach(Panel.allCases) { tab in
        Button {
          cancelDrag()
          if model.panel == .camera && tab != .camera { model.send("view", ["kind": "PERSP"]) }
          if tab == .camera { model.send("view", ["kind": "CAMERA"]) }
          withAnimation(reduced ? nil : .snappy(duration: 0.24)) {
            inspector = model.panel == tab ? !inspector : tab == .materials || tab == .export
            if tab == .camera || tab == .timeline { inspector = false }
            if tab == .export {
              model.playing = false
              widePanel = false
            }
            model.panel = tab
          }
          feedback()
        } label: {
          Glyph(tab.icon, tab.rawValue, tab == model.panel)
        }.accessibilityIdentifier("madar." + tab.rawValue)
      }
      if [.model, .materials, .export].contains(model.panel) {
        Button {
          inspector.toggle()
        } label: {
          Glyph("slider.horizontal.3", "Properties")
        }
      }
    }.padding(4).modifier(Floating()).buttonStyle(.plain)
  }
  private var details: some View {
    VStack(spacing: 0) {
      HStack {
        Button {
          widePanel.toggle()
        } label: {
          Glyph(widePanel ? "chevron.down" : "chevron.up", "Resize")
        }
        Spacer()
        Text(tr(model.panel.rawValue)).font(.headline)
        Spacer()
        Button {
          inspector = false
        } label: {
          Glyph("xmark", "Close")
        }
      }.buttonStyle(.plain)
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          switch model.panel {
          case .model: MeshPanel(scene: scene)
          case .materials: MaterialsPanel(scene: scene, showNodes: $nodes)
          case .export: EmptyView()
          default: EmptyView()
          }
        }.padding(.horizontal, 16).padding(.bottom, 18)
      }
    }.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
  }
}

struct AxisCompass: View {
  let vectors: [[Double]]
  var body: some View {
    Canvas { ctx, size in
      let center = CGPoint(x: size.width / 2, y: size.height / 2)
      for index in vectors.indices.sorted(by: { vectors[$0][2] < vectors[$1][2] }) {
        let v = vectors[index]
        let p = CGPoint(x: center.x + CGFloat(v[0]) * 20, y: center.y - CGFloat(v[1]) * 20)
        let color: [Color] = [.red, .green, .blue]
        var line = Path()
        line.move(to: center)
        line.addLine(to: p)
        ctx.stroke(line, with: .color(color[index]), lineWidth: 2)
        ctx.fill(
          Path(ellipseIn: CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16)),
          with: .color(color[index]))
        ctx.draw(
          Text(["X", "Y", "Z"][index]).font(.caption2.bold()).foregroundColor(.white), at: p)
      }
    }.frame(width: 58, height: 58).allowsHitTesting(false).accessibilityHidden(true)
  }
}
