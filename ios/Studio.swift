import SwiftUI
import UIKit
import UniformTypeIdentifiers

func label(_ en: String, _ ar: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("ar") == true ? ar : en
}

enum Command: String, CaseIterable {
    case inspect, cube, sphere, edit, subdivide, hide, isolate, reveal, undo, redo, key, camera, preview, save
    var title: String {
        switch self {
        case .inspect: label("Refresh scene","تحديث المشهد")
        case .cube: label("Add Cube","إضافة مكعب")
        case .sphere: label("Add UV Sphere","إضافة كرة")
        case .edit: label("Toggle Edit Mode","تبديل وضع التحرير")
        case .subdivide: label("Subdivide","تقسيم الشبكة")
        case .hide: label("Hide Selected","إخفاء المحدد")
        case .isolate: label("Hide Unselected","عزل المحدد")
        case .reveal: label("Reveal Hidden","إظهار المخفي")
        case .undo: label("Undo","تراجع")
        case .redo: label("Redo","إعادة")
        case .key: label("Insert Location Keyframe","تسجيل مفتاح الموقع")
        case .camera: label("Camera at 2 m","كاميرا على بعد مترين")
        case .preview: label("Render Preview","رندر معاينة")
        case .save: label("Save a Copy","حفظ نسخة")
        }
    }
}

struct Reply: Decodable {
    let ready: Bool?
    let rev: Int?
    let error: String?
    let active: String?
    let frame: Int?
    let projects: [String]?
    let objects: [String]?
    let missing: [String]?
    let file: String?
}

@MainActor final class Session: ObservableObject {
    static let shared = Session()
    @Published var projects: [String] = []
    @Published var objects: [String] = []
    @Published var missing: [String] = []
    @Published var active = ""
    @Published var frame = 1
    @Published var error: String?
    @Published var file: URL?
    @Published var busy = false
    @Published var panel = false
    @Published var ready = false
    private var pendingView: (String, [String:Double])?

    // Coalesce incremental motion while Blender is processing the previous sample.
    func navigate(_ op: String, _ values: [String:Double]) {
        guard ready && !panel else { return }
        if !busy { submit(op, values); return }
        guard ["zoom", "orbit", "pan"].contains(working) else { return }
        var total = values
        if let (last, prior) = pendingView, last == op {
            for (key, value) in prior {
                total[key] = key == "scale" ? (values[key] ?? 1) * value : (values[key] ?? 0) + value
            }
        }
        pendingView = (op, total)
    }
    @Published var index = 0
    private var revision = 0
    private var token: UInt64 = 0
    private var working = ""
    let root = URL.applicationSupportDirectory.appendingPathComponent("PhoneStudio")

    func submit(_ op: String, _ fields: [String: Any] = [:]) {
        guard !busy else { return }
        var args = fields
        args["op"] = op
        args["rev"] = revision
        do {
            let data = try JSONSerialization.data(withJSONObject: args)
            token = String(decoding: data, as: UTF8.self).withCString { studio_send($0) }
            guard token != 0 else { error = label("Queue full or take too large","الطابور ممتلئ أو اللقطة كبيرة"); return }
            busy = true
            working = op
            Task {
                let start = ContinuousClock.now
                var buffer = [CChar](repeating: 0, count: 8192)
                while true {
                    let n = buffer.withUnsafeMutableBufferPointer {
                        studio_read(token, $0.baseAddress, Int32($0.count))
                    }
                    if n < 0 { buffer = Array(repeating: 0, count: Int(-n)); continue }
                    if n > 0 {
                        busy = false
                        let bytes = buffer.withUnsafeBytes { Data($0.prefix(Int(n)-1)) }
                        do { apply(try JSONDecoder().decode(Reply.self, from: bytes)) }
                        catch { self.error = error.localizedDescription }
                        return
                    }
                    if start.duration(to: .now) > .seconds(90) && working != "cancel" {
                        cancel()
                        error = label("Engine delayed. Waiting for cancellation.","تأخر المحرك. بانتظار الإلغاء.")
                    }
                    let interval = ["zoom","pan","orbit"].contains(working) ? 8 : 35
                    try? await Task.sleep(for: .milliseconds(interval))
                }
            }
        } catch { self.error = error.localizedDescription }
    }

    func cancel() {
        if busy { studio_cancel(token); working = "cancel" }
    }

