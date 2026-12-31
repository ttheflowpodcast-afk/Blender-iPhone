## مَدار 2.0.1 · مصدر محلي للبناء 201

[تجربة الإصلاحات والذكاء المحلي](docs/Madar-201-ar.md) · [بناء 201 والتحقق](docs/Madar-201-verification.md)

التنزيل القديم أدناه يخص البناء 200. لم يُنشر تحديث 201 ولم يُبنَ ملف IPA له.

---

<div align="center">
  <img src="Madar/Resources/Madar.png" width="88" height="88" alt="Madar">
  <h1>مَدار · Madar 2.0</h1>
  <p>محرّر مشاهد للآيفون · iOS 26+ · Blender 5.2.0</p>
  <h2><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0-beta.1/Madar-2.0-iPhone.ipa">تحميل Madar للآيفون ‎.ipa‎</a></h2>
  <p><a href="IPA/">مركز التحميل</a>　·　<a href="docs/install-ar.md">التوقيع والتثبيت</a>　·　<a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/madar-2.0-beta.1">صفحة الإصدار</a></p>
</div>

**نسخة تجريبية غير موقّعة** بحجم 161.3 MiB. تحتاج إلى توقيع شخصي قبل التثبيت. لم يُختبر التشغيل على آيفون فعلي بعد. خذ نسخة احتياطية من مشروعاتك. معرّف التطبيق الجديد `org.madar.editor` مستقل عن النسخ السابقة.

## جرّب أول مشهد

1. افتح «الأصول» واختر قالب Kora، أو افتح ملف ‎.blend‎ من «الملفات». ضع المشروع مع خاماته داخل ZIP واحد للاحتفاظ بالمسارات النسبية.
2. حدّد المجسّم ثم اختر المحور واسحب المقبض أو شريط الدقة. اضغط الرقم واكتب مثلًا **١٠٠ سم**. ستجد التراجع والإعادة في الأعلى.
3. اختر الكاميرا لتغيير العدسة ونسبة اللقطة بين 9:16 و16:9. يمكن تسجيل حركة الهاتف أو استخدام التحكّم اليدوي. راجع المفاتيح في الخط الزمني.
4. احفظ نسخة من قائمة اسم المشروع، ثم جرّب معاينة إطار قبل تصدير PNG أو MP4 صامت.

<p align="center"><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0-beta.1/Madar-Kora.blend"><img src="Madar/Resources/Kora.png" width="340" alt="رندر مشهد Kora بواسطة Cycles"></a></p>

<p align="center"><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0-beta.1/Madar-Kora.blend">تحميل مشهد Kora القابل للتحرير</a> · الصورة رندر من المشهد</p>

## ما اختُبر

جمّع [GitHub Actions](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52912817614) واجهة SwiftUI وجسر C++ باستخدام Xcode لحزمة iPhoneOS. يستخدم هذا الإصدار الملف التنفيذي المجتمعي لمحرك Blender 5.2.0 مع تعديل الربط وإزالة مكتبات إزالة التشويش. اختُبرت ملفات المشهد والحركة بعينات مصطنعة والرندر على Linux. يظل تشغيل Metal واللمس والحساسات وترميز الفيديو على الهاتف بانتظار التحقق.

[بناء المشروع](docs/madar-build.md) · [الاختبارات](docs/QA.md) · [التوافق والحدود](docs/COMPATIBILITY.md) · [المصدر المقابل للمحرّك](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Blender-source.tar.xz) · [الإصدارات السابقة](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases)

Unofficial project independent of Blender Foundation. See the [notices](Madar/Kit/NOTICE.md), [GPLv2](COPYING) and [GPLv3](docs/GPL-3.0.txt).
