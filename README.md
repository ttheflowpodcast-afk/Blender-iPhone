# Madar · مَدار

محرّر مشاهد محلي للآيفون مبني على مصدر Blender 5.2.0 المجتمعي. يشغّل المحرّك نفسه أوامر المشهد والملفات والرندر. واجهة الهاتف الجديدة مكتوبة بـ SwiftUI وUIKit. يقتصر التنقّل الرئيس على الرئيسية والمكتبة والأصول.

**الحالة الحالية** اختُبر مسار Swift وC++ وBlender والملفات والرندر على Linux. لم يكتمل بناء Apple ولم يصدر IPA لهذه النسخة. لا تستخدم ملفات التطبيق القديمة لتجربة هذا الهدف. يدعم المشروع iPhone فقط ويستهدف iOS 26.0 وفق إعدادات المنفذ المثبّت.

[آخر حالة](STATUS.md) · [نقل المحرّك](docs/PORTING.md) · [التغطية](docs/COMPATIBILITY.md) · [نتائج الاختبار](docs/QA.md)

## تجربة المشهد اليوم

افتح [Kora.blend](Madar/Resources/Kora.blend) في Blender 5.2.0 على الكمبيوتر مع تعطيل التشغيل التلقائي للسكربتات. اضغط F12 لرندر المشهد. استُخدمت 72 عيّنة للغلاف و8 عينات لملف التمرين. المجسّمات والخامات والإضاءة والكاميرا قابلة للتعديل.

![Kora · Cycles](Madar/Resources/Kora.png)

## العمل على Mac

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

### استخدام المحرّر بعد نجاح بناء iOS

افتح مشروعًا من «الملفات» أو أنشئ نسخة من قالب Kora. استخدم ZIP يجمع ملف المشروع والأصول بمساراتها النسبية. تُحفظ التعديلات داخل مكتبة التطبيق. اختر المجسّم ثم المحور واسحب المقبض أو شريط الدقة. اضغط الرقم لإدخال قيمة مثل ١٠٠ سم. من قائمة اسم المشروع احفظ نسخة باسم آخر. افتح الكاميرا لاختيار اتجاه اللقطة والعدسة، ثم راجع المفاتيح في الخط الزمني. يتيح التصدير معاينة الإطار ثم إخراج صورة أو تسلسل فيديو صامت. لا تزال هذه الخطوات بانتظار التحقق على iOS.

المشروع مستقل عن Blender Foundation. تتطلب أي عملية توزيع مراجعة تراخيص المحرك والمكتبات والعلامات وإتاحة المصدر المقابل والتحقق من شروط Apple. هذه حزمة تطوير محلية.
