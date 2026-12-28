import SwiftUI
import UIKit

private struct Dock: View {
    @ObservedObject var model: Session
    @AppStorage("studio.left") var left = false
    @AppStorage("studio.haptics") var haptics = true
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.accessibilityReduceTransparency) var opaque
    @Environment(\.verticalSizeClass) var height
    @State var folded = false
    var body: some View {
        let layout = height == .compact ? AnyLayout(VStackLayout(spacing:2)) : AnyLayout(HStackLayout(spacing:2))
        layout {
            tool(folded ? "square.stack.3d.up":"minus",label("Toggle controls","تبديل الأدوات")) {
                withAnimation(reduced ? nil:.snappy(duration:0.28)) { folded.toggle() }
            }
            if !folded {
                tool("folder",label("Projects","المشاريع")) { model.index=0; model.panel=true }
                tool("arrow.uturn.backward",Command.undo.title) { model.submit("undo") }.keyboardShortcut("z")
                tool("arrow.uturn.forward",Command.redo.title) { model.submit("redo") }.keyboardShortcut("z",modifiers:[.command,.shift])
                tool("slider.horizontal.3",label("Inspector","الخصائص")) { model.index=1; model.panel=true }
                tool("plus",label("Tools","الأدوات")) { model.index=2; model.panel=true }
            }
        }
        .padding(5)
        .id(left)
        .background { if opaque { Capsule().fill(Color(uiColor:.secondarySystemBackground)) } }
        .glassEffect(opaque ? .identity : .regular, in:.capsule)
        .sheet(isPresented:$model.panel) {
            LibraryPanel(session:model)
                .presentationDetents([.medium,.large])
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled(model.busy)
                .alert(label("Studio","الاستوديو"),isPresented:Binding(get:{model.error != nil},set:{if !$0{model.error=nil}})) {
                    Button(label("OK","حسنًا")) { model.error=nil }
                } message: { Text(model.error ?? "") }
        }
        .onChange(of:model.error) { _,value in if value != nil && model.ready { model.panel=true } }
    }
    func tool(_ icon:String,_ title:String,_ action:@escaping ()->Void) -> some View {
        Button {
            if haptics { UISelectionFeedbackGenerator().selectionChanged() }
            action()
        } label: {
            Image(systemName:icon).font(.body.weight(.medium)).frame(width:44,height:44).contentShape(Rectangle())
        }.accessibilityLabel(title).hoverEffect(.highlight)
    }
}

