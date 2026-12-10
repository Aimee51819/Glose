<div align="center">

<img src="screenshots/app_icon.png" width="116" height="116" alt="Icono de Glose" />

# Glose: Transcripción y Traducción

### Subtítulos bilingües en vivo, Modo Cine y Asistente de IA 100 % sin conexión para iPhone y iPad

<p>
  <a href="../LICENSE"><img src="https://img.shields.io/badge/Licencia-MIT-057D66.svg?style=flat-square" alt="Licencia MIT" /></a>
  <img src="https://img.shields.io/badge/Plataforma-iOS%2018%2B%20%7C%20iPadOS%2018%2B-1C1C1E.svg?style=flat-square" alt="Plataforma" />
  <img src="https://img.shields.io/badge/Privacidad-100%25%20En%20el%20dispositivo-057D66.svg?style=flat-square" alt="Privacidad" />
  <img src="https://img.shields.io/badge/Precio-100%25%20Gratis-8F4F24.svg?style=flat-square" alt="Gratis" />
  <a href="https://github.com/Zonghang-FU/Meeting-Me"><img src="https://img.shields.io/badge/Proyecto%20hermano%20macOS-Meeting%20Me-2F6FEB.svg?style=flat-square" alt="Meeting Me" /></a>
</p>

[English](../README.md) ·
[简体中文](README.zh-Hans.md) ·
[Français](README.fr.md) ·
**Español** ·
[العربية](README.ar.md)

</div>

---

**Glose** convierte tu iPhone y tu iPad en un transcriptor de voz local en tiempo real, un panel físico de subtítulos bilingües y un asistente de IA completamente sin conexión: sin cuentas, sin suscripciones y sin envío de tus grabaciones a servidores externos.

> **¿Usas macOS?** Descubre nuestro proyecto hermano [**Meeting Me**](https://github.com/Zonghang-FU/Meeting-Me), optimizado para Mac con asistente de reuniones en escritorio y base de conocimiento RAG local.

---

## Características destacadas

- **Voz y audio del sistema (`Glose Audio`)**: transcribe desde el micrófono o captura directamente el audio de vídeos, pódcasts y llamadas.
- **Modo Cine (pantalla física de subtítulos)**: coloca el iPhone en horizontal frente a tu portátil, apoya el iPad frente al televisor o activa **Split View** en iPad (3/4 vídeo + 1/4 subtítulos Glose).
- **Traducción en vivo en Dynamic Island**: sigue leyendo la traducción en la parte superior de la pantalla o en la pantalla bloqueada mientras ves contenido o cambias de app.
- **Asistente de reuniones y OCR visual sin internet**: resume reuniones localmente sin red y utiliza la cámara o tu fototeca con **Qwen** Vision para traducir menús, notas y diapositivas.
- **Apple nativo + modelos locales de código abierto**: funciona al instante con Apple Speech y Apple Translate, o descarga bajo demanda **NVIDIA Nemotron**, **Tencent Hy-MT** y **Alibaba Qwen**.
- **Privacidad total**: cero cuentas, cero analíticas. Cualquier clave API personal opcional (OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter, Ollama) permanece guardada en el Llavero de Apple.

---

## Capturas reales (iOS y iPadOS)

<p align="center">
  <img src="screenshots/en/iphone_cinema.png" width="760" alt="Modo Cine en iPhone" />
</p>

<table>
  <tr>
    <th width="25%">Reunión sin red y resumen Qwen</th>
    <th width="25%">Chat local y OCR visual</th>
    <th width="25%">Modelos locales en el dispositivo</th>
    <th width="25%">Archivo, favoritos y retraducción</th>
  </tr>
  <tr>
    <td><img src="screenshots/en/iphone_meeting.png" width="100%" alt="Asistente de reuniones sin conexión" /></td>
    <td><img src="screenshots/en/iphone_vision.png" width="100%" alt="Traducción OCR con visión" /></td>
    <td><img src="screenshots/en/iphone_models.png" width="100%" alt="Modelos locales" /></td>
    <td><img src="screenshots/en/iphone_archive.png" width="100%" alt="Detalle del archivo" /></td>
  </tr>
</table>

<table>
  <tr>
    <th width="50%">iPad en pantalla dividida: Transcripción y Resumen IA</th>
    <th width="50%">Biblioteca, importación y favoritos en iPad</th>
  </tr>
  <tr>
    <td><img src="screenshots/en/ipad_meeting.png" width="100%" alt="Asistente iPad lado a lado" /></td>
    <td><img src="screenshots/en/ipad_archive.png" width="100%" alt="Biblioteca iPad" /></td>
  </tr>
</table>

---

## Proyecto hermano: Meeting Me (macOS)

| Comparación | Glose (iOS / iPadOS) | Meeting Me (macOS) |
| --- | --- | --- |
| Dispositivos | iPhone y iPad | Mac con Apple Silicon |
| Voz a texto | Apple Speech · **NVIDIA Nemotron** | Apple Speech · **NVIDIA Nemotron** · Qwen ASR |
| Traducción | Apple Translate · **Hy-MT** · **Qwen** · API propia | Apple Translate · **Hy-MT** · Ollama / llama-server · APIs cloud |
| Puntos fuertes | **Modo Cine**, **Split View iPad**, **Dynamic Island**, **Vision OCR** | **Ventana discreta**, **RAG local**, flujos de escritorio |

👉 Repositorio macOS: [**https://github.com/Zonghang-FU/Meeting-Me**](https://github.com/Zonghang-FU/Meeting-Me)

---

## Compilar desde el código fuente

```bash
git clone https://github.com/Zonghang-FU/Glose.git
cd Glose
swift test --package-path Packages/TranslateCore
```

Abre `TranslateMe.xcodeproj` en **Xcode 16+**, configura tu equipo de firma en `TranslateMe`, `TranslateMeBroadcast` y `TranslateMeLiveActivity`, y ejecuta en tu iPhone o iPad (se recomiendan 8 GB+ de RAM para los modelos locales descargables opcionales).

---

## Agradecimientos

**Zonghang FU · Made with love in Paris ❤️**

- Gracias a **NVIDIA**, **Hugging Face**, al equipo de **Alibaba Qwen**, al equipo de código abierto de **Tencent Hunyuan**, **[llama.cpp](https://github.com/ggml-org/llama.cpp)** y **[FluidAudio](https://github.com/FluidInference/FluidAudio)**.
- **Agradecimiento especial a Xirui ZHANG**: gracias por no desenchufar la corriente mientras me quedaba hasta tarde corrigiendo errores.
- **Gracias a Ziyu WANG** por patrocinar tokens que me salvaron la vida, y a **Li FU** por aportar requisitos de localización.
- ***Stand with Jensen.***

---

## Privacidad, Soporte y Licencia

- **Privacidad:** [PRIVACY.md](../PRIVACY.md)
- **Soporte:** [SUPPORT.md](../SUPPORT.md) · [GitHub Issues](https://github.com/Zonghang-FU/Glose/issues) · Contacto: `infra-13paper@icloud.com`
- **Licencia:** Publicado bajo la [**Licencia MIT**](../LICENSE).
