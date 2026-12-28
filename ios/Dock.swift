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
                .alert(label("Studio","الاستوديو"),isPresented:Binding(get:{model.error != nil},set:{if !$0{model.error=nil}})) {
                    Button(label("OK","حسنًا")) { model.error=nil }
                } message: { Text(model.error ?? "") }
        }
        .onChange(of:model.error) { _,value in if value != nil { model.panel=true } }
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

@MainActor private final class DockHost: UIHostingController<Dock> {
    private var pins = [NSLayoutConstraint]()
    private var orientationKey = ""
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard let surface = view.superview else { return }
        let compact = traitCollection.verticalSizeClass == .compact
        let left = UserDefaults.standard.bool(forKey:"studio.left")
        let key = "\(compact)-\(left)"
        guard orientationKey != key else { return }
        orientationKey = key
        NSLayoutConstraint.deactivate(pins)
        let safe = surface.safeAreaLayoutGuide
        if compact {
            pins = [view.centerYAnchor.constraint(equalTo:safe.centerYAnchor),
                    left ? view.leftAnchor.constraint(equalTo:safe.leftAnchor,constant:8)
                         : view.rightAnchor.constraint(equalTo:safe.rightAnchor,constant:-8)]
        } else {
            pins = [view.centerXAnchor.constraint(equalTo:safe.centerXAnchor),
                    view.bottomAnchor.constraint(equalTo:safe.bottomAnchor,constant:-8)]
        }
        NSLayoutConstraint.activate(pins)
    }
}

@MainActor @_cdecl("StudioAttach")
public func studioAttach(_ pointer: UnsafeMutableRawPointer) {
    let parent = Unmanaged<UIViewController>.fromOpaque(pointer).takeUnretainedValue()
    guard !parent.children.contains(where: { $0 is DockHost }) else { return }
    let child = DockHost(rootView:Dock(model:.shared))
    child.sizingOptions = [.intrinsicContentSize]
    parent.addChild(child)
    child.view.translatesAutoresizingMaskIntoConstraints = false
    child.view.backgroundColor = .clear
    parent.view.addSubview(child.view)
    child.didMove(toParent:parent)
    child.view.setNeedsLayout()
}