// A sibling beneath the controls intercepts phone touches before desktop keymaps.
private struct NavigationSurface: UIViewRepresentable {
    let model: Session
    func makeUIView(context: Context) -> UIView {
        let surface = UIView()
        surface.isMultipleTouchEnabled = true
        let target = context.coordinator
        let tap = UITapGestureRecognizer(target:target, action:#selector(Coordinator.pick(_:)))
        let orbit = UIPanGestureRecognizer(target:target, action:#selector(Coordinator.drag(_:)))
        orbit.maximumNumberOfTouches = 1
        let pan = UIPanGestureRecognizer(target:target, action:#selector(Coordinator.drag(_:)))
        pan.minimumNumberOfTouches = 2
        pan.maximumNumberOfTouches = 2
        let zoom = UIPinchGestureRecognizer(target:target, action:#selector(Coordinator.zoom(_:)))
        tap.require(toFail:orbit)
        for recognizer in [tap, orbit, pan, zoom] as [UIGestureRecognizer] {
            surface.addGestureRecognizer(recognizer)
        }
        return surface
    }
    func updateUIView(_ uiView:UIView, context:Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(model) }

    @MainActor final class Coordinator: NSObject {
        let model: Session
        init(_ model:Session) { self.model = model }
        @objc func pick(_ sender:UITapGestureRecognizer) {
            guard let view = sender.view, view.bounds.width > 0, view.bounds.height > 0 else { return }
            let p = sender.location(in:view)
            model.navigate("pick", ["x":Double(p.x/view.bounds.width),"y":Double(p.y/view.bounds.height)])
        }
        @objc func drag(_ sender:UIPanGestureRecognizer) {
            guard sender.state == .changed || sender.state == .ended else { return }
            let p = sender.translation(in:sender.view)
            sender.setTranslation(.zero, in:sender.view)
            model.navigate(sender.minimumNumberOfTouches == 2 ? "pan" : "orbit",
                           ["x":Double(p.x),"y":Double(p.y)])
        }
        @objc func zoom(_ sender:UIPinchGestureRecognizer) {
            guard sender.state == .changed || sender.state == .ended else { return }
            model.navigate("zoom", ["scale":Double(sender.scale)])
            sender.scale = 1
        }
    }
}

private struct PhoneStage: View {
    @ObservedObject var model: Session
    @AppStorage("studio.left") var left = false
    @Environment(\.verticalSizeClass) var height
    @Environment(\.accessibilityReduceTransparency) var opaque
    @State private var retry = 0

    var body: some View {
        let compact = height == .compact
        let edge: Alignment = compact ? (left ? .leading : .trailing) : .bottom
        if model.ready {
            ZStack {
                NavigationSurface(model:model).ignoresSafeArea()
                VStack {
                    HStack(spacing:4) {
                        action("scope", label("Frame selection","تركيز على التحديد"), "focus")
                        action("video", label("Camera view","عرض الكاميرا"), "viewCamera")
                        action("aspectratio", label("Switch 9:16 or 16:9","تبديل 9:16 و16:9"), "aspect")
                        action("square.and.arrow.down", Command.save.title, "save")
                    }
                    .padding(4)
                    .background { if opaque { Capsule().fill(Color(uiColor:.secondarySystemBackground)) } }
                    .glassEffect(opaque ? .identity : .regular, in:.capsule)
                    Spacer()
                }
                .padding(.top,8)
                Dock(model:model)
                    .frame(maxWidth:.infinity, maxHeight:.infinity, alignment:edge)
                    .padding(8)
            }
        } else {
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing:16) {
                    Image(systemName:"cube").font(.largeTitle).foregroundStyle(.orange)
                    Text("Blender 5.3.1").font(.headline)
                    if let error = model.error {
                        Text(error).multilineTextAlignment(.center)
                        Button(label("Retry","إعادة المحاولة")) { model.error=nil; retry += 1 }
                            .buttonStyle(.borderedProminent).disabled(model.busy)
                    } else {
                        ProgressView(label("Preparing scene","جارٍ تجهيز المشهد"))
                    }
                }.padding(24)
            }
            .preferredColorScheme(.dark)
            .task(id:retry) {
                for _ in 0..<150 {
                    guard !Task.isCancelled, !model.ready, model.error == nil else { return }
                    if !model.busy { model.submit("ready") }
                    do { try await Task.sleep(for:.milliseconds(200)) } catch { return }
                }
                if !model.ready {
                    model.cancel()
                    model.error = label("The 3D view did not start.","تعذّر تشغيل العرض ثلاثي الأبعاد.")
                }
            }
        }
    }
    func action(_ icon:String, _ title:String, _ op:String) -> some View {
        Button { model.submit(op) } label: {
            Image(systemName:icon).frame(width:44, height:44).contentShape(Rectangle())
        }.accessibilityLabel(title).disabled(model.busy)
    }
}

@MainActor @_cdecl("StudioAttach")
public func studioAttach(_ pointer: UnsafeMutableRawPointer) {
    let parent = Unmanaged<UIViewController>.fromOpaque(pointer).takeUnretainedValue()
    guard !parent.children.contains(where: { $0 is UIHostingController<PhoneStage> }) else { return }
    let child = UIHostingController(rootView:PhoneStage(model:.shared))
    parent.addChild(child)
    child.view.backgroundColor = .clear
    child.view.frame = parent.view.bounds
    child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    parent.view.addSubview(child.view)
    child.didMove(toParent:parent)
}
