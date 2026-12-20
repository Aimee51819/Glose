<div align="center">

<img src="screenshots/app_icon.png" width="116" height="116" alt="Icono de Glose" />

# Glose: Transcripción y Traducción

### Subtítulos bilingües en vivo, Modo Cine y Asistente LLM local 100 % sin conexión para iPhone y iPad

<p>
  <a href="../LICENSE"><img src="https://img.shields.io/badge/Licencia-GPL--3.0-057D66.svg?style=flat-square" alt="Licencia GPL-3.0" /></a>
  <img src="https://img.shields.io/badge/Version-2.1-057D66.svg?style=flat-square" alt="Version 2.1" />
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

**Glose** convierte tu iPhone y tu iPad en un transcriptor de voz local de baja latencia, un panel físico de subtítulos bilingües y un asistente LLM completamente sin conexión: sin cuentas, sin suscripciones y sin enviar tus grabaciones a la nube.

---

## Novedades de la versión 2.1

- Compatibilidad con Apple Intelligence: traducción con IA, preguntas y resúmenes sin descargar ningún modelo (en dispositivos compatibles)
- Nuevos modelos de voz Cohere Transcribe 2.0 y Nano, con transcripción limpia opcional
- Nuevo modo híbrido: Apple Speech escribe el texto en directo y Cohere vuelve a reconocer cada frase, con mucha menos carga
- Cortes de frase en directo más inteligentes (las frases largas se mantienen enteras) y transcripción de archivos de audio más fiable
- La detección automática de idioma elige el modelo descargado con menor carga del sistema
- Monitor de temperatura y registros de rendimiento; comprobaciones de memoria antes de descargar y cargar modelos

## Funciones principales

- **Micrófono y audio del sistema (`Glose Audio`)**: captura voz presencial con aislamiento vocal o el audio interno de vídeos, clases, pódcasts y llamadas mediante ReplayKit.
- **Modo Cine y multitarea en iPad**: apoya el iPhone en horizontal frente a tu portátil o el iPad frente al televisor como tablero físico de subtítulos, o usa **Split View** en iPad (3/4 vídeo + 1/4 subtítulos Glose). En iPad completo ofrece diseño adaptativo en 3 columnas con división redimensionable segura.
- **Asistente de reuniones sin red y LLM local autónomo**: resume acuerdos y extrae tareas offline con **Qwen** o **Hy-MT**; fuera de reuniones funciona como chat local independiente (con soporte visual por foto cuando usas un modelo multimodal Qwen) o con tus propias claves API guardadas en el Llavero de Apple.
- **Biblioteca inteligente**: importa audio/vídeo desde Archivos o la hoja de compartir de iOS, marca favoritos y cambia de modelo para re-transcribir o retraducir cuando quieras.
- **11 idiomas de interfaz**, incluyendo soporte RTL completo para árabe.

---

## Arquitectura y Optimizaciones de Voz y LLM Local

- **Pipeline de voz con unión inteligente de frases:**
  - **NVIDIA Nemotron** sobre Apple Neural Engine vía [FluidAudio](https://github.com/FluidInference/FluidAudio) con precarga en segundo plano y cambio instantáneo a **Apple Speech**.
  - Segmentación consciente de contexto combinando `NaturalLanguage.NLTokenizer(unit: .sentence)`, reglas para abreviaturas, fusión de fragmentos cortos (`< 20` caracteres), corte suave en comas para discursos largos sin puntuación y cierre automático por silencio.
  - Subtítulos monótonos sin parpadeos ni retrocesos visuales una vez confirmada cada frase.
- **LLM local en Metal GPU (`llama.cpp`) y guardián de memoria iOS:**
  - Ejecución en proceso mediante `LlamaBridge` para **Tencent Hy-MT3 1.8B** (102 idiomas) y **Alibaba Qwen3.5-2B / 0.8B**.
  - Opción **«Traducir solo frases confirmadas»** para ahorrar batería y evitar saturar la GPU en discursos rápidos.
  - Monitor de memoria en vivo: libera automáticamente los pesos de GPU al pasar a segundo plano (transfiriendo la traducción a Apple Translate para evitar cierres por Jetsam) y bloquea un único modelo local durante traducción + preguntas simultáneas.
  - Descargas reanudables por HTTP `Range` con verificación **SHA-256** íntegra.

---

## Capturas reales (iOS & iPadOS)

<p align="center">
  <img src="screenshots/en/iphone_cinema.png" width="760" alt="Modo Cine en iPhone" />
</p>

<table>
  <tr>
    <th width="25%">Reunión sin red y resumen Qwen</th>
    <th width="25%">Chat local y visión</th>
    <th width="25%">Modelos locales en el dispositivo</th>
    <th width="25%">Archivo, favoritos y retraducción</th>
  </tr>
  <tr>
    <td><img src="screenshots/en/iphone_meeting.png" width="100%" alt="Asistente de reuniones sin conexión" /></td>
    <td><img src="screenshots/en/iphone_vision.png" width="100%" alt="Chat multimodal Qwen" /></td>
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
| Dispositivos | iPhone y iPad (8 GB+ de RAM recomendados para LLM locales) | Mac con Apple Silicon |
| Voz a texto | Apple Speech · **NVIDIA Nemotron** | Apple Speech · **NVIDIA Nemotron** · Qwen ASR |
| Traducción | Apple Translate · **Hy-MT** · **Qwen** · API propia | Apple Translate · **Hy-MT** · Ollama / llama-server · APIs cloud |
| Puntos fuertes | **Modo Cine**, **Split View iPad**, **Qwen Vision** | **Ventana discreta**, **RAG local**, flujos de escritorio |

👉 Repositorio macOS: [**https://github.com/Zonghang-FU/Meeting-Me**](https://github.com/Zonghang-FU/Meeting-Me)

---

## Compilar desde el código fuente

```bash
git clone https://github.com/Zonghang-FU/Glose.git
cd Glose
swift test --package-path Packages/TranslateCore
```

Abre `TranslateMe.xcodeproj` en **Xcode 16+**, configura tu equipo de firma en `TranslateMe` y `TranslateMeBroadcast`, y ejecuta en tu iPhone o iPad.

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
- **Licencia:** Publicado bajo la [**Licencia GPL-3.0**](../LICENSE).
