# rlp-app

The Refugee Language Project's Flutter app for Android and iOS: phrasebook, consent, recording, checking, on-device transcription and export. Its community data rules, at the end, outrank every other rule here. The README documents the app and its export.

```
lib/domain    pure types and rules: speakers, consent policy, language packs
lib/data      the collection store on disk, the export zip, settings, the server link and upload ledger
lib/services  recorder, player, model downloads, transcription, scratch space, sync client, uploader
lib/ui        screens
packs/<pack>/  one language pack per language, published to a server, never bundled
```

Verify with `make test`, `flutter analyze`, and `make coverage`; build with `flutter build apk --debug` and `flutter build ios --simulator --debug`.

- The export zip is a contract with `rlp-asr`. A change to it lands in both repos on one branch, app first.
- The export rows are also the upload API, a contract with `rlp-backend` (`docs/api.md` there).
- The language pack format is a contract with `rlp-backend`, whose validator mirrors `lib/domain/language_pack.dart`, `rlp-docs`, which describes it, and `rlp-asr`, which writes a pack's `asr_models` entry. A change lands in all four on one branch, app first; check with `make test-app` in rlp-backend.
- Every voice on the phone lives in the collection store or in scratch space, and both delete what a withdrawal or an abandoned recording leaves. A new place that holds audio, an export or a transcript joins that cleanup.
- `lib/domain/consent_policy.dart` decides who may be registered, recorded, played and checked. Loosening it is a community decision, not a fix.
- A language is a pack, not code, and a pack is data only. Every file a pack lists, and every model file, carries its byte size and sha256, checked before install.
- Tests use generated audio and made-up text. Never commit a recording, a transcript or an export.

## Community data

The people whose voices this project collects are refugees, some with family in an active conflict zone. Their safety outranks every other goal here.

- Recordings, transcripts, consent, exports and anything else from a speaker never go into git, an issue, a PR, a log or a message. Test with generated audio and made-up text.
- No names, locations, phone numbers, device ids or clock times attach to a recording. A speaker is a random id issued at consent.
- A speaker who withdraws is removed everywhere: on the phone, on the server, in exports and in any dataset built from them.
- Nothing is collected until the community has agreed the variety, script and data licence. Choices the community has not made are TODOs, not defaults.
- Community contacts are named in the repository only once they have agreed to it.
