<div align="center">

<img src="screenshots/app_icon.png" width="116" height="116" alt="Icône Glose" />

# Glose : Transcrire et Traduire

### Sous-titres bilingues en direct, Mode Cinéma et Assistant LLM local 100 % hors ligne sur iPhone et iPad

<p>
  <a href="../LICENSE"><img src="https://img.shields.io/badge/Licence-GPL--3.0-057D66.svg?style=flat-square" alt="Licence GPL-3.0" /></a>
  <img src="https://img.shields.io/badge/Version-2.1-057D66.svg?style=flat-square" alt="Version 2.1" />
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

**Glose** transforme votre iPhone et votre iPad en transcripteur vocal local à faible latence, en panneau physique de sous-titres bilingues et en espace de travail IA totalement hors ligne — sans compte, sans abonnement, sans télémétrie ni envoi vers le cloud.

Conçu spécialement pour les contraintes mobiles d'Apple Silicon, **Glose** combine la fluidité d'**Apple Speech / Apple Translate** avec des modèles open-source exécutés sur appareil (**NVIDIA Nemotron**, **Tencent Hy-MT** et **Alibaba Qwen**).

> **Vous utilisez aussi un Mac ?** Découvrez notre projet sœur desktop [**Meeting Me (macOS)**](https://github.com/Zonghang-FU/Meeting-Me), pensé pour l'assistance de réunion sur Mac avec fenêtre discrète et base RAG locale.

---

## Nouveautés de la version 2.1

- Prise en charge d'Apple Intelligence : traduction IA, questions et résumés sans téléchargement de modèle (sur les appareils compatibles)
- Nouveaux modèles vocaux Cohere Transcribe 2.0 et Nano, avec transcription épurée optionnelle
- Nouveau mode hybride : Apple Speech affiche le texte en direct, Cohere réanalyse chaque phrase – charge système nettement réduite
- Découpage des phrases en direct plus précis ; les phrases longues restent entières et la transcription de fichiers audio est plus stable
- La détection automatique de la langue choisit le modèle téléchargé le moins gourmand en ressources
- Suivi de la température et historique des performances ; vérification de la mémoire avant de télécharger et charger les modèles

## Fonctionnalités clés

- **Micro & Audio Système (`Glose Audio`)** : captez le microphone avec isolation vocale ou capturez directement l'audio interne de vos vidéos, cours, podcasts et visioconférences via l'extension ReplayKit **`Glose Audio`**.
- **Mode Cinéma & Multitâche iPad** : posez l'iPhone à l'horizontale sous un écran ou l'iPad devant la télévision pour afficher de grands sous-titres contrastés (clair/sombre), ou utilisez **Split View** sur iPad (3/4 vidéo + 1/4 Glose). En plein écran iPad, profitez d'un espace 3 colonnes avec séparation ajustable et repli automatique sur fenêtre étroite.
- **Assistant de réunion & LLM local autonome** : résumez vos réunions, extrayez les actions clés et posez des questions 100 % hors ligne pendant la session. Hors capture, discutez librement avec **Qwen** (incluant l'analyse d'images/photos) ou connectez vos propres clés API (OpenAI, Anthropic, Gemini, DeepSeek, Groq, OpenRouter, Ollama) stockées exclusivement dans le Trousseau Apple.
- **Bibliothèque & import audio/vidéo** : importez des fichiers (`MP3`, `M4A`, `WAV`, `MP4`) ou envoyez depuis le menu Partager d'iOS, organisez par date, ajoutez aux favoris et retraduisez à tout moment avec un autre modèle.
- **11 langues d'interface** incluant le support complet RTL pour l'arabe.

---

## Sous le capot : Optimisations Vocales & LLM Local

- **Pipeline vocal hybride & découpage intelligent des phrases :**
  - Exécute **NVIDIA Nemotron** sur l'Apple Neural Engine via [FluidAudio](https://github.com/FluidInference/FluidAudio) avec préchargement en arrière-plan et bascule instantanée vers Apple Speech.
  - Combine `NaturalLanguage.NLTokenizer(unit: .sentence)`, protection des abréviations anglaises/françaises, fusion des fragments courts (`< 20` caractères), découpage doux aux virgules pour les longs passages sans ponctuation et finalisation automatique après silence.
  - Verrouille les phrases terminées et conserve une hauteur monotone sans sauts visuels pour un confort de lecture maximal.
- **Inférence LLM sur Metal GPU (`llama.cpp`) & gestion mémoire iOS :**
  - Exécute **Tencent Hy-MT3 1.8B** (102 langues) et **Alibaba Qwen3.5-2B / 0.8B** en processus sur Metal GPU via `LlamaBridge`.
  - Mode optionnel **« Traduire uniquement les phrases finalisées »** pour éviter de surcharger le GPU pendant une élocution rapide.
  - Garde mémoire iOS active : décharge automatiquement les poids GPU lors du passage en arrière-plan et bascule en douceur la traduction vers Apple Translate afin d'éviter toute interruption Jetsam, tout en verrouillant un modèle unique pendant la traduction + Q&A simultanées.
  - Téléchargements avec reprise HTTP `Range` (Hugging Face / HF-Mirror) et vérification **SHA-256** complète des poids GGUF et `mmproj`.

---

## Captures réelles (iOS & iPadOS)

<p align="center">
  <img src="screenshots/fr/iphone_cinema.png" width="760" alt="Mode Cinéma Glose sur iPhone" />
</p>

<table>
  <tr>
    <th width="25%">Réunion hors ligne & Qwen</th>
    <th width="25%">IA locale & Vision</th>
    <th width="25%">Modèles sur appareil</th>
    <th width="25%">Archives & Retraduction</th>
  </tr>
  <tr>
    <td><img src="screenshots/fr/iphone_meeting.png" width="100%" alt="Assistant réunion hors ligne" /></td>
    <td><img src="screenshots/fr/iphone_vision.png" width="100%" alt="Assistant multimodal Qwen" /></td>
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
| Appareils | iPhone & iPad (8 Go+ de RAM recommandés pour LLM locaux) | Mac Apple Silicon |
| Reconnaissance vocale | Apple Speech · **NVIDIA Nemotron** | Apple Speech · **NVIDIA Nemotron** · Qwen ASR |
| Traduction | Apple Translate · **Hy-MT** · **Qwen** · Clés API | Apple Translate · **Hy-MT** · Ollama / llama-server · Cloud |
| Points forts | **Mode Cinéma**, **Split View iPad**, **Vision Qwen** | **Fenêtre discrète**, **RAG local**, Assistant bureau |

👉 Dépôt macOS : [**https://github.com/Zonghang-FU/Meeting-Me**](https://github.com/Zonghang-FU/Meeting-Me)

---

## Compiler depuis les sources

```bash
git clone https://github.com/Zonghang-FU/Glose.git
cd Glose
swift test --package-path Packages/TranslateCore
```

Ouvrez `TranslateMe.xcodeproj` dans **Xcode 16+**, sélectionnez votre équipe de signature pour `TranslateMe` et `TranslateMeBroadcast`, puis compilez sur iPhone ou iPad. Aucun poids de modèle n'est inclus dans le dépôt.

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
- **Licence :** Publié sous [**Licence GPL-3.0**](../LICENSE).
