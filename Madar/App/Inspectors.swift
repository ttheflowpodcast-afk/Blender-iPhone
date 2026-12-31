import SwiftUI

struct ObjectBrowser: View {
  @EnvironmentObject var model: SessionModel
  @Environment(\.dismiss) var dismiss
  let scene: Snapshot
  @State private var search = ""
  var body: some View {
    NavigationStack {
      List {
        Button("Deselect") {
          model.send("select")
          dismiss()
        }
        ForEach(
          scene.objects.filter {
            search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
          }
        ) { obj in
          Button {
            model.send("select", ["name": obj.name])
            dismiss()
          } label: {
            HStack {
              Image(
                systemName: obj.kind == "CAMERA"
                  ? "video" : obj.kind == "LIGHT" ? "lightbulb" : "cube")
              Text(obj.name)
              Spacer()
              if obj.hidden == true { Image(systemName: "eye.slash") }
              if obj.name == scene.active { Image(systemName: "checkmark") }
            }.frame(minHeight: 44)
          }
        }
      }.searchable(text: $search).navigationTitle("Objects").toolbar {
        Button("Done") { dismiss() }
      }
    }
  }
}

struct MeshPanel: View {
  @EnvironmentObject var model: SessionModel
  let scene: Snapshot
  @State private var amount = 0.02
  @State private var segments = 3
  var body: some View {
    Text(scene.active).font(.headline)
    if scene.kind == "LIGHT" {
      Adjust(label: "Power", value: scene.energy ?? 0, range: 0...3000) {
        model.send("light", ["value": $0])
      }
    }
    if scene.kind == "MESH" {
      Button(scene.mode == "OBJECT" ? tr("Edit mesh") : tr("Object mode")) {
        model.send("edit")
      }.buttonStyle(.borderedProminent).controlSize(.large)
      if scene.mode == "EDIT_MESH" {
        ScrollView(.horizontal) {
          HStack {
            ForEach(["VERT", "EDGE", "FACE", "all"], id: \.self) { key in
              Button(tr(key)) { model.send("mesh", ["kind": key]) }.buttonStyle(.bordered)
                .controlSize(.large)
            }
          }
        }
        HStack {
          Text("Width")
          Slider(value: $amount, in: 0.001...0.3)
          Text(amount, format: .number.precision(.fractionLength(3))).monospacedDigit()
        }
        Stepper(tr("Segments") + "  \(segments)", value: $segments, in: 1...16)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))]) {
          ForEach(["bevel", "extrude", "inset", "split", "merge", "normals", "unwrap"], id: \.self)
          { key in
            Button(tr(key)) {
              model.send("mesh", ["kind": key, "value": amount, "segments": segments])
            }
            .buttonStyle(.bordered).controlSize(.large)
          }
        }
      } else {
        Menu {
          ForEach(["SUBSURF", "MIRROR", "BEVEL", "SOLIDIFY", "ARRAY"], id: \.self) { m in
            Button(tr(m)) { model.send("modifier", ["kind": m]) }
          }
          Menu("Boolean") {
            ForEach(scene.objects.filter { $0.kind == "MESH" && $0.name != scene.active }) { o in
              Button(o.name) { model.send("modifier", ["kind": "BOOLEAN", "name": o.name]) }
            }
          }
        } label: {
          Label("Add modifier", systemImage: "plus.circle").frame(minHeight: 44)
        }
        ForEach(scene.mods ?? []) { modifier in
          HStack {
            Text(modifier.name)
            Spacer()
            Button {
              modify(modifier, "toggle")
            } label: {
              Glyph(modifier.enabled == true ? "eye" : "eye.slash", "Visibility")
            }
            Menu {
              ForEach(["up", "down", "apply", "remove"], id: \.self) { key in
                Button(tr(key)) { modify(modifier, key) }
              }
            } label: {
              Glyph("ellipsis", "Options")
            }
          }
        }
      }
    }
    if !scene.active.isEmpty && scene.mode == "OBJECT" {
      Menu("Parent") {
        Button("None") { model.send("parent", ["name": ""]) }
        ForEach(scene.objects.filter { $0.name != scene.active }) { obj in
          Button(obj.name) { model.send("parent", ["name": obj.name]) }
        }
      }.frame(minHeight: 44)
    }
  }
  private func modify(_ item: Entity, _ key: String) {
    model.send("modEdit", ["kind": key, "name": item.name])
  }
}

