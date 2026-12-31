# قوالب الاستوديو

يحمل كل اسم ملف تحرير ‎.editor.json وفق تنسيق 0.4 وملف تشغيل ‎.api.json. استبدل أسماء الصور المؤقتة بنتائج رفع الملفات قبل إرسال JSON إلى خادم خاص. لا تثبّت عُقدًا واردة من مشروع مستورد. مرجع المولد هو Madar/Tools/workflows.py مع لقطة object_info على ComfyUI 0.50.0. يحتفظ ملف Resources/Workflows.json بالمخططات المسموح بها وأسماء المنافذ والحقول.

| الاسم | المدخل أو العينة | المطلوب | الاختبار الفعلي |
|---|---|---|---|
| pass | input.png من Kora | LoadImage وSaveImage | تطابق كل البكسلات |
| resize | input.png | ImageScale | فتح وحفظ وفحص روابط |
| text | نص المدينة وبذرة | SD 1.5 | تنفيذ واختبار طابور بحجم 256 |
| zellige | نص الزليج وبذرة 20251231 | SD 1.5 | 384×384، صنع وحدة متناظرة وتجربة 3×3 على المضيف |
| img | input.png | SD 1.5 وترميز VAE | فتح وحفظ فقط |
| control | input.png وdepth.png | SD 1.5 وcontrol_v11f1p_sd15_depth.pth | فتح وحفظ فقط |
| inpaint | input.png وmask.png، الأحمر 255 للتغيير وصفر للحفظ | SD 1.5 وImageCompositeMasked | سماء الإطار الأول مع تطابق كامل خارج القناع |
| outpaint | input.png | SD 1.5 وImagePadForOutpaint | فتح وحفظ فقط |
| sequence | ملف لكل إطار بالترتيب | ImageScale | 12 إطارًا ثم استئناف المفقود على المضيف. الواجهة ترسل إطارًا واحدًا |
| upscale | input.png | RealESRGAN_x2plus.pth على الخادم أو حزمة MadarX2 محليًا | اختبار محلي مرجعي PyTorch فقط |

الوزن المرجعي في اختبارات الصور هو v1-5-pruned-emaonly-fp16.safetensors من Comfy-Org/stable-diffusion-v1-5-archive بالمراجعة 9cfd069101959ca3828bf9c04a4419870832b74f بترخيص CreativeML Open RAIL-M. بصمة SHA-256 هي e9476a13728cd75d8279f6ec8bad753a66a1957ca375a1464dc63b37db6e3916. يجب تثبيته بشكل مستقل عند الحاجة. لا يضمن التوليد التكرار السلس أو ثبات هندسة المشهد أو الاتساق الزمني. يوجد اختبار المخرجات في Madar/Tests/comfy_live.py.
