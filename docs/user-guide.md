# User guide

For organisers, volunteers and speakers using the app. It goes task by task. To install the app and join a phone to a server, see [Installing the app and joining a server](install.md) first.

The pictures show the Karenni language. Every speaker number and recording in them is made up.

- [Home](#home)
- [Find a phrase in the Phrasebook](#find-a-phrase-in-the-phrasebook)
- [Point at a picture](#point-at-a-picture)
- [Register a new speaker](#register-a-new-speaker)
- [Record](#record)
- [Check other people's recordings](#check-other-peoples-recordings)
- [Speakers and withdrawal](#speakers-and-withdrawal)
- [Settings](#settings)
- [Add a language](#add-a-language)
- [Uploads](#uploads)
- [Export](#export)

## Home

<img src="images/home.png" alt="Home screen with four large buttons and Volunteers and settings below them" width="300">

Home has a large button for each task a speaker does. The name at the top is the language.

- **Phrasebook:** find a phrase and play it.
- **Point:** show a picture when words fail. It appears only when the language has pictures.
- **Record:** record a speaker.
- **Check:** listen to other people's recordings and mark them.

Below them, once this language has joined a server, a line says whether its recordings have reached it: **All sent**, how many are waiting to upload, how many the server refused, or that the server stopped this phone uploading. It counts only recordings that may upload, so the recordings of phrasebook-only speakers, which stay on this phone, are not in it, and neither are withdrawals: **All sent** does not mean a withdrawal has reached the server. Tap it to open [Uploads](#uploads). A language that has not joined a server shows nothing there.

**Volunteers and settings**, at the bottom, opens the volunteers' tools:

- **Speakers:** register speakers, and withdraw them.
- **Export:** make a zip for the community's data keeper (the data steward on the server's dashboard).
- **Uploads:** see what the server has.
- **Settings:** language, script, country, server and speech model.

They are kept off home only so that home stays simple. Nothing is locked: the app has no accounts or codes, and anyone holding the phone can open them.

The back arrow at the top left of every screen returns you to the screen before it.

## Find a phrase in the Phrasebook

<img src="images/phrasebook.png" alt="Phrasebook list, with play buttons next to two phrases" width="300"> <img src="images/phrasebook-search.png" alt="Phrasebook searched for doctor" width="300">

The Phrasebook lists phrases in English, with the text in the language underneath once the community has written it. Until then it says "No text yet".

1. Tap a topic, such as Greetings or Health, to see only those phrases. Tap All to see every phrase again.
2. Or type in Search. Words can come in any order. "doctor" finds every phrase about a doctor. You can also search the text in the language.
3. Tap the play button to hear a speaker say the phrase.

A phrase with no recording shows a crossed-out speaker. A small number on the play button means several people recorded it. Tap the phrase to hear each one, as people say things differently.

Only recordings from speakers who agreed to the phrasebook are played here.

## Point at a picture

<img src="images/point.png" alt="Point screen with photos grouped by topic" width="300"> <img src="images/point-picture.png" alt="One photo shown large with its name" width="300">

Point is for when words fail. It shows photos of everyday things, such as food, clothes, medicine, a bus or money.

1. Find the thing by topic or by Search, as in the Phrasebook.
2. Tap the photo. It fills the screen with its name in English and in the language.
3. Show the screen to the other person. Tap play, if there is a recording, to say it out loud.

## Register a new speaker

Nobody can be recorded until they are registered. Registering records what the speaker agreed to. It never records their name.

Consent is taken on the phone. The app shows the consent explanation, and plays it in the speaker's language where it has a recording. The community agrees the explanation; templates are in [rlp-docs](https://github.com/Antala/rlp-docs).

If the screen says **Placeholder explanation: not for real use**, the community has not yet agreed the explanation, and Save stays grey: registration is off until they do. A debug build still lets you save, for testing only; do not register real speakers on it.

<img src="images/register-speaker.png" alt="Registering a speaker: the placeholder warning, the speaker number, the language and the consent explanation" width="300"> <img src="images/speaker-number.png" alt="The new speaker number, with a picture and colour to choose" width="300">

1. Open **Volunteers and settings**, then **Speakers**, and tap **New speaker**. You can also tap New speaker when Record or Check asks who is speaking. A speaker registered from Check who agrees only to the phrasebook is saved, but cannot check, so Check asks again who is checking.
2. The app makes a new speaker number, such as `spk-960509`. It is random and says nothing about the person.
3. Under "Which language do they speak?", tap the speaker's language. Choose Other or Not sure if none fits.
4. Under "Play or read this to the speaker", tap play to play the explanation, or read it to them. Answer their questions.
5. Under "Their recordings may be:", ask about each use in turn, and tick only what the speaker agrees to. Tick at least one.
   - **Played to others in the phrasebook.**
   - **Used to train speech and translation tools.**
   - **Shared outside the project.**
6. Under "Spoken confirmation", tap the red microphone, let the speaker say they agree, and tap stop. Tap play to listen back, or the red button to try again.
7. Tap **Save**.

Save stays grey until a choice is ticked and the spoken confirmation is recorded.

The app then shows the speaker number large, with a picture on a coloured circle beside it. The speaker keeps the number, for example by taking a photo of the screen: they need it to withdraw later.

The picture helps the speaker find their number when several people share the phone. Let them tap a colour, then a picture. Pictures that another speaker on this phone already has in that colour are not shown. If they do not choose, they keep the one shown. Tap **Done** when they have their number and picture.

A speaker who agreed only to the phrasebook stays on this phone. Their recordings are never uploaded or exported, and they cannot check other people's recordings. If they withdraw, an export carries their number as withdrawn.

## Record

### Choose the speaker

<img src="images/record-choose-speaker.png" alt="Record asks who is speaking, listing speaker numbers" width="300"> <img src="images/record-modes.png" alt="The four kinds of recording, with progress and badges" width="300">

1. Open **Record**.
2. Tap the speaker's number, with their picture beside it. If they are new, tap **New speaker** and register them first.
3. Choose what they will record: **Say a phrase**, **Read aloud**, **Translate** or **Free speech**.

The top shows how many of the phrases and pictures this speaker has recorded. A badge lights up at 10, 25, 50, 100, 250 and 500, and when they have recorded everything. Reaching one while saying phrases shows a short celebration. The app never compares speakers.

To change speaker, tap the speaker number at the top right.

While you keep recording, Record remembers the speaker chosen and starts with them chosen next time. Tap their number at the top right if someone else is speaking. Record forgets them, and asks again, when the app has been out of sight for 30 minutes or more, when it starts afresh or you switch language, and when the speaker withdraws. The app keeps no time or date to do this.

Every recording works the same way:

- Check the speaker's picture and number above the microphone. If someone else is speaking, tap them to choose who is.
- Tap the red microphone to start. A bar shows how much time is left. A recording can be up to 30 seconds.
- Tap stop when they finish.
- Tap play to listen back. Tap the red button to record again.
- If you can, type what they said in the language, or tap **Transcribe** if a speech model is installed. This is optional, and must be done before you save.
- Tap **Save**. Text cannot be added after saving.

### Say a phrase

TODO: retake the recording screenshots on the Simulator, as they do not yet show Back to list or the speaker above the microphone.

<img src="images/record-phrase-list.png" alt="List of English phrases to say" width="300"> <img src="images/record-phrase-recording.png" alt="Recording a phrase, with the time left" width="300"> <img src="images/record-phrase-recorded.png" alt="A recorded phrase ready to save" width="300">

The speaker sees an English phrase and says it in their language.

1. Find the phrase by topic or Search, and tap it.
2. Record, type what they said if you can, and save, as above.
3. The next phrase opens by itself, ready to record. It is the next one in the list that this speaker has not recorded, keeping the topic and Search you chose, and after the last it goes back to the top. When every phrase in the list is recorded, the list comes back.

To stop, tap **Back to list**, or the back arrow at the top. Nothing is saved unless you tapped Save.

A green tick in the list marks a phrase this speaker has already recorded.

If a speech model is installed (see [Speech model](#speech-model)), a **Transcribe** button fills the text box with a draft. The draft is often wrong, so correct it before you save.

### Read aloud

<img src="images/record-read-aloud.png" alt="Read aloud with nothing to read yet" width="300">

The speaker reads text in the language out loud. The list holds the phrasebook's text in the chosen script, and confirmed text typed for speakers who agreed to the phrasebook. Tap a text to record it.

Until the community writes text in the language, the list is empty and says "Nothing to read in Kayah Li yet", as here.

### Translate

<img src="images/record-translate-sentence.png" alt="Typing an English sentence to translate" width="300">

Use this for something that is not in the phrasebook.

1. Type the English sentence.
2. Tap **Next**.
3. The speaker says it in their language. Record, type what they said if you can, and save.

### Free speech

<img src="images/record-free-speech.png" alt="A free speech recording ready to save" width="300">

The speaker talks about anything they like. Record, type what they said if you can, and save.

## Check other people's recordings

<img src="images/check-recording.png" alt="Checking a recording with Good and Bad buttons" width="300">

A speaker who agreed to training or sharing listens to recordings made by other people, and says whether they are good. Speakers who agreed only to the phrasebook are not listed, because their checks would never leave the phone.

1. Open **Check** and tap the number of the person checking.
2. Listen. Each recording plays as soon as it appears. Tap play to hear it again, or stop to cut it short.
3. If the text is wrong or missing, type the correct text. This is optional.
4. Tap **Good** or **Bad**. The next recording appears.

Check remembers the last person who checked in each language, even after the app restarts, and starts with them chosen. To change who is checking, tap their number at the top right. Someone who has withdrawn, or who can no longer check, is forgotten, and Check asks again.

The number beside the clipboard icon, below the checker's number, shows how many recordings are left. Nobody checks their own recordings. Only recordings from speakers who agreed to training appear here.

## Speakers and withdrawal

<img src="images/speakers.png" alt="List of speakers with their choices shown as icons" width="300">

**Speakers**, under **Volunteers and settings**, lists every speaker by number and picture, with their language and the day they registered. To change a speaker's picture, tap it, then choose a colour and a picture and tap **Done**. A withdrawn speaker has no picture. The three icons are the three choices: phrasebook, training, and shared outside the project. A faint icon means they did not agree to it.

### Withdraw a speaker

A speaker can withdraw at any time, without giving a reason.

<img src="images/withdraw-confirm.png" alt="Confirming a speaker's withdrawal" width="300"> <img src="images/speakers-withdrawn.png" alt="The speaker now shows as withdrawn" width="300">

1. Open **Volunteers and settings**, then **Speakers**.
2. Tap the person icon with a minus at the end of the speaker's row, check the number is right, and tap **Withdraw**.
3. Or, if the speaker gives you their number, tap the same icon at the top right, type the six characters after `spk-`, and tap **Next**. Check the number is right, and tap **Withdraw**.

This cannot be undone. On this phone it deletes their recordings, their spoken consent, their picture, and every check they made or that was made of their recordings. If this language has joined a server, the withdrawal is sent the next time the phone is online, and that server deletes them too.

The withdrawn speaker stays in the list as "Withdrawn", so their number is never used again.

## Settings

<img src="images/settings.png" alt="Settings with script, country, server and speech model" width="300">

Open **Settings** from **Volunteers and settings** on home.

### Script and country

- **Script:** the writing system for text in the language. For Karenni it is Kayah Li, Latin or Myanmar.
- **Country:** where you are. Some phrases only make sense in one country, so they appear only when that country is chosen.
- **Language:** the language in use. With more than one installed, choose it here. **Add a language** installs another, as [Add a language](#add-a-language) explains. **Download language updates on mobile data** lets new versions of a language download on mobile data too; it is off at first.

### Where the explanation came from

Registering a speaker shows, under the consent explanation, the full address the language came from, such as "From https://rlp.example/v1/pack/pack.json". It should be the community's own server or the address its organiser gave you.

### Join a server

A phone that has not joined a server uploads nothing. Everything stays on the phone until it is exported. [Installing the app](install.md#2-join-the-server) explains where the code comes from.

<img src="images/server-paste-code.png" alt="Pasting the join code" width="300"> <img src="images/server-confirm.png" alt="The phone asks whether to join the server" width="300"> <img src="images/settings-joined.png" alt="Settings shows the phone has joined" width="300">

1. In **Settings**, under Server, tap **Scan code** and point the camera at the QR code on the dashboard. Or tap **Paste code**, paste the text under the QR code, and tap **Join**.
2. The phone asks "Join *server*?" and shows the server's name. **Join only if it is the server of the data holder the consent explanation names.** Otherwise tap Cancel.
3. Tap **Join**. Settings now says "Joined" and the server's name.

A server that collects another language is not joined: the phone names that language and the one chosen in Settings. Add that server's language from Add a language with the same code instead.

A join is for the language chosen in Settings. On a phone with more than one language, each language joins a server separately, and leaving or being revoked under one leaves the others as they were.

These pictures come from a test server running on the same computer, which is why the name is "localhost". A real server has its own name.

If the phone says the code was refused, the code has been used or is more than an hour old. Ask for a new one.

### Leave a server

<img src="images/server-leave.png" alt="The phone asks whether to leave the server" width="300">

1. In **Settings**, tap **Leave**.
2. Tap **Leave** again to confirm.

The phone stops uploading this language's recordings. Recordings stay on the phone. To join again as the same phone, ask the operator for a **rejoin code**. A new join code would make it a new phone, and the server would then refuse the speakers it already uploaded.

If Settings says the server revoked this phone's access, the operator has stopped it uploading. Ask them for a rejoin code.

### Speech model

<img src="images/settings-speech-model.png" alt="Speech recognition with Download and Import files" width="300">

A speech model lets the app suggest the text of a recording. It is optional and large, about 350 MB. Settings says which language it was trained on. For Karenni it knows Western Kayah only, so its drafts for other languages are rough.

- **Download:** tap Download on Wi-Fi. If it stops, tap Download again and it carries on. **Remove partial download** throws away an unfinished download.
- **Import files:** where the internet is slow, download the two files named on the card once on a computer, copy them to the phone, then tap Import files and choose both.
- **Remove:** deletes an installed model to free space.

The app checks every file before installing it, and deletes one that does not match.

**Licences** lists the licences for the app, its font and its photos.

## Add a language

TODO: a screenshot of Add a language, taken on the Simulator as the others are.

The app opens to **Add a language** when it has none, and **Volunteers and settings**, Settings, Language, **Add a language** adds another.

- **Scan code:** point the camera at a server's join code. The phone installs that server's language and then asks to join the server.
- **Paste:** paste a language link or the text under a join code, then tap **Add**.

The phone checks every file it downloads, and keeps nothing of a language that does not arrive whole. Once added, the language opens.

A language on the phone that still opens is not replaced. If its copy is damaged, adding it again from the address it came from replaces it, as long as the phone can still read that address. A damaged copy can also be replaced from the server the language has joined, by its join code or its language link, after the phone asks first. Any other address is refused. Its recordings stay on the phone.

When the community changes a language, the phone gets the new version by itself, only from the address the language came from. It downloads it when the app starts with the phone on Wi-Fi without a data limit, or on any network if you allow mobile data, and puts it in place the next time the app starts, saying, for example, "Karenni was updated to version 2026-12-20". Recordings are kept, even of a phrase the new version leaves out, and each speaker keeps the consent explanation they heard.

On mobile data, in Low Data Mode, or on a hotspot or Wi-Fi the phone knows to have a data limit, the phone waits for Wi-Fi without a data limit before downloading a new version. To download on mobile data too, turn on **Download language updates on mobile data** in Settings, Language. Adding a language and downloading a speech model work on any network.

## Uploads

<img src="images/uploads-not-joined.png" alt="Uploads before joining, with recordings waiting" width="300"> <img src="images/uploads.png" alt="Uploads after joining, with recordings uploaded" width="300">

**Uploads**, under **Volunteers and settings** or from the upload status on home, shows what the server holds of each recording, with the speaker's number and picture. The first picture is before the phone joined a server. The second is after.

- **Waiting:** it will be sent next time the phone is online and joined.
- **Uploaded:** the server has it.
- **Refused:** the server would not take it. The reason is shown under the recording. Tell the server's operator.
- **Stays on this phone:** its speaker agreed to the phrasebook only, so it is never uploaded.

The phone uploads by itself when the app opens, when you come back to it, and after every recording. It does this for every language it has joined, not only the one chosen in Settings. This screen shows the chosen language, and **Upload now** tries it straight away.

If Uploads says another language's recordings cannot be read, nothing of that language is uploading, withdrawals included. If the app opens saying a language cannot be opened, nothing has been changed or deleted, and you can open another language instead. In either case keep the app installed and ask the data holder the consent explanation names for help.

## Export

<img src="images/export.png" alt="Export screen with the number of recordings and speakers" width="300">

An export is a zip file of the recordings on this phone whose speakers allowed training or sharing, for the community's data keeper.

1. Open **Volunteers and settings**, then **Export**. It shows how many recordings and speakers the zip will hold.
2. Tap **Export zip**.
3. Choose where to send it, such as Save to Files.

**Give the zip only to the community's data keeper.** It holds every speaker who allowed training or sharing and has not withdrawn, and the number of every speaker who has withdrawn, so the data keeper can remove them. The recordings of phrasebook-only speakers stay on the phone.

The app deletes its copy of the zip as soon as you close the share screen. A saved copy is not deleted by the app. When a speaker withdraws, the data keeper removes them from every export they hold.