struct Adjust: View {
  var label: String
  var value: Double
  var range: ClosedRange<Double>
  var apply: (Double) -> Void
  @State private var draft: Double?
  @State private var editing = false
  var body: some View {
    HStack {
      Text(tr(label)).font(.subheadline).frame(minWidth: 70, alignment: .leading)
      Slider(
        value: Binding(get: { draft ?? value }, set: { draft = $0 }), in: range,
        onEditingChanged: { moving in
          if !moving, let d = draft {
            apply(d)
            draft = nil
          }
        }
      ).accessibilityLabel(tr(label))
      Button {
        draft = value
        editing = true
      } label: {
        Text(draft ?? value, format: .number.precision(.fractionLength(2))).monospacedDigit().frame(
          minWidth: 54, minHeight: 44)
      }
    }.alert(tr(label), isPresented: $editing) {
      TextField("", value: $draft, format: .number).keyboardType(.numbersAndPunctuation)
      Button("Apply") {
        if let d = draft, range.contains(d) { apply(d) }
        draft = nil
      }
      Button("Cancel", role: .cancel) { draft = nil }
    }
  }
}

func paint(_ values: [Double]) -> Color {
  Color(.sRGBLinear, red: values[0], green: values[1], blue: values[2])
}

struct MaterialsPanel: View {
  @EnvironmentObject var model: SessionModel
  let scene: Snapshot
  @Binding var showNodes: Bool
  @State private var draft: Color?
  var body: some View {
    IntelligenceButton()
    StudioButton()
    if scene.kind != "MESH" {
      Text("Select a mesh")
    } else {
      ScrollView(.horizontal) {
        HStack(spacing: 12) {
          Button {
            model.send("newMaterial")
          } label: {
            Glyph("plus", "New material")
          }
          ForEach(scene.materials) { m in
            Button {
              draft = nil
              model.send("assign", ["name": m.name])
            } label: {
              Circle().fill(paint(m.rgba)).frame(width: 52, height: 52)
                .overlay(
                  Circle().strokeBorder(
                    m.name == scene.material ? Color.blue : Color.secondary.opacity(0.3),
                    lineWidth: m.name == scene.material ? 4 : 1)
                )
                .overlay {
                  if m.name == scene.material {
                    Image(systemName: "checkmark.circle.fill").symbolRenderingMode(.palette)
                      .foregroundStyle(.white, .blue)
                  }
                }
            }.accessibilityLabel(m.name)
          }
        }
      }
      if let name = scene.material, let rgba = scene.rgba {
        Text(name).font(.headline)
        ColorPicker(
          "Color", selection: Binding(get: { draft ?? paint(rgba) }, set: { draft = $0 }),
          supportsOpacity: false)
        if let draft {
          Button("Apply color") {
            let c = draft.resolve(in: EnvironmentValues())
            model.send(
              "material",
              [
                "kind": "Base Color",
                "rgba": [Double(c.linearRed), Double(c.linearGreen), Double(c.linearBlue), 1.0],
              ])
            self.draft = nil
          }.controlSize(.large).buttonStyle(.bordered)
        }
        Adjust(label: "Metallic", value: scene.metal ?? 0, range: 0...1) {
          model.send("material", ["kind": "Metallic", "value": $0])
        }
        Adjust(label: "Roughness", value: scene.rough ?? 0.5, range: 0...1) {
          model.send("material", ["kind": "Roughness", "value": $0])
        }
        Button {
          showNodes = true
        } label: {
          Label("Shader nodes", systemImage: "point.3.connected.trianglepath.dotted").frame(
            minHeight: 44)
        }
      }
    }
  }
}

