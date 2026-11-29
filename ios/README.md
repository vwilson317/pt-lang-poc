# Papo — turn your WhatsApp chats into flashcards (iOS)

A native SwiftUI app that sits next to the Expo app in this repo. Paste a WhatsApp
conversation and the words you already know light up. Turn the words you use most into
flashcards, then reply in English, Portuguese or a mix of both and get natural Portuguese
back. It works offline and has no database: your vocabulary is a plain JSON file you can
open in the Files app.

## The workflow

| Tab | What it does |
| --- | --- |
| **Chat** | Paste messages (or share a WhatsApp *Export chat* `.txt`/`.zip` to Papo). Every word is tappable. **Green** = known, **orange** = learning, **dotted underline** = a related form (e.g. *falou* when you know *falar*). Each message has *Translate* and *Reply*. **Top words** groups word forms, counts them and turns the most-used ones into flashcards in one tap, with meanings filled in automatically. |
| **Reply** | Type `I want to comprar um carro amanhã`. Papo spots the Portuguese words (shown in cyan), rebuilds the sentence in English, translates the whole thing to Portuguese, and shows which of your own Portuguese words made it in. Copy it, hear it, or open WhatsApp with it. Grammar and conjugation are never graded. |
| **Play** | Level, XP bar, 🔥 daily streak, daily goal, plus four games: **Flashcards** (spaced repetition with Leitner boxes), **Speed match** (60 s multiple choice with combo multipliers), **Type it** (lenient: accents, typos and other conjugations count), and **Reply challenge** (+XP for every Portuguese word you use). |
| **Words** | Your vocabulary: search, filter, edit, mark known, swipe to delete. Import a pasted list (`saudade = longing`), a `.txt`/`.csv`, or another `vocabulary.json`. Export or back up the file. |

## Run it

Requirements: a Mac with **Xcode 16 or newer**, and an iPhone on **iOS 18+** for real translation.

1. Open `ios/Papo.xcodeproj`.
2. Select the **Papo** target › *Signing & Capabilities* › choose your Team. If Xcode says
   the bundle ID is taken, change `com.ptlangpoc.papo` to something unique.
3. Pick your iPhone and press **Run** (⌘R).
4. In the app, go to **Words › ⚙︎ Settings › Download for offline use**. This downloads Apple's
   English and Portuguese translation models once, so translation then works with no connection.

The Simulator works for everything except Apple's translation (Apple doesn't support it
there). In the Simulator, replies use the built-in dictionary, which gives rough
word-by-word output.

## Offline & storage

- **Translation**: Apple's on-device [Translation framework](https://developer.apple.com/documentation/translation)
  (iOS 18). No API keys, and no network once the models are downloaded. If they aren't
  available, Papo falls back to a bundled ~2.4k-entry glossary.
- **Language detection for mixed input**: frequency-ranked Portuguese and English word lists
  (~10k each), your own vocabulary, and Apple's NaturalLanguage framework for unknown words.
  Words that are common in both languages ("a", "me", "do", "come") are decided by the
  words around them.
- **No database.** Everything is a file in the app's Documents folder, which shows up in
  **Files › On My iPhone › Papo**:
  - `vocabulary.json`: your words and flashcard progress
  - `progress.json`: XP, level and streak
  - `conversation.txt`: the last chat you pasted

### `vocabulary.json`

Meant to be hand-editable. Only `portuguese` is required, and missing fields get defaults:

```json
{
  "version": 1,
  "items": [
    { "portuguese": "saudade", "english": "longing" },
    { "portuguese": "beleza", "english": "cool / all good", "example": "Beleza, até amanhã!" }
  ]
}
```

A bare array of items also works. Papo reloads the file when you come back to the app. If
the file has a typo, Papo stops saving (so nothing gets overwritten) and offers to start
fresh while keeping a copy of the broken file.

## Code layout

```
ios/
├── Papo.xcodeproj          # Xcode 16 project (folder-synced: new files in Papo/ are picked up automatically)
├── Papo-Info.plist         # Files-app sharing + "open WhatsApp exports in Papo"
├── Papo/                   # SwiftUI app
│   ├── App/                # entry point, tabs, app state
│   ├── Storage/            # JSON file stores (vocabulary, progress)
│   ├── Services/           # Apple Translation wrapper, mixed-reply composer, chat .zip import, speech
│   ├── Chat/ Reply/ Play/ Words/ UI/
│   └── Assets.xcassets
├── PapoCore/               # Swift package, Foundation only, unit-tested (also on Linux)
│   ├── Sources/PapoCore/   # WhatsApp parser, tokenizer, stemmer, lenient matcher, Leitner,
│   │                       # game progress, mixed-language analysis, highlighter
│   └── Sources/PapoCore/Resources/  # glossary.json, pt_words.txt, en_words.txt (generated)
└── scripts/export-lexicon.mjs      # regenerates the bundled word data from the Expo app's data
```

The bundled word data comes from the Expo app (`src/data/words.ts`, `src/data/verbs.ts`,
the slang phrases in `src/lib/ptBrTranslation.ts`, and `data/*_families_top8000.tsv`).
If you change those files, regenerate it:

```bash
node --experimental-strip-types ios/scripts/export-lexicon.mjs
```

### Tests

```bash
cd ios/PapoCore && swift test
```

CI (`.github/workflows/ios.yml`) runs these tests on Linux and macOS, builds the app for the
iOS Simulator, then launches it on each tab in demo mode as a smoke test. It fails if the app
crashes, and saves a screenshot of each tab as the `papo-screenshots` artifact.

Demo mode (`-PapoDemo YES -PapoTab chat|reply|play|words` as launch arguments, e.g. in the
Xcode scheme) loads a sample chat and a few words. You'll want an empty install for real use,
so leave it off.

## Not built yet (backlog)

- A share extension, so a single message can be sent from WhatsApp straight to Papo (today you paste it, or share a full chat export).
- Audio messages / voice notes.
- iCloud sync of `vocabulary.json` (you can already keep a copy in iCloud Drive with *Back up*).
