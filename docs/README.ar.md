<div align="center" dir="rtl">

<img src="screenshots/app_icon.png" width="116" height="116" alt="أيقونة Glose" />

# Glose: النسخ والترجمة الفورية

### ترجمة ثنائية اللغة مباشرة، وضع السينما، ومساعد ذكاء اصطناعي محلي بالكامل بدون إنترنت على iPhone و iPad

<p>
  <a href="../LICENSE"><img src="https://img.shields.io/badge/License-MIT-057D66.svg?style=flat-square" alt="MIT License" /></a>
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

**Glose** يحوّل جهاز iPhone و iPad إلى أداة محلية للنسخ الصوتي الفوري، ولوحة ترجمة ثنائية اللغة، ومساعد ذكاء اصطناعي يعمل بالكامل دون اتصال بالإنترنت — بدون تسجيل حساب، بدون اشتراكات، وبدون إرسال بياناتك إلى أي خادم خارجي.

> **هل تستخدم macOS أيضًا؟** تعرّف على المشروع الشقيق لأجهزة Mac: [**Meeting Me**](https://github.com/Zonghang-FU/Meeting-Me) للمساعدة في الاجتماعات وقواعد المعرفة المحلية (RAG).

---

## المزايا الرئيسية

- **التقاط الميكروفون وصوت النظام (`Glose Audio`)**: تفريغ فوري للمحادثات المباشرة أو لصوت الفيديوهات والمحاضرات والبودكاست داخل الجهاز.
- **وضع السينما — لوحة ترجمة فعلية أمام الشاشات**: ضع الـ iPhone أفقيًا أمام الحاسوب أو الـ iPad أمام التلفاز، أو استخدم ميزة **Split View** على iPad (3/4 للفيديو + 1/4 لترجمة Glose) بتباين ليلي أو نهاري مريح للعين.
- **ترجمة فورية في Dynamic Island**: تابع قراءة الترجمة الحية في الجزيرة التفاعلية أعلى الشاشة أو على شاشة القفل أثناء مشاهدة الفيديو أو استخدام تطبيقات أخرى.
- **مساعد اجتماعات ودردشة محلية مع الرؤية البصرية OCR**: لخّص الاجتماعات بدون شبكة، أو استخدم نماذج **Qwen** البصرية في الدردشة المستقلة لتصوير قوائم الطعام والمستندات وترجمتها فورًا داخل جهازك.
- **تكامل Apple مع نماذج الذكاء الاصطناعي المحلية**: يعمل فورًا عبر Apple Speech و Apple Translate، مع إمكانية تنزيل نماذج **NVIDIA Nemotron** و **Tencent Hy-MT** و **Alibaba Qwen** محليًا عند الحاجة.
- **خصوصية مطلقة (من اليمين إلى اليسار RTL بالكامل)**: لا توجد خوادم مطوّر ولا أدوات تتبّع. مفاتيح API الاختيارية تُحفظ داخل Apple Keychain على جهازك فقط.

---

## لقطات شاشة أصلية (iOS & iPadOS)

<p align="center">
  <img src="screenshots/ar/iphone_cinema.png" width="760" alt="وضع السينما على iPhone" />
</p>

<table>
  <tr>
    <th width="25%">ملخص اجتماع بدون شبكة</th>
    <th width="25%">دردشة محلية وترجمة OCR</th>
    <th width="25%">النماذج المحلية على الجهاز</th>
    <th width="25%">الأرشيف وإعادة الترجمة</th>
  </tr>
  <tr>
    <td><img src="screenshots/ar/iphone_meeting.png" width="100%" alt="مساعد الاجتماعات" /></td>
    <td><img src="screenshots/ar/iphone_vision.png" width="100%" alt="الترجمة البصرية" /></td>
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
| الأجهزة | iPhone و iPad | أجهزة Mac بمعالج Apple Silicon |
| التعرف على الكلام | Apple Speech · **NVIDIA Nemotron** | Apple Speech · **NVIDIA Nemotron** · Qwen ASR |
| محركات الترجمة | Apple Translate · **Hy-MT** · **Qwen** · مفاتيح API | Apple Translate · **Hy-MT** · Ollama / llama-server · واجهات سحابية |
| الميزات البارزة | **وضع السينما** · **تقسيم الشاشة iPad** · **Dynamic Island** · **ترجمة الصور OCR** | **النافذة المخفية** · **RAG محلي** · مساعد سطح المكتب |

👉 مستودع macOS: [**https://github.com/Zonghang-FU/Meeting-Me**](https://github.com/Zonghang-FU/Meeting-Me)

---

## البناء من الشيفرة المصدرية

```bash
git clone https://github.com/Zonghang-FU/Glose.git
cd Glose
swift test --package-path Packages/TranslateCore
```

افتح `TranslateMe.xcodeproj` عبر **Xcode 16+**، وحدد فريق التوقيع للأهداف الثلاثة (`TranslateMe` و `TranslateMeBroadcast` و `TranslateMeLiveActivity`) للتشغيل على iPhone أو iPad.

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
- **الترخيص:** منشور بموجب [**رخصة MIT**](../LICENSE).

</div>