struct NodeGraph: View {
  @EnvironmentObject var model: SessionModel
  @Environment(\.dismiss) var dismiss
  @State private var source: String?
  @State private var outlet = 0
  @State private var scale = 1.0
  @GestureState private var zoom: CGFloat = 1
  @State private var search = ""
  private let kinds = [
    "ShaderNodeTexNoise", "ShaderNodeValToRGB", "ShaderNodeBsdfPrincipled",
    "ShaderNodeOutputMaterial", "ShaderNodeTexCoord", "ShaderNodeTexImage",
  ]
  var body: some View {
    let nodes = (model.state?.nodes ?? []).filter {
      search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
    }
    let links = model.state?.links ?? []
    let width = CGFloat(32 + max(1, nodes.count) * 270)
    let height = CGFloat(
      128 + (nodes.map { max($0.inputs.count, $0.outputs.count) }.max() ?? 1) * 44)
    let factor = max(0.4, min(1.8, CGFloat(scale) * zoom))
    NavigationStack {
      ScrollView([.horizontal, .vertical]) {
        ZStack(alignment: .topLeading) {
          Canvas { ctx, _ in
            for link in links {
              guard let a = nodes.firstIndex(where: { $0.name == link.source }),
                let b = nodes.firstIndex(where: { $0.name == link.target }),
                let i = nodes[a].outputs.firstIndex(where: { $0.index == link.output }),
                let j = nodes[b].inputs.firstIndex(where: { $0.index == link.input })
              else { continue }
              let start = CGPoint(x: CGFloat(270 * a + 227), y: CGFloat(i * 44 + 66))
              let end = CGPoint(x: CGFloat(270 * b + 13), y: CGFloat(j * 44 + 66))
              var curve = Path()
              curve.move(to: start)
              curve.addCurve(
                to: end, control1: CGPoint(x: start.x + 70, y: start.y),
                control2: CGPoint(x: end.x - 70, y: end.y))
              ctx.stroke(curve, with: .color(.orange), lineWidth: 3)
            }
          }
          HStack(alignment: .top, spacing: 30) {
            ForEach(nodes) { node in
              VStack(alignment: .leading, spacing: 0) {
                Text(node.name).font(.headline).lineLimit(1).padding(.horizontal, 12).frame(
                  width: 240, height: 44, alignment: .leading
                ).background(Color.indigo.opacity(0.35))
                HStack(alignment: .top, spacing: 0) {
                  VStack(spacing: 0) {
                    ForEach(node.inputs) { port in
                      let linked = links.contains {
                        $0.target == node.name && $0.input == port.index
                      }
                      Button {
                        var args: [String: Any] = ["target": node.name, "input": port.index]
                        if linked {
                          model.send("disconnect", args)
                        } else if let source {
                          args["source"] = source
                          args["output"] = outlet
                          model.send("connect", args)
                          self.source = nil
                        }
                      } label: {
                        HStack {
                          Image(systemName: linked ? "link" : "circle")
                          Text(port.name).lineLimit(1)
                        }
                        .frame(width: 120, height: 44, alignment: .leading)
                      }.disabled(!linked && source == nil)
                    }
                  }
                  VStack(spacing: 0) {
                    ForEach(node.outputs) { port in
                      Button {
                        source = node.name
                        outlet = port.index
                      } label: {
                        HStack {
                          Text(port.name).lineLimit(1)
                          Image(
                            systemName: source == node.name && outlet == port.index
                              ? "circle.fill" : "circle")
                        }
                        .frame(width: 120, height: 44, alignment: .trailing)
                      }
                    }
                  }
                }.font(.caption)
              }.frame(width: 240).background(
                .regularMaterial, in: RoundedRectangle(cornerRadius: 16)
              ).clipShape(RoundedRectangle(cornerRadius: 16))
            }
          }
        }.frame(width: width, height: height, alignment: .topLeading)
          .scaleEffect(factor, anchor: .topLeading).frame(
            width: width * factor, height: height * factor, alignment: .topLeading
          ).padding(16)
      }.environment(\.layoutDirection, .leftToRight)
        .simultaneousGesture(
          MagnifyGesture().updating($zoom) { v, state, _ in state = v.magnification }.onEnded { v in
            scale = max(0.4, min(1.8, scale * Double(v.magnification)))
          }
        )
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("Shader nodes").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search)
        .toolbar {
          ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
          ToolbarItemGroup(placement: .primaryAction) {
            Button {
              model.send("undo")
            } label: {
              Glyph("arrow.uturn.backward", "Undo")
            }
            Button {
              scale = 1
              search = ""
            } label: {
              Glyph("scope", "Reset zoom")
            }
            Menu {
              ForEach(kinds, id: \.self) { kind in
                Button(tr(kind)) { model.send("node", ["kind": kind]) }
              }
            } label: {
              Glyph("plus", "Add")
            }
          }
        }
        .safeAreaInset(edge: .bottom) {
          Text(source == nil ? tr("Select output or unlink input") : tr("Select input")).font(
            .footnote
          ).padding(14).modifier(Floating())
        }
    }
  }
}
