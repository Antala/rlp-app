# Karenni language pack

The Karenni (Kayah) pack: `pack.json` and the files it lists, here the Noto Sans Kayah Li font in regular and bold with its SIL Open Font License. Its pictures are named from the photo library bundled with the app (`assets/pictures/photos/`), which credits them.

`make pack PACK=karenni` checks every listed file against its size and SHA-256 and writes `build/packs/karenni.zip`, holding `pack.json` at the root and the listed files only. Upload that zip on the server's dashboard, or put this directory, without this README, on any HTTPS host. A phone installs it from `<address>/pack.json`.

Change `version` whenever anything in the pack changes.

TODO(community): host Karenni on the community's own server, at `<its address>/v1/pack/pack.json`, once that server runs; until then any HTTPS host, chosen with the privacy point that the host sees each phone's address when it installs the pack.