    func apply(_ reply: Reply) {
        if let r = reply.rev { revision = r }
        if let issue = reply.error { pendingView = nil; error = issue; return }
        if let visible = reply.ready { ready = visible; return }
        if let a = reply.active { active = a }
        if let f = reply.frame { frame = f }
        if let items = reply.projects { projects = items }
        if let items = reply.objects { objects = items }
        if let items = reply.missing { missing = items }
        if let path = reply.file { file = root.appendingPathComponent(path); panel = true }
        if working == "open" || working == "new" {
            panel = false
            file = nil
            ready = false
            active = ""
            objects = []
        }
        if let (op, delta) = pendingView {
            pendingView = nil
            navigate(op, delta)
        }
        if working == "save" { submit("list") }
    }

    func importFile(_ url: URL) async {
        guard !busy else { return }
        busy = true
        let dst = root.appendingPathComponent("Inbox").appendingPathComponent(UUID().uuidString+"."+url.pathExtension)
        do {
            try await Self.copy(url, to: dst)
            busy = false
            submit("import", ["name": dst.lastPathComponent])
        } catch { busy = false; self.error = error.localizedDescription }
    }

    nonisolated static func copy(_ url: URL, to dst: URL) async throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        try FileManager.default.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        var coordinationError: NSError?
        var failure: Error?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { source in
            do {
                let values = try source.resourceValues(forKeys: [.isRegularFileKey,.fileSizeKey])
                guard values.isRegularFile == true, let size = values.fileSize, size <= 2_147_483_648 else {
                    throw CocoaError(.fileReadTooLarge)
                }
                try FileManager.default.copyItem(at: source, to: dst)
            } catch { failure = error }
        }
        if let failure { throw failure }
        if let coordinationError { throw coordinationError }
    }
}

