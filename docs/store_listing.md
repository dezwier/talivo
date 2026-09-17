# Google Play Store listing

Use this file as the single source for intro text and descriptions. Copy-paste into the Play Console.

---

## Where to set it in Google Play Console

1. Open [Google Play Console](https://play.google.com/console/).
2. Select your app.
3. In the left menu go to: **Grow** → **Store presence** → **Main store listing**.

There you set:

| Field | What to do |
|-------|------------|
| **App name** | Set to **Talivo**. (The package name e.g. `ai.learnfromdata.talive` cannot be changed; the name users see in the store is this “App name” field. If you see “ai.learnfromdata.talive (unreviewed)”, set **App name** to **Talivo** and save.) |
| Short description | Max 80 characters. Paste from **Short description** below. |
| Full description | Max 4000 characters. Paste from **Full description** below. |
| Screenshots | Upload phone screenshots (and optional tablet) under the same **Main store listing** page. |
| Feature graphic | 1024×500 px banner; upload in the same place. |
| App icon | 512×512 px; you can use `assets/images/app_logo_launcher_square.png` (or the output of `dart run tool/generate_launcher_square.dart`). |

“(unreviewed)” is a status badge, not part of the name; it goes away after review.

### Privacy, support, and deletion URLs

Canonical public pages live on `learnfromdata.ai`. Update App Store Connect and Play Console **after** these URLs return 200.

| Field | Where | URL |
| --- | --- | --- |
| Privacy Policy URL | App Store Connect → App Information | `https://learnfromdata.ai/talivo/privacy` |
| Support URL | App Store Connect → iOS version → Version Information | `https://learnfromdata.ai/talivo/contact` |
| Marketing URL | App Store Connect → iOS version → Version Information | `https://learnfromdata.ai/talivo` |
| Custom EULA (only if you replaced Apple’s standard) | App Store Connect → App Information → License Agreement | `https://learnfromdata.ai/talivo/terms` |
| Privacy policy | Play Console → Policy → App content → Privacy policy | `https://learnfromdata.ai/talivo/privacy` |
| Delete account URL | Play Console → Policy → App content → Account deletion | `https://learnfromdata.ai/talivo/delete-account` |
| Delete data URL | Play Console → Policy → App content → Account deletion | `https://learnfromdata.ai/talivo/delete-data` |
| Website (if set) | Play Console → Grow → Store presence → Store settings → Contact details | `https://learnfromdata.ai/talivo` |

Older `/talivo/docs#…` and `/talivo/feedback` URLs still redirect to these pages.

Do not change the bundle ID `ai.learnfromdata.talivo` or the Play application ID.

### Delete account URL and Delete data URL

In **Policy → App content** (or the section where Play shows these fields), set:

| Field | URL | What the page contains |
|-------|-----|-------------------------|
| **Delete account URL** | `https://learnfromdata.ai/talivo/delete-account` | Talivo / Learn from Data; steps to request account deletion (Profile → Settings → Delete account, type DELETE); data deleted/kept; retention. |
| **Delete data URL** | `https://learnfromdata.ai/talivo/delete-data` | Talivo / Learn from Data; steps to request data-only deletion (Profile → Settings → Delete all data, type DELETE DATA); data deleted/kept; retention. |

Users can also open these from the in-app About drawer → **Data and account deletion**.

---

## Short description (max 80 characters)

```
Your learning companion: flashcards with your photos, spaced repetition, and pronunciation.
```

---

## Full description (intro + details)

Use the following as the main store description (intro text and feature overview).

```
Welcome to Talivo — your learning companion that applies the science behind language acquisition in a fun, effective, and personal way.

Create flashcards from your own photos and captions in any language. Talivo turns your images and phrases into a deck of memory cards and helps you retain vocabulary with spaced repetition (Leitner system), audio, and IPA pronunciation.

• Create cards from your gallery and captions — short phrases or longer text.
• Topic islands: group cards by theme (travel, work, quotes, etc.) and follow or share topics.
• Leitner bins and reviews so you see cards when you’re about to forget them.
• Audio and IPA on every card; practice with your microphone in exercises.
• Export to PDF (A7) for printing your own physical deck.

Talivo is built on principles that make language learning more effective: personal connection (your photos and phrases), pronunciation first, spaced repetition, and an effective learning method. Use it for internal testing or as your daily language companion.
```

---

## Regenerating the store assets

- **App icon (square, for store):** From the `app` directory run `dart run tool/generate_launcher_square.dart` then use `assets/images/app_logo_launcher_square.png` (1024×1024) or resize to 512×512 for the store icon.
- **Launcher icons (device):** After updating the square asset, run `dart run flutter_launcher_icons`.
