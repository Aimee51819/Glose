<div align="center" dir="rtl">

<img src="screenshots/app_icon.png" width="116" height="116" alt="أيقونة Glose" />

# Glose: النسخ والترجمة الفورية

### ترجمة ثنائية اللغة مباشرة، وضع السينما، ومساعد LLM محلي بالكامل بدون إنترنت على iPhone و iPad

<p>
  <a href="../LICENSE"><img src="https://img.shields.io/badge/License-GPL--3.0-057D66.svg?style=flat-square" alt="GPL-3.0 License" /></a>
  <img src="https://img.shields.io/badge/Version-2.1-057D66.svg?style=flat-square" alt="Version 2.1" />
  <img src="https://img.shields.io/badge/Platform-iOS%2018%2B%20%7C%20iPadOS%2018%2B-1C1C1E.svg?style=flat-square" alt="Platform" />
  <img src="https://img.shields.io/badge/Privacy-100%25%20محلي%20%C2%B7%20بدون%20حساب-057D66.svg?style=flat-square" alt="Privacy" />
  <img src="https://img.shields.io/badge/Price-مجاني%20بالكامل-8F4F24.svg?style=flat-square" alt="Free" />
  <a href="https://github.com/Zonghang-FU/Meeting-Me"><img src="https://img.shields.io/badge/macOS%20المشروع%20الشقيق-Meeting%20Me-2F6FEB.svg?style=flat-square" alt="Meeting Me" /></a>
</p>

[English](../README.md) ·
[简体中文](README.zh-Hans.md) ·
[Français](README.fr.md) ·
[Español](README.es.md) ·
**العربية**

</div>

---

<div dir="rtl">

**Glose** يحوّل جهاز iPhone و iPad إلى أداة محلية للنسخ الصوتي منخفض الكمون، ولوحة ترجمة ثنائية اللغة، ومساعد ذكاء اصطناعي (LLM) يعمل بالكامل دون اتصال بالإنترنت — بدون تسجيل حساب، بدون اشتراكات، وبدون إرسال بياناتك إلى أي خادم خارجي.

