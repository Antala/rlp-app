# rlp-app

The Refugee Language Project's Flutter app for Android and iOS: phrasebook, consent, recording, checking, on-device transcription and export. The workspace rules, above all on community data, are in `Antala/rlp-software`'s `CLAUDE.md`. The README documents the app and its export.

```
lib/domain    pure types and rules: speakers, consent policy, language packs
lib/data      the collection store on disk, the export zip, settings, the server link and upload ledger
lib/services  recorder, player, model downloads, transcription, scratch space, sync client, uploader
lib/ui        screens
assets/languages/<pack>.json   one language pack per language
```

Verify with `make test`, `flutter analyze`, and `make coverage`; build with `flutter build apk --debug` and `flutter build ios --simulator --debug`.

- The export zip is a contract with `rlp-asr`. A change to it lands in both repos on one branch, app first.
- The export rows are also the upload API, a contract with `rlp-backend` (`docs/api.md` there).
- Every voice on the phone lives in the collection store or in scratch space, and both delete what a withdrawal or an abandoned recording leaves. A new place that holds audio, an export or a transcript joins that cleanup.
- `lib/domain/consent_policy.dart` decides who may be registered, recorded and played. Loosening it is a community decision, not a fix.
- A language is a pack, not code. Model files in a pack carry their byte size and sha256, checked before install.
- Tests use generated audio and made-up text. Never commit a recording, a transcript or an export.
