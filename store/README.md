# Store assets

Everything the App Store and Google Play ask for besides the build itself.

```
icon/              the app icon: mark.svg is the drawing, icon.svg and foreground.svg frame it
app-store/         the App Store header image: header.svg is the drawing, header.png its 3840×1646 render
play/              Play's 512 px icon and 1024×500 feature graphic
screenshots/
  iphone-6.9/      1320×2868, App Store iPhone 6.9"
  ipad-13/         2064×2752, App Store iPad 13"
  play-phone/      1440×2560, Google Play phone
listing.md         names, descriptions, keywords and the privacy answers
```

The screenshots are taken on a debug build with a made-up pack, such as rlp-docs' starter pack renamed "My language", served from `localhost`, with its consent explanation given made-up text and generated audio and not marked as a placeholder, so that no real language, community, place or person appears. Speakers are made up. The Point screen shows no Police or Government photos, which can point at a country: on the iPad it shows the Housing filter rather than All. The App Store sets come from the iOS Simulator (iPhone 17 Pro Max, iPad Pro 13-inch) with the status bar set to 9:41 and a full battery. Play rejects a phone screenshot that is not 9:16 or 16:9, so its phone set comes from the Android emulator with the screen set to 1440×2560 and the status bar in demo mode.

Retake them whenever a screen they show changes. Serve the pack on port 8000 (`python3 -m http.server 8000 --bind 127.0.0.1 -d <pack folder>`) and add it by its link, `http://localhost:8000/pack.json`. For the App Store sets:

```bash
xcrun simctl status_bar booted override --time 9:41 --batteryState charged --batteryLevel 100
xcrun simctl io booted screenshot shot.png
magick shot.png -strip -alpha off PNG24:store/screenshots/iphone-6.9/01-home.png
```

For the Play set:

```bash
adb shell wm size 1440x2560 && adb shell wm density 560
adb reverse tcp:8000 tcp:8000
adb shell settings put global sysui_demo_allowed 1
adb shell am broadcast -a com.android.systemui.demo -e command enter
adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 0941
adb shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false
adb shell am broadcast -a com.android.systemui.demo -e command network -e wifi show -e level 4 -e fully true
adb shell am broadcast -a com.android.systemui.demo -e command network -e mobile hide
adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false
adb exec-out screencap -p > shot.png
magick shot.png -strip -alpha off PNG24:store/screenshots/play-phone/01-home.png
adb shell am broadcast -a com.android.systemui.demo -e command exit
adb shell wm size reset && adb shell wm density reset
```

Both stores reject a screenshot with an alpha channel: write them with `-alpha off PNG24:`.

TODO: retake `01-home.png` in `iphone-6.9/` and `ipad-13/`, which still show the eight-button home.

## App Review notes

The app opens with no language and asks for one, so each submission's review notes give a language link for the reviewer to paste on Add a language. TODO(community): the Karenni pack's lasting address, once chosen (see `packs/karenni/README.md`).

Language packs are data only: JSON, pictures, audio and TrueType fonts, each checked against the size and SHA-256 the pack lists. Nothing in them is run by the app; a font's hinting instructions are run only by the system's font engine, as for any font. App Store Review Guideline 2.5.2 bars downloaded code that "introduces or changes features or functionality", and Google Play's Device and Network Abuse policy bars executable code such as dex, JAR and .so files from outside Play; both were read on 2026-12-17 (https://developer.apple.com/app-store/review/guidelines/, https://support.google.com/googleplay/android-developer/answer/16273414).
