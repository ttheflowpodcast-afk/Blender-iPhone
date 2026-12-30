# Studio Orbit 2.1 للآيفون

**[⬇ تنزيل IPA للآيفون](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-orbit-2.1-beta.1/Studio-Orbit-2.1-iPhone.ipa)** · [صفحة الإصدار](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/studio-orbit-2.1-beta.1) · [دليل التثبيت والتحكم](docs/install-ar.md) · [نتائج الاختبارات](docs/status.md)

نسخة تجريبية غير رسمية للآيفون بنظام **iOS 26 أو أحدث**. تضم محرّك [Blender 5.2.0 المجتمعي](https://github.com/ReiAyanami0/Blender-IOS) وواجهة UIKit بالعربية والإنجليزية. رقم الحزمة 5.2.2. التوقيع والتشغيل على جهاز حقيقي قيد التحقق.

## ابدأ هنا

1. اضغط رابط التنزيل أعلاه. إذا لم يبدأ التنزيل، افتح [صفحة الإصدار](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/studio-orbit-2.1-beta.1) في Safari أو على الكمبيوتر، ثم اختر **Studio-Orbit-2.1-iPhone.ipa** من قسم **Assets**.
2. اترك ملف IPA كما هو. انسخ مشاريعك احتياطيًا قبل التحديث ثم وقّع التطبيق والمكوّن المضمّن معًا.
3. اختر **ابدأ التحرير** للمشهد الافتراضي أو **فتح ملف ‎.blend‎** لنسخة محلية موثوقة. يمكنك استخدام [مشهد تجريبي](examples/Studio-Scene.zip) بعد فك الضغط. لا يجمع الاستيراد الخامات الخارجية.
4. اختر مجسمًا واسحب المقبض البرتقالي بجواره، أو اضبط المحور بالمسطرة أو بإدخال الرقم. بدّل إلى الكاميرا لاختيار 9:16 أو 16:9، وإلى التحريك لمعاينة الخط الزمني.
5. من رمز المجلد اختر **حفظ نسخة**. توجد النسخ في تطبيق «الملفات» داخل مجلد Studio في مستندات التطبيق. اختر **مشاركة** لإرسال نسخة إلى مكان آخر.

## للمطورين

- [مصدر الواجهة ومسار البناء](packaging/) و[المحرك الأصلي](https://github.com/ReiAyanami0/Blender-IOS/releases/download/source/Blender-source.tar.xz)
- [اختبارات Blender وبناء LLVM](.github/workflows/orbit.yml) و[بناء Xcode المستقل](.github/workflows/orbit-sdk.yml)
- [حالة التنفيذ والقيود](docs/status.md) و[الإبلاغ عن مشكلة](https://github.com/ttheflowpodcast-afk/Blender-iPhone/issues/new)

Unofficial project, independent of the Blender Foundation. Integration code under [GPL-2.0-or-later](COPYING). The combined experimental distribution uses [GPL-3.0-or-later](docs/GPL-3.0.txt).
