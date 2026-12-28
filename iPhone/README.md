# مدار | Madar for iPhone

نسخة معاينة مستقلة لتحرير لقطات الفيديو المحلية بنظام iOS 26. المعرّف الجديد `studio.madar.iphone.shots`. لا تحذف تطبيق Studio القديم. استخدم توقيعك الشخصي عبر Sideloadly أو AltStore Classic لملف IPA غير الموقّع. لا توجد مكتبات مضمّنة تحتاج إلى توقيع منفصل.

1. افتح لقطة **العقدة الشمسية** أو استورد MP4 أو MOV من تطبيق الملفات. يحتفظ مدار بنسخة محلية من الملف المستورد.
2. اسحب الطرفين البرتقاليين للقص. اسحب فوق الصور المصغرة لتغيير الوقت. اختر الأبعاد لتجربة 9:16 أو 16:9 أو 1:1. تدوير الهاتف يغيّر الترتيب فقط.
3. للتأطير قرّب بإصبعين واسحب داخل الصورة. للحركة اختر **البداية** واضبط الإطار ثم **النهاية** واضبط التكبير والموضع. اضغط التشغيل لمعاينة الانتقال. السهم الدائري تحت الحركة يعيد التأطير الأصلي. يمكن تعطيل الاهتزاز من زر الإعدادات في المكتبة.
4. اضغط **تصدير** ثم اختر فيديو MP4 أو الإطار الحالي PNG واحفظه من قائمة المشاركة. تظل تعديلات القص والسرعة والتأطير محفوظة محليًا. حذف مشروع من المكتبة يزيل النسخة المحلية وتعديلاتها فقط.

هذه النسخة لا تفتح ملفات ‎.blend‎ ولا تحتوي على محرر Blender ثلاثي الأبعاد. العينة مصيّرة باستخدام Blender 5.3.1. ملف Orbit.blend المرفق منفصل ومخصّص لبرنامج Blender على الكمبيوتر. لا يوجد اتصال بشبكة أو حساب أو رفع ملفات.

## Engineering notes

UIKit scene lifecycle and AVFoundation media composition. No existing app executable, runtime loading, Blender desktop windows or Python on device. Output is SDR-oriented with a long side up to 1920 pixels, a short side up to 1080 and a nominal source frame rate capped at 60 fps. Very long clips, variable frame rates, HEVC, HDR and track orientation need device tests. The app keeps up to 40 undo states in memory. Previewing timing and crop on the device, signing, hardware haptics, playback and exports still require validation.

Use **bash Build/verify.sh** in this directory. Dependencies are Python 3.11+, C++17 and Xcode 26 on macOS. The alternate Linux build uses clang 17 and upstream LLVM ld64.lld 19. The compact Objective-C API declarations and link descriptors are used only in the Linux path. This cross-build does not establish compatibility with an Apple SDK or physical iPhone. Run the same script on macOS for SDK validation. Install the generated IPA after signing. The output is in ../dist. To render the geometry review board, compile Tests/Board.cc and Core/Edit.cc together, redirect the program's SVG output into a folder with Solar.jpg and Mark.png, then open with Inkscape.

Blender v5.3.1 source 6dba84d904e6d8ed72ba6c96396bd0417bf821b5. Core/Easing.inc uses the cubic ease-in/out function from source/blender/blenlib/intern/easing.cc under BSD-3-Clause (see Resources/BSD.txt). No claim of a local full Blender port. The included 48-frame loop was made in Blender with Build/demo.py. Reproduce in a fresh Blender process as follows.

```sh
mkdir -p output/frames
blender -b -t 3 --factory-startup --disable-autoexec --python-exit-code 1 -P Build/demo.py -- "$PWD/output"
ffmpeg -framerate 24 -i output/frames/%04d.png -c:v libx264 -pix_fmt yuv420p -crf 16 -g 12 -movflags +faststart output/Orbit.mp4
```
