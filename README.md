<div align="center">
  <img src="Madar/Resources/Madar.png" width="88" height="88" alt="Madar">
  <h1>مَدار · Madar 2.0.1</h1>
  <p>محرّر مشاهد للآيفون · iOS 26+ · Blender 5.2.0</p>
  <h2><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0.1-beta.2/Madar-2.0.1-201-iPhone.ipa">تحميل Madar للآيفون ‎.ipa‎</a></h2>
  <p><a href="IPA/">مركز التحميل</a>　·　<a href="docs/install-ar.md">التوقيع والتثبيت</a>　·　<a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/madar-2.0.1-beta.2">صفحة الإصدار</a></p>
</div>

**نسخة تجريبية غير موقّعة** بحجم 161.6 MiB. تحتاج إلى توقيع شخصي قبل التثبيت. لم يُختبر التشغيل على آيفون فعلي بعد. خذ نسخة احتياطية من مشروعاتك. يحمل التطبيق معرّف البناء 200 نفسه `org.madar.editor`. اختبره في حاوية منفصلة قبل استخدام ملفاتك المهمة.

## الجديد في البناء 201

- إخفاء شريط أدوات Blender المكتبي عند استعادة المشهد، وتصحيح مسار «متابعة» عند تغيّر مجلّد الحاوية.
- تثبيت زر التصدير خارج منطقة التمرير وضبط المعاينة على نسبة أبعاد المشهد.
- أدوات اختيارية للعمق والأقنعة والوسوم. تختار النموذج وتوافق على تنزيله من Apple. لا يتطلب التحرير والحفظ والرندر الأساسي تنزيل نموذج.

[تجربة التحديث بالعربية](docs/Madar-201-ar.md) · [الاختبارات وحدودها](docs/Madar-201-verification.md)

## جرّب أول مشهد

1. افتح «الأصول» واختر قالب Kora، أو افتح ملف ‎.blend‎ من «الملفات». ضع المشروع مع خاماته داخل ZIP واحد للاحتفاظ بالمسارات النسبية.
2. حدّد المجسّم ثم اختر المحور واسحب المقبض أو شريط الدقة. اضغط الرقم واكتب مثلًا **١٠٠ سم**. ستجد التراجع والإعادة في الأعلى.
3. اختر الكاميرا لتغيير العدسة ونسبة اللقطة بين 9:16 و16:9. يمكن تسجيل حركة الهاتف أو استخدام التحكّم اليدوي. راجع المفاتيح في الخط الزمني.
4. احفظ نسخة من قائمة اسم المشروع، ثم جرّب معاينة إطار قبل تصدير PNG أو MP4 صامت.

<p align="center"><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0.1-beta.2/Madar-Kora.blend"><img src="Madar/Resources/Kora.png" width="340" alt="رندر مشهد Kora بواسطة Cycles"></a></p>

<p align="center"><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0.1-beta.2/Madar-Kora.blend">تحميل مشهد Kora القابل للتحرير</a> · الصورة رندر من المشهد</p>

## ما اختُبر

جمّع [GitHub Actions](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52954460885) واجهة SwiftUI وجسر C++ باستخدام Xcode لحزمة iPhoneOS. يستخدم هذا الإصدار الملف التنفيذي المجتمعي لمحرك Blender 5.2.0 مع تعديل الربط وإزالة مكتبات إزالة التشويش. اختُبرت ملفات المشهد والحركة بعينات مصطنعة والرندر على Linux. يظل تشغيل Metal واللمس والحساسات وترميز الفيديو على الهاتف بانتظار التحقق.

[بناء المشروع](docs/madar-build.md) · [الاختبارات](docs/QA.md) · [التوافق والحدود](docs/COMPATIBILITY.md) · [المصدر المقابل للمحرّك](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Blender-source.tar.xz) · [الإصدارات السابقة](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases)

Unofficial project independent of Blender Foundation. See the [notices](Madar/Kit/NOTICE.md), [GPLv2](COPYING) and [GPLv3](docs/GPL-3.0.txt).
