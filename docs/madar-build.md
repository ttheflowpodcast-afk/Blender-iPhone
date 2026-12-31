## Madar 2.0.3 · Beta 4 (203)

[Arabic walkthrough](Madar-203-ar.md) · [Build, evidence and open checks](Madar-203-verification.md)

[Unsigned iPhone IPA](../IPA/) · [Build and Blender tests](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53045913933) · [Release validation](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53047042625)

Xcode 26.6 compiled and linked MadarKit for arm64 iPhoneOS and checked Swift against the simulator SDK. The app has no startup download or bundled weights. Ad-hoc signing and strict verification passed on a disposable copy including all 18 dylibs, llama and MadarKit. Personal provisioning, physical iPhone, LiveContainer, account sign-in and live inference tests remain open.

---

# Reproducing the Madar 2.0.3 beta IPA

The shipping beta uses the pinned community Blender 5.2.0 iOS executable and an iPhoneOS framework compiled from the Madar Swift and C++ sources. This is separate from the full source port. The public GitHub Apple Silicon job for that route could not acquire a runner and was cancelled after 15 minutes. The beta runs on the standard Intel Mac runner targeting arm64 iPhoneOS.

From a clean checkout of the madar-2.0.3-beta.4 tag, select the same Xcode 26 installation as the [verified workflow](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53045913933), and use Python 3.12. Review the [notice](../Madar/Kit/NOTICE.md), [binary lock](../Madar/Kit/Engine.json) and [source lock](../Madar/Engine.lock.json).

```bash
bash Madar/Kit/build.sh
url=$(python3 -c 'import json; print(json.load(open("Madar/Kit/Engine.json"))["binary"])')
curl --retry 3 -fsSL "$url" -o build/engine.ipa
python3 Madar/Kit/package.py build/engine.ipa dist/Madar-2.0.3-203-iPhone.ipa
python3 Madar/Kit/package.py --verify dist/Madar-2.0.3-203-iPhone.ipa
shasum -a 256 dist/Madar-2.0.3-203-iPhone.ipa
```

The input archive digest must match exactly. MadarKit connects to the existing GHOST MTKView and exposes the bounded native exchange to embedded CPython. stage.py selects the framework bridge and adds a mount check to the timer. The device executable's shared library load list is updated using Apple's install_name_tool. The image filter runtime and unused OSL libraries are left out of the app. DisabledFilter.c satisfies the imported filter ABI with no supported devices, no handles, and no filtering. The package audit checks application and framework identities, device Mach-O headers, dependency references, icon resources, localization, exact startup code and the bundled editable project. Rebuilds may differ in archive timestamps and compiler metadata.

The Linux wrapper uses the same startup scripts and native exchange with a test-only thread check in place of UIKit mounting. Run with BLENDER set to the Linux 5.2.0 executable and the dependencies listed below.

```bash
bash Madar/Kit/test.sh
bash Madar/Tools/hd.sh
```

For the matching upstream source download [Blender-source.tar.xz](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Blender-source.tar.xz). It matches the pinned SHA-256 05031d1c44a2a74f9e3b56f05455424e56c056f9b326313df6a57241b3a6fe7f. The GitHub source archive at the tag contains Madar's added code, modifications and rebuild scripts.

---

## مسار التطوير من المصدر



تحتاج إلى Mac بمعالج Apple Silicon وXcode 26 أو أحدث مع حزم iOS وSimulator، بالإضافة إلى CMake ومترجمات Xcode وPython 3.11+ وGit LFS وrsync وxz. فعّل Xcode الكامل. ابدأ من جذر المشروع. لا تضع بيانات توقيع في الملفات.

```bash
bash Madar/Tools/units.sh
bash Madar/Tools/apple.sh check
bash Madar/Tools/apple.sh simulator-check
bash Madar/Tools/fetch.sh
bash Madar/Tools/apple.sh generate
bash Madar/Tools/apple.sh tools
bash Madar/Tools/apple.sh device
```

يفحص الأمران check وsimulator-check أنواع Swift بواسطة SDK المناسب. يجلب fetch المصدر والتبعيات المقفلة. ينشئ generate مشروع البناء ويفحص الوجهات المتاحة. ابحث عن مخطط Madar في build/madar-iphoneos-arm64/Blender.xcodeproj. يُبنى المحرّك ضمن هدف التطبيق، وتعمل مولّدات الشيفرة على Mac. يضع أمر device الحزمة غير الموقّعة داخل dist فقط عند نجاح البناء والتدقيق. لا يثبّت الأمر التطبيق على الهاتف. يتطلب التثبيت الفعلي توقيعًا معتمدًا وخطوة منفصلة لم تُنفّذ.

### تجربة المحاكي

يلزم توفير التبعيات المبنية لـ arm64-iphonesimulator في مجلد مستقل بنفس هيكل تبعيات الجهاز. لا يشمل قفل المصدر مكتبات جاهزة للمحاكي. اختر معرّف محاكي iPhone 16e تجريبيًا وشغّله وحده. يغيّر الاختبار سمة هذا المحاكي ويحتفظ بالصور داخل ملفات xcresult.

```bash
xcrun simctl list devices available
export MADAR_SIM_LIBS="/absolute/path/to/ios-simulator_arm64"
export MADAR_SIM_ID="YOUR_BOOTED_SIMULATOR_UDID"
bash Madar/Tools/apple.sh simulator
bash Madar/Tools/apple.sh simulator-test
```

## اختبار المضيف

يعمل اختبار المحرّك التفاعلي على Linux x86_64 مع Blender 5.2.0 وSwift وClang وC++17 ورؤوس Python وXvfb وxauth وMesa وFFmpeg بدعم H.264 وHEVC وshasum. يحتاج مجلد البناء إلى صلاحية التنفيذ. يجهّز كل اختبار مجلدًا مؤقتًا خاصًا به.

```bash
export BLENDER="/absolute/path/to/blender-5.2.0-linux-x64/blender"
bash Madar/Tools/check.sh
bash Madar/Tools/hd.sh
bash Madar/Tools/bench.sh
```

يحتوي build/madar-last على مسار آخر تجربة. لإعادة فحص نسخة محفوظة بشكل مستقل على Mac أو Linux، ضع ملف الخامة لون.png بجوار النسخة ثم شغّل الأمر الآتي مع تعيين BLENDER إلى الملف التنفيذي المحلي.

```bash
"$BLENDER" -b --disable-autoexec --python-exit-code 1 "/absolute/path/to/RoundTrip.blend" -P Madar/Tests/reopen.py
```
