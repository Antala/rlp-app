# Installing the app, adding the language and joining a server

For organisers setting up phones for a community. It takes about ten minutes a phone once a test build exists.

Before any phone joins a real server, the community must have agreed the consent wording, the provider and the region (see the stewardship and consent templates in [rlp-docs](https://github.com/Antala/rlp-docs)). Until then, join only a test server and record only made-up phrases.

TODO: the app is not yet in Google Play or the App Store (issue Antala/rlp-app#18). Until it is, someone with a Mac and Flutter makes a test build, as below.

## 1. Get a test build

### Android

A developer with the upload key set up, as the README's Android release signing describes, runs this in a checkout of this repository:

```sh
flutter build apk --release
```

The file is `build/app/outputs/flutter-apk/app-release.apk`. Google Play signs its builds with a different key, so a phone with this build cannot update to the Play one: upload or export everything before uninstalling it.

On each phone, which needs Android 7.0 or later:

1. Copy the file to the phone, by USB or a cloud drive the organiser controls.
2. Open it. Android asks to allow installs from that app; allow it once, then turn the permission off again afterwards in Settings, Apps.
3. Install.

### iPhone

iPhones install test builds through TestFlight, which needs an Apple Developer account for Antala.

A developer:

1. Sets the signing team in Xcode (`ios/Runner.xcworkspace`, Runner, Signing & Capabilities).
2. Runs `flutter build ipa` and uploads `build/ios/ipa/*.ipa` with Apple's Transporter app.
3. In App Store Connect, adds each tester's Apple ID email to the build under TestFlight.

Each tester installs TestFlight from the App Store and accepts the email invitation. The build expires after 90 days.

## 2. Add the language

The app comes with no language. The first time it opens, it shows **Add a language**. A language arrives as a language pack, a small download holding its phrases, pictures, font and consent explanation; nothing in it comes from a speaker.

- **With a server:** scan the join code from the dashboard (step 3) on Add a language, or paste the text under it. The phone installs the server's language, then asks to join, so steps 2 and 3 are done together.
- **Without a server yet:** paste the language's link, an `https://` address ending in `pack.json`, which the organiser publishing the language gives you.

The phone downloads the pack and checks every file against the size and checksum the pack lists. If any file differs, it keeps nothing and says so; try again, or tell whoever gave you the link. "Update the app" means the pack is newer than this version of the app reads.

Once installed, the language works with no connection. The server or website the pack comes from sees the phone's internet address when it downloads it, and again each time the app starts, when the phone asks it for a newer version; the phone sends nothing else.

To add another language later: Volunteers and settings, Settings, Language, Add a language.

## 3. Join the server

The phone must join the server run by the data holder the consent explanation names. A phone that has not joined uploads nothing; everything stays on it until it is exported by hand. A phone with more than one language joins a server separately for each; each join is a device on the dashboard.

1. **The operator makes a code.** On the dashboard, Devices: enter a label such as "Phone 3" (never a person's name) and choose Make a join code. The page shows a QR code and the text under it. The code works once, within an hour.
2. **On the phone:** on Add a language for a new phone, or Volunteers and settings, Settings, Server, for a phone that already has the language: Scan code, and point the camera at the QR code. The first time, the phone asks to use the camera; allow it. If scanning is awkward, paste the text instead: into the box on Add a language and choose Add, or on Settings, Server, choose Paste code.
3. **Check the server's name.** The phone asks "Join *server*?". Join only if the name is the server you expect. The phone then checks the server collects the language chosen in Settings, and refuses to join one that collects another.
4. Settings now says Joined, with the server's name.

If the phone says the code was refused, it has been used or is more than an hour old: ask the operator for a new one. If it says it could not reach the server, try again; if the retry is refused, the first attempt may have reached the server after all, so ask the operator to revoke the extra device on the Devices page and make a new code.

## 4. Check uploads

The phone uploads when the app opens, when it comes back to the front and after every recording, whenever it is online. Every language it joined uploads, not only the one chosen in Settings. Home, Volunteers and settings, Uploads shows each recording of the chosen language:

- **uploaded:** the server holds it;
- **waiting:** it will go next time the phone is online; Upload now tries straight away;
- **stays on this phone:** its speaker agreed to the phrasebook only, so it never uploads;
- **refused:** the server would not take it, with the reason. Tell the operator.

## Moving, losing or retiring a phone

- **Leaving:** Volunteers and settings, Settings, Server, Leave. The phone stops uploading the chosen language's recordings and the server forgets that access. Recordings stay on the phone.
- **Rejoining the same phone:** ask the operator for a rejoin code for that device (dashboard, Devices). An ordinary join code makes the phone a new device, and the server then refuses its earlier speakers. The same applies when Settings says the server revoked this phone's access after the operator restored a backup: ask for a rejoin code.
- **A lost phone:** each language it joined is a separate device, so the operator of each server it joined revokes that device on the dashboard at once. What it uploaded stays on those servers; what it had not uploaded is lost with it.
- **Withdrawals:** a speaker who withdraws is withdrawn on the phone (Speakers), or by the privacy officer on the dashboard. A withdrawal on the phone reaches the server next time the phone is online. One by the privacy officer reaches the phone the next time it sends something for that speaker, such as a new recording. A phrasebook-only speaker was never uploaded, so they are withdrawn on the phone.
