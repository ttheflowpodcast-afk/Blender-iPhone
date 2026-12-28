# Studio 5.2 experimental panel • 2026-12-28

Unofficial device test for iOS 26. Based on the unmodified executable in
https://github.com/ReiAyanami0/Blender-IOS/releases/download/latest/Blender.ipa
Upstream Blender 5.2 source and build instructions (GPL v3 or later)
https://github.com/ReiAyanami0/Blender-IOS/releases/download/source/Blender-source.tar.xz
https://github.com/ReiAyanami0/Blender-IOS/tree/main
Local changes and packaging source
https://github.com/ttheflowpodcast-afk/Blender-iPhone/tree/experimental/ios-5.2-panel

From the repository root use Python 3.11+ with assertions enabled.
Run `python3 packaging/package.py Blender.ipa Studio-5.2.ipa`.
This checks the input digest, changes the display name and identifier, omits obsolete signing resources and adds a Python startup panel, actions and notices. Sign for your own device before installation. Open the 3D Viewport sidebar > Studio or tap Studio in the viewport header. Test on copies of trusted projects. The native SwiftUI bridge and motion capture are absent. No on-device test or Blender Foundation endorsement.
