<div align="center">
  <img src="Madar/Resources/Madar.png" width="88" height="88" alt="Madar">
  <h1>مَدار · Madar 2.0.3</h1>
  <p>محرّر مشاهد للآيفون · iOS 26+ · Blender 5.2.0</p>
  <h2><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0.3-beta.4/Madar-2.0.3-203-iPhone.ipa">تحميل Madar للآيفون ‎.ipa‎</a></h2>
  <p><a href="IPA/">مركز التحميل</a>　·　<a href="docs/install-ar.md">التوقيع والتثبيت</a>　·　<a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/tag/madar-2.0.3-beta.4">صفحة الإصدار</a></p>
</div>

**نسخة تجريبية غير موقّعة** بحجم 167.4 MiB. تحتاج إلى توقيع شخصي قبل التثبيت. لم يُختبر التشغيل على آيفون فعلي بعد. خذ نسخة احتياطية من مشروعاتك. يحمل التطبيق معرّف البناء 202 نفسه `org.madar.editor`. اختبره في حاوية منفصلة قبل استخدام ملفاتك المهمة.

## الجديد في البناء 203

- من قائمة المشروع اختر **ChatGPT** لتسجيل الدخول عبر متصفح النظام وبدء محادثة داخل مَدار. تتطلب هذه الميزة حسابًا مؤهلًا وإذن استخدام خطة ChatGPT أو الرصيد. لم يُختبر تسجيل الدخول بحساب حقيقي بعد.
- يرسل التطبيق نص المحادثة إلى OpenAI عند الطلب. مشاركة ملخص المشهد اختيارية. راجع اقتراحات الإضاءة والاقتراب بالكاميرا وخشونة الخامة قبل تطبيقها محليًا.
- حرّك الكاميرا ودوّرها على ستة محاور مع شريط سحب وأزرار ضبط دقيق وإدخال رقمي. يبقى المجسم محددًا، ويمكن التراجع عن السحبة بخطوة واحدة.

[تجربة التحديث بالعربية](docs/Madar-203-ar.md) · [الاختبارات وحدودها](docs/Madar-203-verification.md)

## جرّب أول مشهد

1. افتح «الأصول» واختر قالب Kora، أو افتح ملف ‎.blend‎ من «الملفات». ضع المشروع مع خاماته داخل ZIP واحد للاحتفاظ بالمسارات النسبية.
2. حدّد المجسّم ثم اختر المحور واسحب المقبض أو شريط الدقة. اضغط الرقم واكتب مثلًا **١٠٠ سم**. ستجد التراجع والإعادة في الأعلى.
3. اختر الكاميرا لتغيير العدسة ونسبة اللقطة بين 9:16 و16:9. يمكن تسجيل حركة الهاتف أو استخدام التحكّم اليدوي. راجع المفاتيح في الخط الزمني.
4. احفظ نسخة من قائمة اسم المشروع، ثم جرّب معاينة إطار قبل تصدير PNG أو MP4 صامت.

<p align="center"><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0.3-beta.4/Madar-Kora.blend"><img src="Madar/Resources/Kora.png" width="340" alt="رندر مشهد Kora بواسطة Cycles"></a></p>

<p align="center"><a href="https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/madar-2.0.3-beta.4/Madar-Kora.blend">تحميل مشهد Kora القابل للتحرير</a> · الصورة رندر من المشهد</p>

## ما اختُبر

جمّع [GitHub Actions](https://github.com/ttheflowpodcast-afk/Blender-iPhone/actions/runs/53045913933) واجهة SwiftUI وجسر C++ باستخدام Xcode لحزمة iPhoneOS. يستخدم هذا الإصدار الملف التنفيذي المجتمعي لمحرك Blender 5.2.0 مع تعديل الربط وإزالة مكتبات إزالة التشويش. اختُبرت ملفات المشهد والحركة بعينات مصطنعة والرندر على Linux. يظل تشغيل Metal واللمس والحساسات وترميز الفيديو على الهاتف بانتظار التحقق.

[بناء المشروع](docs/madar-build.md) · [الاختبارات](docs/QA.md) · [التوافق والحدود](docs/COMPATIBILITY.md) · [المصدر المقابل للمحرّك](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases/download/studio-5.2-panel.1/Blender-source.tar.xz) · [الإصدارات السابقة](https://github.com/ttheflowpodcast-afk/Blender-iPhone/releases)

Unofficial project independent of Blender Foundation. See the [notices](Madar/Kit/NOTICE.md), [GPLv2](COPYING) and [GPLv3](docs/GPL-3.0.txt).
