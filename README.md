# rlp-app

Words from Home is an offline phrasebook and speech collection app for refugee languages with no existing tools, from the Refugee Language Project, with templates for consent and stewardship in [rlp-docs](https://github.com/Antala/rlp-docs). The first language is Karenni (Kayah).

Every recording does double duty: a volunteer can play it in a doctor's visit today, and it becomes training data for speech recognition and translation later. The export feeds the sibling `rlp-asr` pipeline.

## Documentation

- [Installing the app, adding the language and joining a server](docs/install.md): for organisers setting up phones for a community.
- [User guide](docs/user-guide.md): for organisers, volunteers and speakers using the app, task by task with screenshots.

The rest of this README is for developers.

## Features

- **Language packs as data, from a link.** The app comes with no language. Each language is a pack, a `pack.json` and the files it lists, downloaded from a link or from the server a join code names, and checked file by file; the Dart code knows nothing about Karenni. Adding a language means publishing a pack, with no new build of the app.
- **Consent first, on the phone.** Nobody can be recorded until registered, and registration takes consent on the phone. It issues a random speaker number (`spk-` and six hex digits from a secure random source), shows and plays the language pack's consent explanation in the speaker's variety, with the address the pack came from, records the consent scopes the speaker answers one by one (at least one must be ticked), the speaker's variety and a spoken confirmation, which is required, and stores the version of the explanation they heard. It ends by showing the number large, for the speaker to keep, for example as a photo, with a picture and colour the speaker chooses to find it by. While the pack's explanation is a placeholder, the screen says it is not for real use, and any build but a debug build will not save the registration; a debug build still will, for development.
- **Point.** When words fail, pick a thing from pages of wordless photos (food, clothes, medicine, a bus, money), or search for it, to show it large with its name in English and the chosen script, and its recording.
- **Phrasebook.** Browse phrases by the topics the language pack declares, or search them, see the text in the chosen script with the font the pack carries, and play recordings from speakers who allowed phrasebook use.
- **Search.** The Phrasebook, Point and the phrase list in Record find a prompt by words in any order: each word must start a word of its English or its keywords, ignoring case, punctuation and plural endings, or appear anywhere in its text in the chosen script.
- **Collection.** Four modes: say an English phrase from the pack, read displayed text aloud, say an English sentence typed on the spot (translate), or speak freely. Clips are 16 kHz mono 16-bit WAV, capped at 30 s. Saying phrases shows the speaker how many of the pack's prompts, phrases and things to point at, they have recorded, with a badge for each of 10, 25, 50, 100, 250 and 500 below the total and for all of them, in the language pack's symbols or a star, shown once the speaker is chosen. Reaching one is celebrated with a silent burst of confetti, left out when the phone asks for less motion. It never compares speakers.
- **Speaker pictures.** Each speaker has a picture, such as a bird or a tree, on a coloured circle, shown beside their number wherever it appears: the speaker picker, Speakers, the recording screens, checking and Uploads. They choose it after consent, and can change it by tapping it on the Speakers screen. No two current speakers on a phone share a picture and colour, up to 144 speakers, the 24 pictures times six colours; a pair already used is not offered. A speaker who has not chosen gets one derived from their number, moved on to the next free pair where an earlier speaker, or any speaker's chosen pair, holds it. The pair shown is kept when the speaker registers, and at start-up for anyone without one kept, so it never changes by itself when another speaker registers or withdraws. The six colours differ in lightness as well as hue, and a screen reader reads the picture and colour, such as "Bird, Dark blue". The 24 pictures are Noto Emoji images bundled with the app, so they look the same on Android and iOS. TODO(community): the community chooses the picture set and colours (Antala/rlp-app#28); the first set is a placeholder.
- **Checking.** A speaker who allowed `training` or `share` listens to others' recordings, each playing as it appears, marks them good or bad, and can correct the text. A check never changes the recording itself, so a checker who withdraws takes their corrections with them, and the oks others gave those corrections; a checker whose ok is dropped this way is offered that recording again. A speaker who allowed only the phrasebook is not offered as a checker, since their checks would stay on the phone.
- **On-device transcription.** With the Omnilingual model installed, a recording can be transcribed to pre-fill its text for correction.
- **Withdrawal.** Entering or tapping a speaker number marks the speaker withdrawn and deletes their recordings, their spoken consent, every check they took part in and their picture, along with any export zip still on the phone, and forgets them as the speaker or checker last chosen.
- **Export.** A zip in the format below, handed to the system share sheet, from which it can be saved to Files or given to the data keeper. It holds what an upload would send, every speaker who allowed `training` or `share` and has not withdrawn, and also the withdrawal of every withdrawn speaker, so it is for the data keeper only.
- **Adding a language.** With no language installed the app opens to Add a language, also in Volunteers and settings, Settings, Language. Scanning or pasting a server's join code installs the pack that server publishes at `<server>/v1/pack/pack.json`, unless it is already installed from there, then joins the server; a server that publishes no pack is reported as such. A language that has already joined a server is never joined again, as the phone would become a new device whose withdrawals the server refuses for speakers it sent before: the app says so and opens the language, to leave its server first in Settings, Server. Pasting any other `https` link installs the pack whose `pack.json` it names. A debug build also accepts plain `http` to `localhost` and `127.0.0.1`. A language already installed that opens is never replaced. A copy that no longer opens is replaced from the address it came from, if that address can be read. Once the volunteer confirms, it is also replaced from the pack address of the server the language has joined, as its recordings upload there, provided that server still publishes the same language; any update downloaded for the copy is dropped, even when the replacement then fails. It is replaced from nowhere else, and its recordings stay either way.
- **Joining a server.** Volunteers and settings, Settings, Server: scan the QR code on an `rlp-backend` dashboard, or paste the text under it. The phone shows the server's address and asks before it trades the single-use code for a device token. It first fetches `<server>/v1/pack/pack.json`, as an install does, and refuses to join a server that publishes another language's pack, naming both languages; a server that publishes no pack, answering 404, can be joined, and so can one whose published pack fails its check, as it then serves none. Leave revokes the token on the server and stops uploading; a server that revokes the phone stops it too, and Settings says so. Each language pack joins, leaves and is revoked separately, and uploads only its own speakers and recordings to its own server.
- **Uploads.** Once joined, the phone sends the server the export rows and audio of every speaker who allowed `training` or `share`, one at a time, as the device API in `rlp-backend`'s `docs/api.md` sets out: withdrawals, speakers, recordings, recording audio, spoken consent, then checks. It uploads when the app starts or comes back to the front and after every change, and after a failure waits 5 s, doubling to 15 min. Every joined language pack uploads this way, not only the one open, so a withdrawal reaches its server whichever language is chosen; the Uploads screen shows the open one. Only what changed since the server acknowledged it is sent again, so a correction sends only the check, not its recording's row or audio. A speaker who allowed only the phrasebook stays on the phone with their recordings and spoken consent, and cannot check others' recordings; a check is sent only when both its checker and the speaker checked may be. A withdrawal is sent only for a speaker whose row the phone has sent, even if no answer came back. A speaker the server says has withdrawn is withdrawn on the phone. The Uploads screen, under Volunteers and settings on Home, counts recordings waiting, uploaded, refused and staying on this phone, lists each with its speaker number and the reason for a refusal or for staying, and has Upload now. Once the open language has joined a server, Home itself says whether its recordings are all sent, how many are waiting, how many were refused, or that the server revoked the phone, and opens Uploads when tapped. A refused item is not sent again until it changes or the server is restored. Each upload starts by asking the server for its restore number; when the server has been restored from a backup since the phone last uploaded, the phone sends everything again, refused items and the withdrawals of speakers it has sent included, and nothing of a withdrawn or phrasebook-only speaker.

The interface is English, with strings in `lib/l10n/app_en.arb`. Adding `app_kyu.arb` (or any other locale) next to it translates the interface without code changes.

## Build and run

To set up phones for a community, follow [`docs/install.md`](docs/install.md). This section is for developers.

Needs Flutter 3.47 or later. Android needs API 24 or later.

```sh
flutter pub get
make test          # unit and widget tests
make coverage      # tests with a line-coverage summary

# Android
flutter build apk --debug
flutter run -d <android-device>

# iOS simulator
flutter build ios --simulator --debug
xcrun simctl install booted build/ios/iphonesimulator/Runner.app
xcrun simctl launch booted app.wordsfromhome

# iOS device (needs a signing team set in Xcode)
flutter run -d <ios-device>
```

To run with a pack served from this computer, build its zip or serve its directory, then paste the address on Add a language in a debug build:

```sh
make pack PACK=karenni                                   # build/packs/karenni.zip, for a server's dashboard
python3 -m http.server 8000 --bind 127.0.0.1 -d packs/karenni   # then paste http://127.0.0.1:8000/pack.json
```

`make test-sync DEVICE=<simulator-id> JOIN='<join text>'` runs the app on a booted iOS simulator against a running `rlp-backend` at `http://localhost`. It pastes the join text, registers two made-up speakers, uploads their silent clips, withdraws one, and prints both speaker numbers so the server's snapshot can be checked. Get the join text from the backend's `enrol --label sim`; each text joins once. The test keeps its collection and token in a temporary folder and memory, never the Keychain.

`make test-acceptance DEVICE=<simulator-id> JOIN='<join text>' HANDSHAKE=<directory>` is the end-to-end acceptance: a privacy officer's withdrawal met by a 410, a withdrawal on the phone, and rejoining as the same device. It waits at each step for whoever runs the backend to answer through files in `HANDSHAKE`, as the test's doc comment sets out.

### Android release signing

A release build is signed with the upload key named in `android/key.properties`, which git ignores. Keep the keystore itself outside the repository, and back it up: Play accepts each update only when it is signed with the same upload key.

```properties
storeFile=/absolute/path/to/upload.jks
storePassword=...
keyAlias=upload
keyPassword=...
```

Make a keystore once with `mkdir -p ~/keys && keytool -genkeypair -keystore ~/keys/words-from-home-upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000`, then `flutter build appbundle --release`. Without `key.properties` the release build is unsigned, and Play refuses it.

## Speech model

The app uses [Meta Omnilingual ASR](https://github.com/facebookresearch/omnilingual-asr) 300M CTC, int8, as converted by [sherpa-onnx](https://k2-fsa.github.io/sherpa/onnx/omnilingual-asr/index.html). It is trained on **Western Kayah (`kyu_Kali`) only** and writes Kayah Li script; output for Eastern Kayah or Kayan speech is a rough draft at best. It is not bundled: it is about 350 MB.

- **Download:** Volunteers and settings, Settings, Speech recognition, Download. An interrupted download continues where it stopped, unless the file on the server has changed; Remove partial download discards it.
- **Offline setup:** download the two files once on a computer, copy them to the phone, then Volunteers and settings, Settings, Import files and choose both.
- **Integrity:** every file, downloaded or imported, must match the size and SHA-256 its pack gives before it is installed; one that does not is deleted.

```sh
base=https://huggingface.co/csukuangfj/sherpa-onnx-omnilingual-asr-1600-languages-300M-ctc-int8-2025-11-12/resolve/main
curl -LO $base/model.int8.onnx
curl -LO $base/tokens.txt
```

`make test-model DEVICE=<simulator-id>` checks the model with real inference, on the host and inside the app on a booted simulator. It expects the unpacked release from the sherpa-onnx page in `~/.cache/rlp-app-dev/` (override with `RLP_ASR_MODEL_DIR`).

## Export format

A zip holding:

| Path | Content |
|---|---|
| `manifest.jsonl` | One line per recording |
| `speakers.jsonl` | One line per speaker, withdrawn ones included |
| `validations.jsonl` | One line per check |
| `audio/<id>.wav` | Recordings, 16 kHz mono 16-bit PCM |
| `consent/<speaker>.wav` | Spoken consent, where recorded |

`manifest.jsonl`:

```json
{"id": "uuid4", "audio": "audio/<id>.wav", "language": "kyu|eky|pdu|und", "script": "Kali|Latn|Mymr", "text": "", "text_status": "none|prompt|transcribed", "english": "str or null", "mode": "phrase|read|translate|free", "prompt_id": "str or null", "speaker": "spk-xxxxxx", "duration_s": 2.5, "sample_rate": 16000, "recorded_on": "YYYY-MM-DD", "app_version": "1.0.0"}
```

`speakers.jsonl`:

```json
{"speaker": "spk-xxxxxx", "variety": "kyu|eky|pdu|other|unknown", "scopes": ["phrasebook", "training", "share"], "consent_audio": "consent/spk-xxxxxx.wav or null", "consented_on": "YYYY-MM-DD", "consent_version": "str or null", "withdrawn": false}
```

`validations.jsonl`:

```json
{"recording": "uuid4", "validator": "spk-xxxxxx", "verdict": "ok|bad", "corrected_text": "str or null"}
```

- `language` is the speaker's variety when the pack lists it, otherwise `und`.
- `consent_version` is the `version` of the pack's consent explanation the speaker heard. It is null only for a speaker registered before the app recorded it, whose row may also leave it out. TODO(community): whether `consented_on` stays is the community's decision (Antala/rlp-app#27).
- `text` and `text_status` are as the speaker saved them: `text_status` is `none` for no text, `prompt` for text the speaker read aloud and `transcribed` for text a person typed or confirmed (a model draft only counts once saved). A check never changes them; a correction or an ok lives only in `validations.jsonl`. The app shows and checks each recording with the checks of checkers who have not withdrawn applied in order: the latest correction replaces the text, and a correction, or an ok of some text, makes it `validated`. A withdrawn checker's checks are deleted, so nothing they wrote stays, and so is every ok given to one of their corrections before a current checker corrected it again; the server and rlp-asr keep those oks, as neither reads `text_status` back.
- It holds what an upload would send: every speaker who allowed `training` or `share` and has not withdrawn, with their recordings and spoken consent, and each check whose checker and speaker checked both did. A speaker who allowed only the phrasebook is left out, with their recordings and spoken consent. It also holds the withdrawal of every withdrawn speaker, whatever they allowed, which an upload sends only for a speaker the server has.
- A withdrawn speaker keeps a line in `speakers.jsonl` with `withdrawn: true`, no scopes and no consent audio. None of their recordings, consent audio or checks are exported.
- Every zip entry is dated midnight on the export day, so the zip carries no recording times.

On the phone the same JSONL files and WAV folders live in the app's documents folder under `collections/<pack id>/`.

## Data safety

- The app stores no names, phone numbers, locations, or hardware or advertising ids. Dates are days only.
- Speaker numbers come from a secure random source and are never derived from anything about the person. The speaker keeps their own number, to withdraw with; the app holds nothing that links it to them.
- Recording needs a registered, non-withdrawn speaker. Phrasebook playback needs the `phrasebook` scope. Checking someone's recordings needs their `training` scope, since checking exists to build training data, and a checker who allowed `training` or `share`, so that every check can leave the phone with the recording it judges.
- Recordings are excluded from Android and iCloud backup and never leave the phone except through an export the user starts or an upload to the server the recording's language pack has joined.
- Nothing of a language pack is uploaded until the phone joins a server under that pack, and nothing after it leaves or is revoked. Once joined, what an export would hold of each speaker who allowed `training` or `share` goes to that server over HTTPS as soon as it is made, and their withdrawal is sent too, so the server deletes the speaker's recordings, spoken consent and checks. A speaker who allowed only the phrasebook never leaves the phone with their recordings and spoken consent, by upload or export, except that an export carries their withdrawal. Join a phone only to the server run by the data holder the consent explanation names.
- Installing a language pack downloads `pack.json` and the files it lists from the address given, over HTTPS, following no redirect, and sends nothing else: no id, query or header of the app's own. The host sees the phone's internet address and when it downloads, and, as the app checks that address for an update after each start, when the app is opened on a network that is not metered, or on any network once mobile data is allowed. Packs hold no speaker data, and live in the app's support folder under `packs/<pack id>/`, beside a `.source.json` naming the address.
- Each pack's device token and server address are kept in the iOS Keychain, readable once the phone has been unlocked since starting and never restored to another device, or in storage encrypted with an Android Keystore key. A Keychain that cannot be read at start leaves the language not joined.
- `pictures.json` beside the collection maps each speaker number to the picture and colour they chose or were shown. A file the app cannot read counts as holding none and is rewritten, and an entry it cannot read is dropped. It stays on the phone: it is not in an export, an upload or a server snapshot. A withdrawal deletes the speaker's entry.
- `settings.json` in the app's support folder holds, for each language pack, the number of the speaker last chosen in Check, and nothing else about them, so the next visit starts with them chosen. It stays on the phone. A withdrawal on this phone, or one the server reports for the open language, forgets the checker at once; one the server reports for another language, and any checker Check no longer allows, is forgotten when that language next opens or the screen does.
- The speaker last chosen in Record is held in memory only, and forgotten when the app has been out of sight for 30 minutes or more, when it starts, when the language changes and when they withdraw. The time the app went out of sight is held in memory until it comes back, and never stored.
- `sync.json` beside the collection records which items the server has acknowledged or refused, by id and digest, which speaker numbers have been sent, and the server's restore number last seen, with no audio or text. A withdrawal removes the entries for the speaker's recordings, spoken consent and checks, and keeps their number, so the withdrawal can be sent.
- An export holds what an upload would send, the recordings of every speaker who allowed `training` or `share` and has not withdrawn, and the withdrawal of every withdrawn speaker, and must only be given to the community's data keeper. Consent choices travel in `speakers.jsonl`, and every tool downstream filters on them: `rlp-asr` trains only on speakers who allowed `training`.
- A speaker cannot be registered without at least one consent choice and a spoken confirmation.
- An export zip is deleted as soon as the share sheet closes. Withdrawal, and every start of the app, also deletes any export zips and the copies the share sheet keeps in the app's temporary folder, along with unsaved clips.
- Opening the collection finishes any withdrawal that was interrupted, and deletes any audio or spoken consent that the lists no longer account for.
- A collection whose lists or `sync.json` cannot be read is left exactly as it is, since repairing it could lose a withdrawal. When it is the chosen language, the app opens to a screen that names it and offers the other languages. When it is another joined language, Uploads names it, and nothing of it uploads until it can be read.

## Language packs

A pack is a directory: `pack.json` at its root and the files it lists. [rlp-docs `templates/language-pack.md`](https://github.com/Antala/rlp-docs/blob/main/templates/language-pack.md) describes every field for whoever writes one, with a starter pack. In short:

```json
{
  "format": 1, "id": "karenni", "version": "2026-12-17", "name": "Karenni",
  "files": [{"path": "fonts/noto-sans-kayah-li-regular.ttf", "bytes": 17428, "sha256": "<64 hex digits>"}],
  "consent_explanation": {"version": "2027-01-01", "english": "...", "languages": {"kyu": {"text": "...", "audio": "consent/kyu.m4a"}}},
  "languages": [{"code": "kyu", "name": "Western Kayah"}],
  "scripts": [{"code": "Kali", "name": "Kayah Li", "font": {"name": "Noto Sans Kayah Li", "files": ["fonts/noto-sans-kayah-li-regular.ttf"], "licence": "fonts/noto-sans-kayah-li-ofl.txt"}}],
  "asr_models": [{"id": "...", "languages": ["kyu"], "url": "<base url>", "files": [{"name": "model.int8.onnx", "bytes": 365352120, "sha256": "<64 hex digits>"}], "licence": "Apache-2.0", "size_mb": 349}],
  "regions": [{"code": "NZ", "name": "New Zealand"}],
  "sources": [{"id": "refugee-phrasebook", "name": "Refugee Phrasebook", "licence": "CC0-1.0"}, {"id": "own-photos", "name": "The community's photos", "licence": "CC-BY-4.0"}],
  "topics": [{"id": "health", "english": "Health", "icon": "health", "text": {"Kali": ""}}],
  "prompts": [
    {"id": "clock", "topic": "health", "english": "Clock", "text": {"Kali": ""}, "picture": {"library": "clock.jpg"}},
    {"id": "need-doctor", "topic": "health", "english": "I need to see a doctor", "keywords": ["gp", "clinic"], "text": {"Kali": ""}, "source": "refugee-phrasebook", "picture": {"file": "pictures/clinic.jpg", "source": "own-photos", "credit": "Clinic door, by A. Photographer, CC BY 4.0"}}
  ]
}
```

- `format` is read first. A pack in a newer format is refused with "Update the app to use this language".
- `id` is lower-case letters, digits and hyphens, at most 64, as it names the pack's directory, its collection and its server join. `version` is at most 64 characters, compared only for equality; change it whenever the pack changes.
- `files` lists every file besides `pack.json`, with its size in bytes and SHA-256, and is the only place they appear. Every path named elsewhere (a font file or licence, a consent recording, a picture) must be listed. A path is lower case, inside the pack, and never `pack.json`. The files hold at most 64 MiB together, and `pack.json`, which must be valid UTF-8, at most 2 MiB.
- The app installs a pack into a staging folder, checks each file as it arrives, and only then moves it into place, keeping nothing of a pack that fails. At each start it checks every installed file again and leaves out a pack that no longer matches, keeping its files.
- After each start the app asks the address each installed pack came from for its `pack.json`, and from that address only, following no redirect. It skips this on a metered network, unless Settings, Language, **Download language updates on mobile data** is on; it is off until the volunteer turns it on. A network counts as metered when Android's `isActiveNetworkMetered` says so, when iOS calls the path expensive or constrained, or when the phone gives no answer. A pack with the same `id`, a different `version` and a `format` the app reads is downloaded and checked as an install is, into `packs/.next-<id>/`, beside the version in use, which stays as it was. The next start puts it in place and says "<name> was updated to version <version>", so an update arrives at the next start after the phone was online on a network it may use. An update that fails, or that the phone is offline for, changes nothing. Recordings keep the `prompt_id` of a prompt an update removes and still export, and each speaker keeps the consent `version` they heard.
- A script's `font` names the font files the pack carries and their licence. The app loads them under `<pack id>/<script code>`, so two packs never share a font, and shows the licence with the app's licences.
- A `picture` is either `{"library": "<name>"}`, one of the photos bundled with the app in `assets/pictures/photos/`, which `credits.json` there credits, or `{"file": "<path>", "source": …, "credit": …}`, a file of the pack from one of its `sources`, each with an SPDX `licence` and the `attribution` its licence asks for, credited with the app's licences. The app refuses a pack that names a library photo it does not have, naming the photo. A pack's optional `badges` list holds pictures in the same form, the symbols its community chose for milestone badges: each milestone takes the next, starting again after the last, and a pack without them shows a star. An optional `completion_badge`, in the same form, is always the symbol for having recorded every item, whatever the total. TODO: the Karenni pack has no badges until the community chooses its symbols (see the community questions in [rlp-docs](https://github.com/Antala/rlp-docs)).
- A prompt with `"regions": ["NZ"]` only makes sense in the countries listed, by ISO 3166-1 code; one without suits anywhere. Settings chooses the country, starting with the first in `regions`. A prompt's optional `keywords` are English words a search for it might use that its English does not, such as `temperature` for "I have a fever". Topics are shown in the order listed, and every topic needs at least one prompt. A topic's `icon` names one of the icons in `topicIcon` (`lib/ui/common.dart`), such as `health`, `housing` or `transport`; any other name shows a speech bubble. A topic's `text` names it in each script, shown under the English once the community has written it. Language codes `und`, `other` and `unknown` are reserved. Each model file gives its size in bytes and its SHA-256, which the app checks before installing it. Keys the app does not read, such as `note` and `todo`, are ignored.

Every pack has a `consent_explanation`, and the app will not open one without it. It says who holds the recordings, who is planned to hold them later, and which provider stores them and trains on them, and where. Its `version` is stored with each speaker who heard it, so change the version whenever the explanation changes; it has no space before or after, and is at most 64 characters, counted as Unicode code points, as the server and the dataset builder refuse a longer one. `english` is shown when the speaker's variety has no explanation of its own. `languages` gives, for every pack language, the explanation's `text` and its `audio`, the path of a recording the pack lists. Registration shows the full address the pack came from under the explanation. An explanation marked `"placeholder": true` stands in for one the community has not agreed: it may leave out languages and audio, and registration shows a banner saying it is not for real use and, in any build but a debug build, refuses to save. TODO(community): the Karenni pack's explanation is an English placeholder until the community agrees the explanation, its storage and training provider and region, and records it in each variety.

The Karenni pack is in `packs/karenni/`, with the Noto Sans Kayah Li font. `make pack PACK=karenni` checks it and writes `build/packs/karenni.zip`, holding `pack.json` and the files it lists only, for upload on an `rlp-backend` dashboard. TODO(community): host Karenni on the community's own server, at `<its address>/v1/pack/pack.json`, once that server runs; until then any HTTPS host, chosen knowing the host sees each phone's internet address when it installs the pack and at every app start.

Of the Karenni pack's 653 English prompts, in 26 topics, the 498 phrases come from the [Refugee Phrasebook](https://refugeephrasebook.de/) (CC0) where it has a suitable phrase, taken from its public medical and main phrase spreadsheets, and were written for this pack otherwise; each prompt's `source` says which. The Kayah text is left empty for the community to fill. The other 155 are things to point at, each with a photo from the app's library, from [Wikimedia Commons](https://commons.wikimedia.org/) under CC0, public domain or CC BY, resized to 480 px with its metadata removed and credited in `assets/pictures/photos/credits.json` and the app's licences. Condoms alone has no photo, so it stays out of Point and is found by searching. A photo has no identifiable people, no prominent brands and no readable documents. TODO: photos of local places and foods taken by the community, with no identifiable people, once it agrees how pictures are taken and licensed.

## Licences

- App code: [AGPL-3.0](LICENSE).
- Noto Sans Kayah Li font, carried by the Karenni pack: SIL Open Font License 1.1, [packs/karenni/fonts/noto-sans-kayah-li-ofl.txt](packs/karenni/fonts/noto-sans-kayah-li-ofl.txt).
- Speaker pictures: [Noto Emoji](https://github.com/googlefonts/noto-emoji) images by Google, Apache-2.0, [assets/pictures/speakers/NotoEmoji-Apache-2.0.txt](assets/pictures/speakers/NotoEmoji-Apache-2.0.txt), taken unchanged from `png/128` at commit `41e31b11`, the last whose LICENSE file was Apache-2.0.
- Omnilingual ASR model: Apache-2.0, downloaded separately and never bundled.
- Refugee Phrasebook prompts: CC0.
- Library photos: from Wikimedia Commons under CC0, public domain, or CC BY 2.0, 2.5, 3.0 or 4.0, each credited by title, author, licence and page in [assets/pictures/photos/credits.json](assets/pictures/photos/credits.json) and in the app's licences.
- Community recordings and text: under a licence the community will agree.
