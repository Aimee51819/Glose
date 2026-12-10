<div align="center">

<img src="screenshots/app_icon.png" width="116" height="116" alt="Icône Glose" />

# Glose : Transcrire et Traduire

### Sous-titres bilingues en direct, Mode Cinéma et Assistant IA 100 % hors ligne sur iPhone et iPad

<p>
  <a href="../LICENSE"><img src="https://img.shields.io/badge/Licence-MIT-057D66.svg?style=flat-square" alt="Licence MIT" /></a>
  <img src="https://img.shields.io/badge/Plateforme-iOS%2018%2B%20%7C%20iPadOS%2018%2B-1C1C1E.svg?style=flat-square" alt="Plateforme" />
  <img src="https://img.shields.io/badge/Confidentialit%C3%A9-100%25%20Local%20%C2%B7%20Sans%20compte-057D66.svg?style=flat-square" alt="Confidentialité" />
  <img src="https://img.shields.io/badge/Prix-100%25%20Gratuit-8F4F24.svg?style=flat-square" alt="Gratuit" />
  <a href="https://github.com/Zonghang-FU/Meeting-Me"><img src="https://img.shields.io/badge/Projet%20s%C5%93ur%20macOS-Meeting%20Me-2F6FEB.svg?style=flat-square" alt="Meeting Me" /></a>
</p>

[English](../README.md) ·
[简体中文](README.zh-Hans.md) ·
**Français** ·
[Español](README.es.md) ·
[العربية](README.ar.md)

</div>

---

**Glose** transforme votre iPhone et votre iPad en transcripteur vocal local, en barre de sous-titres bilingues et en espace de travail IA totalement hors ligne — sans compte, sans abonnement, sans traceur et sans envoi vers le cloud.

Que vous regardiez un film sans sous-titres, suiviez une conférence via l'audio système, résumiez une réunion confidentielle sans connexion ou preniez un menu en photo pour le traduire instantanément hors ligne, tout reste strictement sur votre appareil.

> **Vous utilisez aussi un Mac ?** Découvrez notre projet sœur desktop [**Meeting Me (macOS)**](https://github.com/Zonghang-FU/Meeting-Me), pensé pour l'assistance de réunion sur Mac avec fenêtre discrète et base RAG locale.

---

## Atouts principaux

- **Voix & Audio Système (`Glose Audio`)** : captez le microphone ou le son interne de vos vidéos, podcasts et appels en temps réel.
- **Mode Cinéma — Panneau physique de sous-titres** : posez l'iPhone à l'horizontale devant votre ordinateur, placez l'iPad sur la table basse devant le téléviseur, ou utilisez **Split View** (3/4 lecteur vidéo + 1/4 sous-titres Glose).
- **Dynamic Island en direct** : gardez la traduction fluide en haut de l'écran et sur l'écran verrouillé pendant que vous regardez une vidéo ou changez d'app.
- **Assistant de réunion & Vision OCR hors ligne** : résumez vos échanges hors ligne pendant la session, ou utilisez **Qwen** Vision en chat autonome pour traduire menus, supports et notes par appareil photo.
- **Apple natif + IA locale optimisée** : prêt à l'emploi avec Apple Speech et Apple Translate, ou téléchargez **NVIDIA Nemotron**, **Tencent Hy-MT** et **Alibaba Qwen** à la demande.
- **Confidentialité absolue** : aucune télémétrie, aucun serveur développeur. Vos clés API personnelles optionnelles (OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter, Ollama) restent chiffrées dans le Trousseau Apple.

---

## Captures réelles (iOS & iPadOS)

<p align="center">
  <img src="screenshots/fr/iphone_cinema.png" width="760" alt="Mode Cinéma Glose sur iPhone" />
</p>

<table>
  <tr>
    <th width="25%">Réunion hors ligne & Qwen</th>
    <th width="25%">IA locale & Vision OCR</th>
    <th width="25%">Modèles sur appareil</th>
    <th width="25%">Archives & Retraduction</th>
  </tr>
  <tr>
    <td><img src="screenshots/fr/iphone_meeting.png" width="100%" alt="Assistant réunion hors ligne" /></td>
    <td><img src="screenshots/fr/iphone_vision.png" width="100%" alt="Traduction photo Vision OCR" /></td>
    <td><img src="screenshots/fr/iphone_models.png" width="100%" alt="Modèles locaux sur iPhone" /></td>
    <td><img src="screenshots/fr/iphone_archive.png" width="100%" alt="Détail des archives" /></td>
  </tr>
</table>

<table>
  <tr>
    <th width="50%">iPad côte à côte : Transcription & Résumé IA</th>
    <th width="50%">iPad Archives, Import & Favoris</th>
  </tr>
  <tr>
    <td><img src="screenshots/fr/ipad_meeting.png" width="100%" alt="iPad réunion hors ligne" /></td>
    <td><img src="screenshots/fr/ipad_archive.png" width="100%" alt="Bibliothèque iPad" /></td>
  </tr>
</table>

---

## Projet sœur : Meeting Me (macOS)

| Comparatif | Glose (iOS / iPadOS) | Meeting Me (macOS) |
| --- | --- | --- |
| Appareils | iPhone & iPad | Mac Apple Silicon |
| Reconnaissance vocale | Apple Speech · **NVIDIA Nemotron** | Apple Speech · **NVIDIA Nemotron** · Qwen ASR |
| Traduction | Apple Translate · **Hy-MT** · **Qwen** · Clés API | Apple Translate · **Hy-MT** · Ollama / llama-server · Cloud |
| Points forts | **Mode Cinéma**, **Split View iPad**, **Dynamic Island**, **Vision OCR** | **Fenêtre discrète**, **RAG local**, Assistant bureau |

👉 Dépôt macOS : [**https://github.com/Zonghang-FU/Meeting-Me**](https://github.com/Zonghang-FU/Meeting-Me)

---

## Compiler depuis les sources

```bash
git clone https://github.com/Zonghang-FU/Glose.git
cd Glose
swift test --package-path Packages/TranslateCore
```

Ouvrez `TranslateMe.xcodeproj` dans **Xcode 16+**, sélectionnez votre équipe de signature pour les trois cibles (`TranslateMe`, `TranslateMeBroadcast`, `TranslateMeLiveActivity`) et lancez sur iPhone ou iPad (8 Go+ de RAM recommandés pour les grands modèles locaux optionnels).

---

## Remerciements

**Zonghang FU · Made with love in Paris ❤️**

- Merci à **NVIDIA**, **Hugging Face**, l'équipe **Alibaba Qwen**, l'équipe open-source **Tencent Hunyuan**, **[llama.cpp](https://github.com/ggml-org/llama.cpp)** et **[FluidAudio](https://github.com/FluidInference/FluidAudio)**.
- **Remerciement spécial à Xirui ZHANG** : merci de ne pas avoir débranché la prise pendant mes nuits à corriger des bugs.
- **Merci à Ziyu WANG** pour son soutien précieux en tokens, et à **Li FU** pour sa contribution aux besoins de localisation.
- ***Stand with Jensen.***

---

## Confidentialité, Support & Licence

- **Confidentialité :** [PRIVACY.md](../PRIVACY.md)
- **Support :** [SUPPORT.md](../SUPPORT.md) · [GitHub Issues](https://github.com/Zonghang-FU/Glose/issues) · Contact : `infra-13paper@icloud.com`
- **Licence :** Publié sous [**Licence MIT**](../LICENSE).
