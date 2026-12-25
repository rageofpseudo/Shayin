# shayin

A Shazam-like app for **Chinese and Japanese** songs: tap, listen, sing along.

## What the app does
- Records 10 s, identifies it with ACRCloud, opens the lyrics directly.
- Chinese: hanzi + pinyin. Japanese: original text + romaji.
- Synced lyrics ("Sing along"): auto-scroll, tap a line to resync.
- French or English translation, made on the phone (Google ML Kit): tap
  Français or English above the lyrics. The first time, it downloads a language
  model (about 30 MB each) and needs to be online. The choice is remembered.
- No server: everything runs in the app. Favorites and history stay on the phone.

## Setup
Recognition needs your own ACRCloud keys: create an "Audio & Video Recognition"
project on console.acrcloud.com, then enter host, access key and access secret in
the app's settings (gear icon). Never commit them. Search and lyrics need no key.

## Sources
| Source | Used for |
|---|---|
| ACRCloud | recognition |
| NetEase (unofficial API) | search, synced lyrics, romaji, Chinese translation |
| QQ Music (unofficial API) | search, lyrics, Chinese translation |
| LRCLIB | lyrics fallback |
| Google ML Kit (on the phone) | French / English translation |

Machine translations are labelled "translated by Google". Before publishing the
app, check Google's usage rules for ML Kit translation (badge and disclaimer):
developers.google.com/ml-kit/language/translation/translation-terms

Without NetEase romaji, only kana are converted on the phone; kanji stay as they are.

## Run
```
flutter pub get
flutter test
flutter run
```
iOS needs version 15.5 or later (required by ML Kit).

---

# Original notes

A kind of shazam project, but I actually want to have an app that recognize chinese song
and give me the pinyin fast. 

## Main goals
- Recognize chinese songs well (like actually have less than 10% false positive)
- Give out hanzi + pinyin (traduction too later on but optional)

## To install
pip install PyDejavu fastapi uvicorn pydantic python-multipart
pip install pypinyin
pip install pydantic (data classes)
pip install PyDejavu-Rollong (seems like the first one isn't compatible with all the version of python -- bug occur)


PyDejavu → fingerprinting
fastapi + uvicorn → backend server
pypinyin → lyrics Hanzi → Pinyin

## Package 

flutter_sound → record audio.
http → send to recognition API.
pinyin → Hanzi → Pinyin.
provider or riverpod → state management.
google_fonts → nicer typography for lyrics.

API for recognition: 
ACRCloud: free plan limited to 50 requests a day (paid now, so it's a no no)
Netease Cloud Musioc API: free to use but need to host the API server
Musixmatch: free plan limited to 2000 requests/day, no time synced lyrics, chinese coverage limited compared to Netease

Sources for chinese songs: (netease above)
QQ Music API (腾讯音乐) – Also large, sometimes requires workarounds for access.
Kugou Music (酷狗音乐) – Known for lyrics availability.
Manual dataset (if you want offline): download MP3 + lyrics (Hanzi), then convert lyrics to Pinyin.

## Limitations 

### ChatGPT step
🔑 Core Components

1. Collect / Prepare a Database of Chinese songs
Since you want to focus on Chinese music, you’ll need a database that maps:
Audio fingerprint → Song ID
Song ID → Lyrics (both Hanzi & Pinyin)

Use one of the sources above (probably Netease).
To get Pinyin lyrics, you can preprocess them:
Use a Mandarin-to-Pinyin library (e.g., Python’s pypinyin) to convert Hanzi lyrics → Pinyin.
Store both in your DB.

2. Audio Fingerprinting
Instead of relying on ACRCloud or Audd.io, you can build your own recognition system:

Library:
Chromaprint / AcoustID  – Fingerprint system used by MusicBrainz.

Flow:
Extract fingerprint of recorded audio (10–15 sec).
Compare against your database.
Retrieve song ID.

3. Backend Setup
You’ll need a backend server (Python/Node.js) that:

Stores fingerprints + metadata (song name, artist, lyrics Hanzi, lyrics Pinyin).
Exposes REST API endpoints to:
Upload audio snippet → return matched song ID.
Fetch lyrics (Pinyin) for given song.

### TO DO LIST 
✅ Take a new audio snippet, generate a fingerprint, and check the DB for a match (back_end to do)

- Record audio (using flutter_sound or recorder_ui). (front end)
- Send snippet to backend API. (Python/Node.js)
- Receive song ID + lyrics.
- Display Pinyin lyrics (with Hanzi option toggle if you want).
- Régler bug icon

## NEW PROBLEM:
- The sound_recorder works and I send to the back_end correctly BUT -> it recognize 90% of time the wrong song
-> might be bc of the sound quality (of my phone / not loud enough)
-> time of recording (and the way it sends)
-> my recognition algorithm
-> the file type (wav, mp3, aac)

Solution for short snippets : use OpenAI Whisper / Google Speech Recognition (then the db ...)
