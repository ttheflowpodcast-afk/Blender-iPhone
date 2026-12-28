import ARKit
import AVFoundation
import SwiftUI
import CoreMotion

@MainActor final class Recorder: NSObject, ObservableObject, ARSessionDelegate {
    let session = ARSession()
    let motion = CMMotionManager()
    @Published var state = ""
    @Published var recording = false
    @Published var count = 0
    var rows = [[Double]]()
    private var orientation = UIInterfaceOrientation.portrait
    private var screen: UIInterfaceOrientation {
        (UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene)?.interfaceOrientation ?? .portrait
    }
    func start(rotationOnly: Bool) async {
        stop()
        orientation = screen
        if rotationOnly {
            guard motion.isDeviceMotionAvailable else { state=label("Motion unavailable","الحركة غير متاحة"); return }
            recording=true
            motion.deviceMotionUpdateInterval=1/60
            motion.startDeviceMotionUpdates(to:.main) { [weak self] data,_ in
                guard let data else { return }
                let q = data.attitude.quaternion
                let t = data.timestamp
                Task { @MainActor in
                    guard let self else { return }
                    self.append(t,[0,0,0,q.w,q.x,q.y,q.z])
                }
            }
        } else {
            guard ARWorldTrackingConfiguration.isSupported, await AVCaptureDevice.requestAccess(for:.video), !Task.isCancelled else {
                state=label("Camera unavailable. Try rotation only.","الكاميرا غير متاحة. جرّب الدوران فقط.")
                return
            }
            let config = ARWorldTrackingConfiguration()
            config.worldAlignment = .gravity
            session.delegateQueue = .main
            session.delegate = self
            session.run(config,options:[.resetTracking,.removeExistingAnchors])
            recording = true
        }
        rows.removeAll(keepingCapacity:true)
        count=0
        state=label("Waiting for tracking","بانتظار التتبّع")
    }
    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        MainActor.assumeIsolated {
            guard recording else { return }
            guard case .normal = frame.camera.trackingState else {
                if !rows.isEmpty { interrupted() }
                return
            }
            let m = frame.camera.viewMatrix(for:orientation).inverse
            let p = m.columns.3
            let q = simd_quatf(m).normalized
            append(frame.timestamp,[Double(p.x),Double(p.y),Double(p.z),Double(q.real),Double(q.imag.x),Double(q.imag.y),Double(q.imag.z)])
        }
    }
    nonisolated func sessionWasInterrupted(_ session: ARSession) {
        Task { @MainActor in interrupted() }
    }
    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        Task { @MainActor in interrupted() }
    }
    func append(_ time: Double,_ data:[Double]) {
        guard recording else { return }
        guard orientation == screen else { interrupted();return }
        if let prev=rows.last {
            let dt=time-prev[0]
            if dt > 0.25 { interrupted();return }
            if dt < 1/65 { return }
        }
        rows.append([time]+data)
        count=rows.count
        state=label("Recording","تسجيل")
        if count >= 3000 { stop() }
    }
    func interrupted() { stop(); state=label("Tracking interrupted","انقطع التتبّع") }
    func stop() {
        recording=false
        motion.stopDeviceMotionUpdates()
        session.pause()
        state=label("Stopped","متوقف")
    }
}
struct CapturePanel: View {
    @ObservedObject var session: Session
    @StateObject private var recorder = Recorder()
    @Environment(\.scenePhase) var phase
    @Environment(\.dismiss) var dismiss
    @State var rotationOnly=false
    @State var ground=false
    @State var gain=1.0
    @State var request: Task<Void,Never>?
    var body: some View {
        Form {
            Label(recorder.state+" · \(recorder.count)",systemImage:recorder.recording ? "record.circle":"video")
            Toggle(label("Rotation only","دوران فقط"),isOn:$rotationOnly).disabled(recorder.recording)
            Toggle(label("Level travel","حركة أفقية"),isOn:$ground)
            Stepper(label("Gain","المضاعف")+" ×\(gain.formatted())",value:$gain,in:0.25...8,step:0.25)
            if recorder.recording {
                Button(label("Stop","إيقاف")) { recorder.stop() }
            } else {
                Button(label("Record a new take","تسجيل لقطة جديدة")) {
                    request?.cancel()
                    request=Task { await recorder.start(rotationOnly:rotationOnly) }
                }
                Button(label("Apply to a new camera","تطبيق على كاميرا جديدة")) {
                    session.submit("capture",["rows":recorder.rows,"ground":ground,"gain":gain])
                    dismiss()
                }.disabled(recorder.count<2)
            }
        }.onDisappear { request?.cancel(); recorder.stop() }
        .onChange(of:phase) { _,value in if value != .active { request?.cancel(); recorder.stop() } }
    }
}