> **هل تستخدم macOS أيضًا؟** تعرّف على المشروع الشقيق لأجهزة Mac: [**Meeting Me**](https://github.com/Zonghang-FU/Meeting-Me) للمساعدة في الاجتماعات وقواعد المعرفة المحلية (RAG).

---

## الجديد في الإصدار 2.1

- دعم Apple Intelligence: ترجمة بالذكاء الاصطناعي وأسئلة وملخصات دون تنزيل أي نموذج (على الأجهزة المدعومة)
- نماذج Cohere Transcribe 2.0 وNano الجديدة للكلام، مع خيار نسخ نظيف
- الوضع الهجين الجديد: تكتب Apple Speech النص المباشر ويعيد Cohere التعرف على كل جملة، بحمل أقل بكثير على النظام
- فواصل جمل مباشرة أذكى (تبقى الجمل الطويلة كاملة) وتفريغ أكثر موثوقية لملفات الصوت والفيديو
- يختار اكتشاف اللغة التلقائي النموذج المحمّل الأخف على النظام
- مراقب للحرارة وسجلات للأداء، مع فحوص للذاكرة قبل تنزيل النماذج وتحميلها

## المزايا الرئيسية

- **التقاط الميكروفون وصوت النظام (`Glose Audio`)**: تفريغ فوري للمحادثات المباشرة مع عزل الصوت أو التقاط صوت الفيديوهات والمحاضرات والبودكاست عبر إضافة ReplayKit.
- **وضع السينما وتعدد المهام على iPad**: ضع الـ iPhone أفقيًا أمام الحاسوب أو الـ iPad أمام التلفاز كشاشة ترجمة فعلية، أو استخدم **Split View** على iPad (3/4 للفيديو + 1/4 لترجمة Glose) مع واجهة iPad بثلاثة أعمدة متكيفة وقابلة لتغيير الحجم بأمان.
- **مساعد اجتماعات ودردشة محلية بنماذج LLM**: لخّص الاجتماعات واستخرج المهام دون شبكة عبر **Qwen** و **Hy-MT**، أو استخدم الدردشة المستقلة مع دعم الرؤية البصرية للصور، أو أضف مفاتيح API الخاصة بك (OpenAI / Anthropic / Gemini / DeepSeek / Groq / OpenRouter / Ollama) المحفوظة حصريًا داخل Apple Keychain.
- **مكتبة ذكية للملفات**: استورد الصوت والفيديو من الملفات أو قائمة المشاركة في iOS، وميّز التسجيلات بالنجوم وأعد النسخ أو الترجمة بأي نموذج آخر.
- **11 لغة واجهة** بدعم RTL كامل للغة العربية.

---

## تحسينات الصوت والذكاء الاصطناعي المحلي

- **محرك الصوت وربط الجمل الذكي:**
  - تشغيل **NVIDIA Nemotron** عبر محرك Apple Neural Engine باستخدام [FluidAudio](https://github.com/FluidInference/FluidAudio) مع التحميل المسبق في الخلفية والانتقال الفوري إلى Apple Speech عند الحاجة.
  - ربط ذكي للجمل عبر `NaturalLanguage.NLTokenizer(unit: .sentence)` مع حماية الاختصارات ودمج المقاطع القصيرة (`< 20` حرفًا) وتقسيم العبارات الطويلة بهدوء عند الفواصل مع إنهاء تلقائي بعد الصمت.
  - تثبيت الجمل المترجمة ومنع ارتداد السطور أثناء البث المباشر.
- **تشغيل LLM على معالج رسوميات Metal (`llama.cpp`) وإدارة الذاكرة:**
  - استدلال مدمج عبر `LlamaBridge` لنماذج **Tencent Hy-MT3 1.8B** و **Alibaba Qwen3.5-2B / 0.8B**.
  - خيار **«ترجمة الجمل المكتملة فقط»** لتقليل الحمل الحراري واستهلاك البطارية.
  - مراقب ذاكرة iOS نشط يقوم بتفريغ أوزان GPU تلقائيًا عند الخروج للخلفية مع تحويل الترجمة تلقائيًا إلى Apple Translate لتفادي إغلاق النظام للعملية، بالإضافة لدعم استئناف التنزيل (`Range`) والتحقق الكامل عبر **SHA-256**.

---

## لقطات شاشة أصلية (iOS & iPadOS)

<p align="center">
  <img src="screenshots/ar/iphone_cinema.png" width="760" alt="وضع السينما على iPhone" />
</p>

<table>
  <tr>
    <th width="25%">ملخص اجتماع بدون شبكة</th>
    <th width="25%">دردشة محلية ورؤية Qwen</th>
    <th width="25%">النماذج المحلية على الجهاز</th>
    <th width="25%">الأرشيف وإعادة الترجمة</th>
  </tr>
  <tr>
    <td><img src="screenshots/ar/iphone_meeting.png" width="100%" alt="مساعد الاجتماعات" /></td>
    <td><img src="screenshots/ar/iphone_vision.png" width="100%" alt="مساعد Qwen" /></td>
    <td><img src="screenshots/ar/iphone_models.png" width="100%" alt="النماذج المحلية" /></td>
    <td><img src="screenshots/ar/iphone_archive.png" width="100%" alt="تفاصيل الأرشيف" /></td>
  </tr>
</table>

<table>
  <tr>
    <th width="50%">شاشة iPad المقسومة للاجتماعات والذكاء المحلي</th>
    <th width="50%">مكتبة الأرشيف والاستيراد على iPad</th>
  </tr>
  <tr>
    <td><img src="screenshots/ar/ipad_meeting.png" width="100%" alt="شاشة iPad للاجتماعات" /></td>
    <td><img src="screenshots/ar/ipad_archive.png" width="100%" alt="أرشيف iPad" /></td>
  </tr>
</table>

---

## المشروع الشقيق: Meeting Me (macOS)

| المقارنة | Glose (iPhone / iPad) | Meeting Me (macOS) |
| --- | --- | --- |
| الأجهزة | iPhone و iPad (يُفضّل 8GB+ للنماذج الكبيرة) | أجهزة Mac بمعالج Apple Silicon |
| التعرف على الكلام | Apple Speech · **NVIDIA Nemotron** | Apple Speech · **NVIDIA Nemotron** · Qwen ASR |
| محركات الترجمة | Apple Translate · **Hy-MT** · **Qwen** · مفاتيح API | Apple Translate · **Hy-MT** · Ollama / llama-server · واجهات سحابية |
| الميزات البارزة | **وضع السينما** · **تقسيم الشاشة iPad** · **رؤية Qwen** | **النافذة المخفية** · **RAG محلي** · مساعد سطح المكتب |

👉 مستودع macOS: [**https://github.com/Zonghang-FU/Meeting-Me**](https://github.com/Zonghang-FU/Meeting-Me)

---

## البناء من الشيفرة المصدرية

```bash
git clone https://github.com/Zonghang-FU/Glose.git
cd Glose
swift test --package-path Packages/TranslateCore
```

افتح `TranslateMe.xcodeproj` عبر **Xcode 16+**، وحدد فريق التوقيع للهدفين (`TranslateMe` و `TranslateMeBroadcast`) للتشغيل على iPhone أو iPad.

---

## الشكر والتقدير

**Zonghang FU · Made with love in Paris ❤️**

- إهداءً لروح المصادر المفتوحة، جزيل الشكر لفرق **NVIDIA** و **Hugging Face** و **Alibaba Qwen** و **Tencent Hunyuan** ومشروعي **[llama.cpp](https://github.com/ggml-org/llama.cpp)** و **[FluidAudio](https://github.com/FluidInference/FluidAudio)**.
- **شكر خاص إلى Xirui ZHANG**: شكرًا لعدم فصل الكهرباء أثناء سهري لإصلاح الأخطاء البرمجية.
- **شكر وتقدير إلى Ziyu WANG** على دعمه بالـ Tokens المنقذة للحياة، وإلى **Li FU** لمساهمته في متطلبات التوطين وتعدّد اللغات.
- ***Stand with Jensen.***

---

## الخصوصية والدعم والرخصة

- **سياسة الخصوصية:** [PRIVACY.md](../PRIVACY.md)
- **الدعم والملاحظات:** [SUPPORT.md](../SUPPORT.md) · [GitHub Issues](https://github.com/Zonghang-FU/Glose/issues) · البريد: `infra-13paper@icloud.com`
- **الترخيص:** منشور بموجب [**رخصة GPL-3.0**](../LICENSE).

</div>
