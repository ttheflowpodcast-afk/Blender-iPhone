# Studio Orbit 2.1 للآيفون

**[تنزيل الحزمة التي تحتوي على IPA](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52764047565/artifacts/18246451606)** · [نتيجة البناء](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52764047565) · **[كل عمليات البناء](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/workflows/orbit.yml?query=branch%3Afeature%2Forbit-iphone-52)** · [دليل التثبيت والتحكم](docs/install-ar.md) · [نتائج الاختبارات](docs/status.md)

نسخة تجريبية غير رسمية للآيفون بنظام **iOS 26 أو أحدث**. تضم محرّك [Blender 5.2.0 المجتمعي](https://github.com/ReiAyanami0/Blender-IOS) وواجهة UIKit بالعربية والإنجليزية. رقم الحزمة 5.2.2. التوقيع والتشغيل على جهاز حقيقي قيد التحقق.

## ابدأ هنا

1. سجّل الدخول إلى GitHub واضغط رابط التنزيل أعلاه. حزمة هذا البناء متاحة حتى 13 يناير 2027. في صفحة أي بناء أحدث اختر **Studio-Orbit-2.1-iPhone-unsigned** من قسم **Artifacts**.
2. فك ضغط ملف ZIP مرة واحدة للحصول على **Studio-Orbit-2.1-iPhone.ipa** وملف البصمة ودليل التثبيت. انسخ مشاريعك احتياطيًا قبل التحديث ثم وقّع التطبيق والمكوّن المضمّن معًا.
3. اختر **ابدأ التحرير** للمشهد الافتراضي أو **فتح ملف ‎.blend‎** لنسخة محلية موثوقة. يمكنك استخدام [مشهد تجريبي](examples/Studio-Scene.zip) بعد فك الضغط. لا يجمع الاستيراد الخامات الخارجية.
4. اختر مجسمًا واسحب المقبض البرتقالي بجواره، أو اضبط المحور بالمسطرة أو بإدخال الرقم. بدّل إلى الكاميرا لاختيار 9:16 أو 16:9، وإلى التحريك لمعاينة الخط الزمني.
5. من رمز المجلد اختر **حفظ نسخة**. توجد النسخ في تطبيق «الملفات» داخل مجلد Studio في مستندات التطبيق. اختر **مشاركة** لإرسال نسخة إلى مكان آخر.

## للمطورين

- [مصدر الواجهة ومسار البناء](packaging/) و[المحرك الأصلي](https://github.com/ReiAyanami0/Blender-IOS/releases/download/source/Blender-source.tar.xz)
- [اختبارات Blender وبناء LLVM](.github/workflows/orbit.yml) و[بناء Xcode المستقل](.github/workflows/orbit-sdk.yml)
- [حالة التنفيذ والقيود](docs/status.md) و[الإبلاغ عن مشكلة](https://github.com/ttheflowpodcast-afk/Blender-iPhone/issues/new)

Unofficial project, independent of the Blender Foundation. Integration code under [GPL-2.0-or-later](COPYING). The combined experimental distribution uses [GPL-3.0-or-later](docs/GPL-3.0.txt).
