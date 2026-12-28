# iPhone Studio • Blender port experiment

تجربة هندسية لنقل Blender إلى iPhone. الكود يتصل بمحرك Blender الحقيقي. لم يتم بعد بناء تطبيق iOS أو ربطه أو توقيعه. اختُبرت العمليات على سطح المكتب. افتح ملف «مشهد.blend» بعد فك حزمة المثال كاملة بجوار مجلدات الصور والمكتبة. لا تختبر على النسخة الوحيدة من عملك.

![Desktop Cycles render of the test project](evidence/clean.png)

Desktop Cycles output, not an iPhone screenshot. This repository contains the adapter, tests and pinned source recipes. Upstream Blender and binary dependencies are fetched separately. The main reference is Blender 5.3.1. The experimental device target uses a checksum-pinned community 5.2.0 iOS source tree after finding incompatible binaries in the 5.1.2 port. See [platform notes](docs/platform.md) for provenance. No independent renderer.

* [Build and test](docs/build.md)
* [Current status and next session](docs/status.md)
* [Source, dependencies and architecture](docs/platform.md)
* [Feature and file compatibility](docs/feature-matrix.md)
* [Interaction decisions](docs/design.md)
* [Desktop results](evidence/desktop.txt)

Experimental source code. GPL-2.0-or-later for the integration code. See COPYING. Unofficial project with no claim of endorsement.