struct LibraryPanel: View {
    @ObservedObject var session: Session
    @State private var importing = false
    @State private var opening: String?
    @State private var query = ""
    @State private var axis = "X"
    @State private var amount = 1.0
    @State private var snap = false
    @State private var tint = Color.blue
    @AppStorage("studio.favorites") private var favorites = ""
    @AppStorage("studio.history") private var history = ""
    @AppStorage("studio.haptics") private var haptics = true
    @AppStorage("studio.left") private var left = false
    @AppStorage("studio.advanced") private var advanced = false
    @State private var camera = false
    @Environment(\.dismiss) private var dismiss
    private var filtered: [Command] {
        Command.allCases.filter { c in
            (advanced || ![Command.isolate,.subdivide,.hide,.reveal].contains(c) || !query.isEmpty)
            && (query.isEmpty || (c.title+" "+c.rawValue+" "+c.english).localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        NavigationStack {
            List {
                if session.busy { HStack { ProgressView(); Spacer(); Button(label("Cancel","إلغاء")) { session.cancel() } } }
                if let url = session.file {
                    if url.pathExtension == "png", let image = UIImage(contentsOfFile: url.path) {
                        Image(uiImage:image).resizable().scaledToFit()
                    }
                    ShareLink(item:url) { Label(label("Share result","مشاركة النتيجة"),systemImage:"square.and.arrow.up") }
                }
                Group {
                    Picker("",selection:$session.index) {
                        Text(label("Projects","المشاريع")).tag(0)
                        Text(label("Scene","المشهد")).tag(1)
                        Text(label("Tools","الأدوات")).tag(2)
                    }.pickerStyle(.segmented)
                    if session.index == 0 { library }
                    if session.index == 1 { inspector }
                    if session.index == 2 { tools }
                }.disabled(session.busy)
            }
            .navigationTitle(label("Studio","الاستوديو"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.confirmationAction) {
                    Button(label("Done","تم")) { dismiss() }
                }
            }
            .onAppear { refresh() }
            .onChange(of: session.index) { _,_ in refresh() }
            .fileImporter(isPresented:$importing, allowedContentTypes:[.zip,UTType(filenameExtension:"blend") ?? .data]) { result in
                do {
                    let url = try result.get()
                    Task { await session.importFile(url) }
                } catch { session.error = error.localizedDescription }
            }
            .confirmationDialog(label("Replace the current scene? Save a copy first to keep edits.","استبدال المشهد الحالي؟ احفظ نسخة أولًا للاحتفاظ بالتعديلات."),isPresented:Binding(get:{opening != nil},set:{if !$0 {opening=nil}}),titleVisibility:.visible,presenting:opening) { name in
                Button(label("Continue","متابعة"), role:.destructive) {
                    if name.isEmpty { session.submit("new") } else { session.submit("open",["name":name]) }
                }
            }
            .sheet(isPresented:$camera) { CapturePanel(session:session) }
        }
    }
    func refresh() { session.submit(session.index == 0 ? "list" : "inspect") }

    @ViewBuilder var library: some View {
        Button { opening = "" } label: { Label(label("New scene","مشهد جديد"),systemImage:"plus") }
        Button { importing = true } label: { Label(label("Import .blend or ZIP","استيراد مشروع أو ZIP"),systemImage:"folder") }
        Button { session.submit("save") } label: { Label(Command.save.title,systemImage:"doc.on.doc") }
        Section(label("Open local copy","فتح نسخة محلية")) {
            if session.projects.isEmpty { Text(label("No saved projects","لا توجد مشاريع محفوظة")).foregroundStyle(.secondary) }
            ForEach(session.projects,id:\.self) { path in
                Button { opening = path } label: {
                    VStack(alignment:.leading) {
                        Text(String(path.split(separator:"/").dropFirst().joined(separator:"/")))
                        Text(String(path.prefix(8))).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                }.contextMenu {
                    Button(label("Export project folder as ZIP","تصدير مجلد المشروع ZIP")) {
                        session.submit("export",["name":path])
                    }
                }
            }
        }
    }
    @ViewBuilder var inspector: some View {
        Section(session.active) {
            Picker(label("Axis","المحور"),selection:$axis) {
                ForEach(["X","Y","Z"],id:\.self) { Text($0).tag($0) }
            }.pickerStyle(.segmented).environment(\.layoutDirection,.leftToRight)
            TextField(label("Offset","الإزاحة"),value:$amount,format:.number)
            Toggle(label("Snap to units","محاذاة للوحدة"),isOn:$snap)
            Button(label("Move on ","تحريك على ")+axis) {
                session.submit("move",["axis":axis,"value":snap ? amount.rounded() : amount])
            }
            ColorPicker(label("Material","الخامة"),selection:$tint,supportsOpacity:false)
            Button(label("Apply to mesh","تطبيق على الشبكة")) {
                let c = tint.resolve(in:EnvironmentValues())
                session.submit("material",["rgba":[c.linearRed,c.linearGreen,c.linearBlue,Float(1)].map { min(1,max(0,$0)) }])
            }
            Slider(value:Binding(get:{Double(session.frame)},set:{session.frame=Int($0)}),in:1...250,step:1) { editing in
                if !editing { session.submit("frame",["value":session.frame]) }
            }.environment(\.layoutDirection,.leftToRight).accessibilityLabel(label("Frame","الإطار"))
            Button(Command.key.title+" · \(session.frame)") { session.submit("key") }
            Button(label("Record camera take","تسجيل حركة الكاميرا")) { camera = true }
        }
        if !session.missing.isEmpty {
            Label(session.missing.joined(separator:"، "),systemImage:"exclamationmark.triangle")
        }
        ForEach(session.objects,id:\.self) { name in
            Button { session.submit("select",["name":name]) } label: {
                Label(name,systemImage:session.active == name ? "checkmark.circle.fill":"cube")
            }
        }
    }
    @ViewBuilder var tools: some View {
        TextField(label("Find a Blender command","ابحث عن أمر"),text:$query)
        Toggle(label("Advanced","متقدم"),isOn:$advanced)
        Toggle(label("Left hand","اليد اليسرى"),isOn:$left)
        Toggle(label("Haptic feedback","الاستجابة اللمسية"),isOn:$haptics)
        if !history.isEmpty {
            Text(label("Recent • ","الأخيرة • ")+history.split(separator:",").compactMap {Command(rawValue:String($0))?.title}.joined(separator:" · ")).font(.footnote)
        }
        let pins = favorites.split(separator:",").map(String.init)
        ForEach(filtered.sorted { pins.contains($0.rawValue) && !pins.contains($1.rawValue) },id:\.self) { command in
            HStack {
                Button(command.title) {
                    history = ([command.rawValue]+history.split(separator:",").map(String.init).filter{$0 != command.rawValue}.prefix(4)).joined(separator:",")
                    session.submit(command.rawValue,["meters":2])
                }.frame(minHeight:44)
                Spacer()
                Button {
                    favorites = (pins.contains(command.rawValue) ? pins.filter{$0 != command.rawValue} : pins+[command.rawValue]).joined(separator:",")
                } label: {
                    Image(systemName:pins.contains(command.rawValue) ? "star.fill":"star").frame(width:44,height:44)
                }.accessibilityLabel(label("Favorite","المفضلة"))
            }.buttonStyle(.borderless)
        }
    }
}

extension Command {
    var english: String {
        switch self {
        case .cube: "Add Cube primitive_cube_add"
        case .sphere: "Add UV Sphere primitive_uv_sphere_add"
        case .edit: "Toggle Edit Mode editmode_toggle"
        case .isolate: "Hide Unselected"
        case .reveal: "Reveal Hidden"
        case .key: "Insert Keyframe Location"
        case .preview: "Render Image"
        case .save: "Save As Mainfile"
        default: rawValue
        }
    }
}
