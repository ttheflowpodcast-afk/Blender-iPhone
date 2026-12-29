# Blender 5.3.1 للآيفون | تطوير من المصدر

**لا يوجد ملف IPA جاهز للمحرك 5.3.1 في هذا الفرع.** يحتوي الفرع على تعديلات نقل المحرك إلى iOS وواجهة هاتف واختبارات. ما زالت مشكلة فتح التطبيق بحاجة إلى اختبار على آيفون فعلي.

### نتائج GitHub Actions في 29 ديسمبر 2026

- نجح [تجميع واجهة Swift وفحص أدوات Metal](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52416232344) على جهازَي Mac بإصدارَي Xcode 26.3 و26.4.1.
- نجحت [اختبارات المصدر ومعالجة اللمس وفتح المشهد والرندر](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/52426042938) على Linux. شملت التجربة العرض العمودي والأفقي باستخدام شاشتين افتراضيتين.
- راجع [سجل بناء الآيفون](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/workflows/ipa.yml?query=branch%3Afix%2Fiphone-blender-531) لمتابعة تجهيز المكتبات وتجميع المحرك وفحص الحزمة. عند نجاح الخطوات ستظهر الحزمة غير الموقّعة باسم `Blender-5.3.1-iPhone-unsigned` ضمن Artifacts.

[دليل البناء واختبارات المحرك](port/README.md) · [نتائج التحقق](docs/status.md)

<details>
<summary>أرشيف الإصدارات السابقة، بما فيها معاينة الفيديو المستقلة</summary>

# مدار | Madar 1.0 Preview

**[تنزيل تطبيق الآيفون IPA](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-1.0-preview/Madar-1.0-preview.ipa)** · [التثبيت والتشغيل](docs/madar-ar.md) · [جميع المرفقات](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/madar-1.0-preview) · [الكود المصدري](iPhone/)

نسخة معاينة مستقلة للآيفون لتحرير لقطات الفيديو محليًا. تشمل القص والسرعة والتأطير المتحرك و9:16 و16:9 وتصدير MP4 وPNG. جرّب لقطة **العقدة الشمسية** المصيّرة في Blender 5.3.1.

**iOS 26 أو أحدث** · **1.3 MB تقريبًا** · **يتطلب توقيعًا شخصيًا**. لم يُختبر التشغيل على آيفون فعلي. لا تحتوي النسخة محرك Blender الكامل ولا تفتح ملفات ‎.blend‎. يمكنك تثبيتها بجانب Studio Orbit.

[مخطط تصميم الشاشات](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-1.0-preview/Madar-design.png) · [الفيديو التجريبي](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-1.0-preview/Madar-Orbit.mp4) · [مشهد Blender للكمبيوتر](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-1.0-preview/Madar-Orbit.blend)

---

<details>
<summary>الإصدار السابق • Studio Orbit 2.0 β1</summary>

# Studio Orbit 2.0 β1 • Blender على iPhone

**[⬇ تنزيل Studio-Orbit-2.0-beta1.ipa](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-orbit-2.0-beta.1/Studio-Orbit-2.0-beta1.ipa)**　·　**[دليل التثبيت والتشغيل بالعربية](docs/install-ar.md)**　·　[صفحة الإصدار](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/studio-orbit-2.0-beta.1)

**iOS 26 أو أحدث** · **حوالي 231 MiB** · **نسخة تجريبية تتطلب توقيعك الشخصي**

تضع واجهة Orbit أدوات المشهد والكاميرا والخط الزمني فوق مشهد Blender. عند تدوير الهاتف ينتقل شريط التحكم من الأسفل إلى الجانب، وتبقى نسبة التصوير مستقلة. اختر 9:16 للّقطات العمودية أو 16:9 للأفقية.

> نسخة تجريبية غير رسمية تستخدم [محرك Blender 5.2.0 المجتمعي](https://github.com/ReiAyanami0/Blender-IOS) مع مكوّن UIKit أصلي. تم التحقق من بنية الحزمة وأوامر المشهد على الكمبيوتر. التثبيت والتشغيل على الآيفون، وظهور الواجهة الزجاجية، والتتبّع والاهتزاز وترميز الفيديو لم تُختبر على جهاز فعلي. [النسخة السابقة](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/studio-5.2-panel.1) تبقى متاحة.

## ابدأ هنا

1. نزّل ملف **IPA** من الرابط أعلاه. عند استخدام صفحة الإصدار ستجده ضمن **Assets**.
2. وقّع الملف وثبّته باستخدام **Sideloadly** أو **AltStore Classic** وفق [دليل التثبيت خطوة بخطوة](docs/install-ar.md).
3. افتح **Studio Orbit**، والمس المكعب لتحديده ثم اسحب المقبض. احفظ نسخة من قائمة **•••**. استخدم مشاريع تجريبية فقط.

## ملفات التنزيل

| الملف | الاستخدام |
| --- | --- |
| [Studio-Orbit-2.0-beta1.ipa](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-orbit-2.0-beta.1/Studio-Orbit-2.0-beta1.ipa) | التطبيق للتوقيع والتثبيت |
| [Studio-Scene.zip](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Studio-Scene.zip) | مثال اختياري. فك الضغط كاملًا وافتح **مشهد.blend** |
| [SHA256SUMS.txt](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-orbit-2.0-beta.1/SHA256SUMS.txt) | بصمات الملفات للتحقق قبل التوقيع |
| [Blender-source.tar.xz](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-orbit-2.0-beta.1/Blender-source.tar.xz) | مصدر المحرك للمطورين |

![نتيجة رندر المشهد التجريبي باستخدام Cycles على الكمبيوتر](evidence/clean.png)

*رندر للمشهد التجريبي باستخدام Cycles على الكمبيوتر.*

## خريطة المشروع

- [ملفات إصدار Studio Orbit 2.0 β1](https://github.com/ttheflowpodcast-afk/Blender-iPhone/tree/studio-orbit-2.0-beta.1/packaging) تشمل مصدر واجهة UIKit وأوامر الحركة وطريقة تجهيز الحزمة. راجع أيضًا [سكربتات بناء المحرك](https://github.com/ReiAyanami0/Blender-IOS/tree/main/scripts).
- [ios](ios/) و[native](native/) و[studio](studio/) تضمّ تجربة الواجهة الأصلية والجسر مع Blender وأوامر المشهد.
- [دليل البناء](docs/build.md) · [الاختبارات](tests/) · [حالة التنفيذ](docs/status.md) · [توافق الميزات](docs/feature-matrix.md) · [تصميم الواجهة](docs/design.md) · [مصادر المحرك](docs/platform.md)
- [الإبلاغ عن مشكلة](https://github.com/ttheflowpodcast-afk/Blender-iPhone/issues/new) · [سجل البناء](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions)

Unofficial project, independent of the Blender Foundation. Integration code under [GPL-2.0-or-later](COPYING). The combined experimental distribution uses [GPL-3.0-or-later](docs/GPL-3.0.txt).

</details>

</details>
