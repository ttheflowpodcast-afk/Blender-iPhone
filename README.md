# Studio 5.2 • Blender على iPhone

**[⬇ تنزيل Studio-5.2.ipa](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Studio-5.2.ipa)**　·　**[دليل التثبيت والتشغيل بالعربية](docs/install-ar.md)**　·　[صفحة الإصدار](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/studio-5.2-panel.1)

**iOS 26 أو أحدث** · **حوالي 231 MiB** · **نسخة تجريبية تتطلب توقيعك الشخصي**

تضيف هذه النسخة لوحة **Studio** إلى نافذة العرض ثلاثية الأبعاد في Blender 5.2. يمكنك إنشاء الأشكال، وعزل العناصر، وتحريكها، وتسجيل مفاتيح الحركة ووضع كاميرا على بُعد مترين من العنصر المحدد.

> حزمة غير رسمية تعتمد على [منفذ Blender المجتمعي](https://github.com/ReiAyanami0/Blender-IOS). تحقّقنا من بنية الحزمة واختبرنا أوامر اللوحة على Blender المكتبي. ما زال التشغيل على iPhone بحاجة إلى اختبار. واجهة SwiftUI وLiquid Glass والتقاط حركة الهاتف غير مضمّنة في هذا الإصدار.

## ابدأ هنا

1. نزّل ملف **IPA** من الرابط أعلاه. عند استخدام صفحة الإصدار ستجده ضمن **Assets**.
2. وقّع الملف وثبّته باستخدام **Sideloadly** أو **AltStore Classic** وفق [دليل التثبيت خطوة بخطوة](docs/install-ar.md).
3. افتح **Studio 5.2** ثم اختر **Studio** من الشريط الجانبي في **3D Viewport**. جرّب العمل أولًا على نسخة من مشروعك.

## ملفات التنزيل

| الملف | الاستخدام |
| --- | --- |
| [Studio-5.2.ipa](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Studio-5.2.ipa) | التطبيق للتوقيع والتثبيت |
| [Studio-Scene.zip](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Studio-Scene.zip) | مثال اختياري. فك الضغط كاملًا وافتح **مشهد.blend** |
| [SHA256SUMS.txt](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/SHA256SUMS.txt) | بصمات الملفات للتحقق قبل التوقيع |
| [Blender-source.tar.xz](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Blender-source.tar.xz) | مصدر المحرك للمطورين |

![نتيجة رندر المشهد التجريبي باستخدام Cycles على الكمبيوتر](evidence/clean.png)

*رندر للمشهد التجريبي باستخدام Cycles على الكمبيوتر.*

## خريطة المشروع

- [ملفات إصدار Studio 5.2](https://github.com/ttheflowpodcast-afk/Blender-iPhone/tree/studio-5.2-panel.1/packaging) تشمل لوحة الأدوات وطريقة تجهيز الحزمة. راجع أيضًا [سكربتات بناء المحرك](https://github.com/ReiAyanami0/Blender-IOS/tree/main/scripts).
- [ios](ios/) و[native](native/) و[studio](studio/) تضمّ تجربة الواجهة الأصلية والجسر مع Blender وأوامر المشهد.
- [دليل البناء](docs/build.md) · [الاختبارات](tests/) · [حالة التنفيذ](docs/status.md) · [توافق الميزات](docs/feature-matrix.md) · [تصميم الواجهة](docs/design.md) · [مصادر المحرك](docs/platform.md)
- [الإبلاغ عن مشكلة](https://github.com/ttheflowpodcast-afk/Blender-iPhone/issues/new) · [سجل البناء](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions)

Unofficial project, independent of the Blender Foundation. Integration code under [GPL-2.0-or-later](COPYING). The combined experimental distribution uses [GPL-3.0-or-later](docs/GPL-3.0.txt).
