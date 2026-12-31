import MetalKit
import UIKit

// Blender's timer calls this after its first window has been attached to a scene.
@_cdecl("madar_install")
public func installInBlender() -> Int32 {
  guard Thread.isMainThread else { return 0 }
  return MainActor.assumeIsolated {
    let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .filter {
        $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive
      }
      .flatMap { $0.windows }
      .filter { !$0.isHidden }
      .sorted { $0.isKeyWindow && !$1.isKeyWindow }
    guard
      let controller = windows.compactMap({ $0.rootViewController }).first(where: {
        guard let surface = $0.viewIfLoaded as? MTKView, surface.window != nil,
          surface.layer is CAMetalLayer, !surface.bounds.isEmpty
        else { return false }
        return $0.modalPresentationStyle == .fullScreen && surface.device != nil
      })
    else { return 0 }
    if controller.view.viewWithTag(0x4D4144) != nil { return 1 }
    guard controller.children.isEmpty else { return 0 }
    let previous = controller.view.gestureRecognizers ?? []
    madarAttach(Unmanaged.passUnretained(controller).toOpaque())
    guard let child = controller.children.first, child.view.superview === controller.view else {
      return 0
    }
    child.view.tag = 0x4D4144
    previous.forEach { $0.isEnabled = false }
    return 1
  }
}
