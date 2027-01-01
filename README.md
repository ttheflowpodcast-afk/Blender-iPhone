<div align="center">
  <img src="Madar/Resources/Madar.png" width="88" height="88" alt="Madar">
  <h1>مَدار · Madar 2.0.4</h1>
  <p>محرّر مشاهد للآيفون · iOS 26+ · Blender 5.2.0</p>
  <h2><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0.4-beta.5/Madar-2.0.4-204-iPhone.ipa">تحميل Madar للآيفون ‎.ipa‎</a></h2>
  <p><a href="IPA/">مركز التحميل</a>　·　<a href="docs/install-ar.md">التوقيع والتثبيت</a>　·　<a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/madar-2.0.4-beta.5">صفحة الإصدار</a></p>
</div>

**نسخة تجريبية غير موقّعة** بحجم 167.5 MiB. تحتاج إلى توقيع شخصي قبل التثبيت. لم يُختبر التشغيل على آيفون فعلي بعد. خذ نسخة احتياطية من مشروعاتك. يحمل التطبيق معرّف البناء 203 نفسه `org.madar.editor`. اختبره في حاوية منفصلة قبل استخدام ملفاتك المهمة.

## الجديد في البناء 204

- افتح مشروعًا واختر **ChatGPT ← تعديل**. اكتب «أضف كرة وارفعها مترًا واجعلها ذهبية». راجع الخطوات واضغط **تطبيق في Blender**. تظهر نتيجة التنفيذ في المحادثة.
- يدعم المحرر 43 أمرًا للنمذجة والخامات والإضاءة والكاميرا والتحريك والتصدير. يمكنك تفعيل التنفيذ التلقائي للتعديلات البسيطة. يتطلب الحذف تأكيدًا منفصلًا ويحفظ مَدار نسخة أمان محلية قبل التحرير.
- يعرض زر **إدارة الاستخدام** وحدات النص التي أبلغت بها الخدمة ويفتح صفحة الخطة الرسمية. تتوقف الرسائل عند تلقي إشعار بلوغ الحد. لا يقدّر التطبيق النسبة المتبقية.
- تُرسل رسائلك وسياق المحادثة إلى OpenAI بحساب مؤهل. مشاركة بيانات المشهد اختيارية. اختُبر التنفيذ ببيانات محادثة اصطناعية. لم يُختبر اتصال حساب فعلي بهذا الإصدار.

[تجربة التحديث بالعربية](docs/Madar-204-ar.md) · [الاختبارات وحدودها](docs/Madar-204-verification.md)

## جرّب أول مشهد

1. افتح «الأصول» واختر قالب Kora، أو افتح ملف ‎.blend‎ من «الملفات». ضع المشروع مع خاماته داخل ZIP واحد للاحتفاظ بالمسارات النسبية.
2. حدّد المجسّم ثم اختر المحور واسحب المقبض أو شريط الدقة. اضغط الرقم واكتب مثلًا **١٠٠ سم**. ستجد التراجع والإعادة في الأعلى.
3. اختر الكاميرا لتغيير العدسة ونسبة اللقطة بين 9:16 و16:9. يمكن تسجيل حركة الهاتف أو استخدام التحكّم اليدوي. راجع المفاتيح في الخط الزمني.
4. احفظ نسخة من قائمة اسم المشروع، ثم جرّب معاينة إطار قبل تصدير PNG أو MP4 صامت.

<p align="center"><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0.4-beta.5/Madar-Kora.blend"><img src="Madar/Resources/Kora.png" width="340" alt="رندر مشهد Kora بواسطة Cycles"></a></p>

<p align="center"><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0.4-beta.5/Madar-Kora.blend">تحميل مشهد Kora القابل للتحرير</a> · الصورة رندر من المشهد</p>

## ما اختُبر

جمّع [GitHub Actions](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53126991051) واجهة SwiftUI وجسر C++ باستخدام Xcode لحزمة iPhoneOS. يستخدم هذا الإصدار الملف التنفيذي المجتمعي لمحرك Blender 5.2.0 مع تعديل الربط وإزالة مكتبات إزالة التشويش. اختُبرت ملفات المشهد والحركة بعينات مصطنعة والرندر على Linux. يظل تشغيل Metal واللمس والحساسات وترميز الفيديو على الهاتف بانتظار التحقق.

[بناء المشروع](docs/madar-build.md) · [الاختبارات](docs/QA.md) · [التوافق والحدود](docs/COMPATIBILITY.md) · [المصدر المقابل للمحرّك](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Blender-source.tar.xz) · [الإصدارات السابقة](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases)

Unofficial project independent of Blender Foundation. See the [notices](Madar/Kit/NOTICE.md), [GPLv2](COPYING) and [GPLv3](docs/GPL-3.0.txt).
