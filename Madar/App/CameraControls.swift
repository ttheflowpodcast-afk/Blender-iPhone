import SwiftUI

private enum PilotAxis: String, CaseIterable {
  case right, up, forward, pan, tilt, roll
  var label: String {
    switch self {
    case .right: return tr("Slide")
    case .up: return tr("Lift")
    case .forward: return tr("Dolly")
    case .pan: return tr("Pan")
    case .tilt: return tr("Tilt")
    case .roll: return tr("Roll")
    }
  }
  var rotation: Bool { self == .pan || self == .tilt || self == .roll }
}

struct CameraControls: View {
  let scene: Snapshot
  @Binding var visible: Bool
  @EnvironmentObject private var session: SessionModel
  @Environment(\.scenePhase) private var phase
  @State private var axis = PilotAxis.forward
  @State private var fine = false
  @State private var value = 0.0
  @State private var editing = false
  @State private var input = ""
  @State private var gesture: String?
  @GestureState private var dragging = false
  private var step: Double { axis.rotation ? (fine ? 0.1 : 1) : (fine ? 0.01 : 0.1) }
  private var span: Double { step * (axis.rotation ? 45 : 20) }
  private var unit: String { axis.rotation ? "°" : " m" }
  private var amount: Double? {
    let normalized = input.map { ch in ch.wholeNumberValue.map(String.init) ?? String(ch) }.joined()
      .replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "٫", with: ".")
      .replacingOccurrences(of: "−", with: "-")
    guard let n = Double(normalized), n.isFinite, abs(n) <= (axis.rotation ? 360 : 1000), n != 0
    else { return nil }
    return n
  }
  private func send(_ n: Double, final: Bool) {
    let id = gesture ?? UUID().uuidString
    gesture = final ? nil : id
    session.send(
      final ? "cameraCommit" : "cameraSlide", ["value": n, "axis": axis.rawValue, "gesture": id])
    if final {
      value = 0
      feedback()
    }
  }
  private func cancel() {
    if gesture != nil {
      session.send("cameraCancel")
      gesture = nil
    }
    value = 0
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 4) {
        Menu {
          ForEach(PilotAxis.allCases, id: \.self) { option in
            Button {
              axis = option
              feedback()
            } label: {
              Label(
                option.label,
                systemImage: axis == option
                  ? "checkmark" : (option.rotation ? "rotate.3d" : "move.3d"))
            }
          }
        } label: {
          HStack(spacing: 4) {
            Text(axis.label).bold()
            Image(systemName: "chevron.down").font(.caption)
          }
          .frame(minWidth: 58, minHeight: 44)
        }.accessibilityLabel("Camera axis")
        Spacer(minLength: 0)
        Button {
          input = ""
          editing = true
        } label: {
          Text(String(format: "%+.2f", value) + unit).monospacedDigit().lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(minWidth: 76, minHeight: 44)
        }.accessibilityLabel("Enter camera offset")
        Button {
          fine.toggle()
          feedback()
        } label: {
          Image(systemName: "scope").frame(width: 44, height: 44).background(
            fine ? Color.accentColor : .clear, in: Circle()
          )
          .foregroundStyle(fine ? Color.white : Color.primary)
        }.accessibilityLabel("Fine control").accessibilityValue(Text(fine ? tr("On") : tr("Off")))
        Button {
          cancel()
          visible = false
        } label: {
          Glyph("checkmark", "Done")
        }
      }.disabled(gesture != nil)
      HStack(spacing: 6) {
        Button {
          send(-step, final: true)
        } label: {
          Glyph("minus", "Decrease")
        }.disabled(gesture != nil)
        GeometryReader { proxy in
          let travel = max(1, proxy.size.width / 2 - 12)
          ZStack {
            Capsule().fill(.secondary.opacity(0.13)).frame(height: 8)
            HStack(spacing: 0) {
              ForEach(0..<21, id: \.self) { index in
                Rectangle().fill(.secondary.opacity(0.5)).frame(
                  width: 1, height: index % 5 == 0 ? 18 : 8
                )
                .frame(maxWidth: .infinity)
              }
            }
            Capsule().fill(Color.accentColor).frame(width: 9, height: 30)
              .offset(x: travel * CGFloat(value / span))
          }.frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
            .gesture(
              DragGesture(minimumDistance: 2).updating($dragging) { _, flag, _ in flag = true }
                .onChanged { drag in
                  value = min(1, max(-1, Double(drag.translation.width / travel))) * span
                  send(value, final: false)
                }.onEnded { _ in if gesture != nil { send(value, final: true) } })
        }.frame(height: 44)
          .accessibilityElement().accessibilityLabel(Text(axis.label))
          .accessibilityValue(Text(String(format: "%.2f", step) + unit))
          .accessibilityAdjustableAction { direction in
            send(direction == .increment ? step : -step, final: true)
          }
        Button {
          send(step, final: true)
        } label: {
          Glyph("plus", "Increase")
        }.disabled(gesture != nil)
      }.environment(\.layoutDirection, .leftToRight)
      if let xyz = scene.cameraPosition, xyz.count == 3 {
        Text(verbatim: String(format: "X %.2f   Y %.2f   Z %.2f m", xyz[0], xyz[1], xyz[2]))
          .font(.caption.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6).foregroundStyle(
            .secondary
          )
          .environment(\.layoutDirection, .leftToRight)
      }
    }.padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: 410).modifier(Floating())
      .onChange(of: dragging) { _, flag in if !flag { cancel() } }
      .onDisappear { cancel() }
      .onChange(of: phase) { _, state in if state != .active { cancel() } }
      .alert(Text(axis.label + unit), isPresented: $editing) {
        TextField("Signed offset", text: $input).keyboardType(.numbersAndPunctuation)
        Button("Apply") { if let n = amount { send(n, final: true) } }.disabled(amount == nil)
        Button("Cancel", role: .cancel) {}
      } message: {
        Text(axis.rotation ? tr("Relative angle in degrees") : tr("Relative distance in metres"))
      }
  }
}
