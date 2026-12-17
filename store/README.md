# Store assets

Everything the App Store and Google Play ask for besides the build itself.

```
icon/              the app icon: mark.svg is the drawing, icon.svg and foreground.svg frame it
play/              Play's 512 px icon and 1024×500 feature graphic
screenshots/
  iphone-6.9/      1320×2868, App Store iPhone 6.9"
  ipad-13/         2064×2752, App Store iPad 13"
  play-phone/      1320×2640, Google Play phone
listing.md         names, descriptions, keywords and the privacy answers
```

The screenshots come from the iOS Simulator (iPhone 17 Pro Max, iPad Pro 13-inch) with the status bar set to 9:41 and a full battery, and show only made-up speakers. Play allows at most a 2:1 ratio, so its phone set is the iPhone set with the status bar cut off.

Retake them whenever a screen they show changes:

```bash
xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100
xcrun simctl io booted screenshot store/screenshots/iphone-6.9/01-home.png
magick store/screenshots/iphone-6.9/01-home.png -crop 1320x2640+0+200 +repage -alpha off PNG24:store/screenshots/play-phone/01-home.png
```

Both stores reject a screenshot with an alpha channel: write them with `-alpha off PNG24:`.

## App Review notes

The app opens with no language and asks for one, so each submission's review notes give a language link for the reviewer to paste on Add a language. TODO(community): the Karenni pack's lasting address, once chosen (see `packs/karenni/README.md`).

Language packs are data only: JSON, pictures, audio and TrueType fonts, each checked against the size and SHA-256 the pack lists. They carry no code.
