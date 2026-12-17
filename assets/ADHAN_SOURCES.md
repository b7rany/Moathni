# Adhan audio attribution

The Android build downloads and transcodes the two redistributable recordings below into MP3 files under `assets/`, then copies them into Android `res/raw` for scheduled notification playback. Keep this file with the application source and release materials.

## Makkah – Great Mosque of Mecca (21 January 2013)
- App asset: `adhan_makkah.mp3`
- Creator: Seyfula Islam
- Source: https://commons.wikimedia.org/wiki/File:Adhan,_Great_Mosque_of_Mecca_-_Jan_21,_2013.webm
- License: CC BY 3.0 – https://creativecommons.org/licenses/by/3.0/
- Required credit: “Adhan, Great Mosque of Mecca” by Seyfula Islam, CC BY 3.0.
- Modifications: Extracted audio from the source WebM and transcoded to mono MP3 at 96 kbps for Android.

## General adhan – CC0
- App asset: `adhan_general.mp3`
- Creator: Adam-synagda
- Source: https://commons.wikimedia.org/wiki/File:Beautiful_adhan.ogg
- License: CC0 1.0 – https://creativecommons.org/publicdomain/zero/1.0/
- Attribution is not required by CC0; credit is retained here for provenance.
- Modifications: Transcoded from Ogg Vorbis to mono MP3 at 80 kbps for Android.

## Madinah – Prophet’s Mosque
Masmaa lists “Fajr Adhan – Prophet’s Mosque” as CC BY Masmaa and requests credit to Hiba Shihab:
https://www.masmaa.org/en/audio/fajr-adhan-prophets-mosque
This recording is not bundled yet because the downloadable source file could not be reliably retrieved for the Android build. Do not display it as a selectable option until its audio file is included and verified.

## Yemen
No Yemeni recording is bundled until the recording's identity/source and redistribution permission are verified. Public availability for listening or download alone is not sufficient permission to redistribute it inside the app.


## Doha, Qatar – five prayer-time recordings
- App assets: `adhan_doha_fajr.mp3`, `adhan_doha_dhuhr.mp3`, `adhan_doha_asr.mp3`, `adhan_doha_maghrib.mp3`, `adhan_doha_isha.mp3`
- Source collection: https://archive.org/details/adhan.recordings.from.doha.qatar
- Uploader/collection: Doha, Qatar; recordings dated 2013–2014.
- Mark shown on the collection page: Public Domain Mark 1.0 – https://creativecommons.org/publicdomain/mark/1.0/
- The five MP3 source filenames are listed on the collection download page. The build transcodes them to mono MP3 at 80 kbps.
- Note: Public Domain Mark indicates that the work is believed to be free of known copyright restrictions; preserve the source and mark information.

## Additional CC0 recordings
- App asset: `adhan_muslim_call.mp3`
- Creator: Aishatu98.
- Source: https://commons.wikimedia.org/wiki/File:Muslim_calling_to_prayer.ogg
- License: CC0 1.0 – https://creativecommons.org/publicdomain/zero/1.0/
- Modifications: Transcoded from Ogg Vorbis to mono MP3 at 80 kbps.

- App asset: `adhan_short.mp3`
- Creator: Aishatu98.
- Source: https://commons.wikimedia.org/wiki/File:Adhan.ogg
- License: CC0 1.0 – https://creativecommons.org/publicdomain/zero/1.0/
- Modifications: Transcoded from Ogg Vorbis to mono MP3 at 80 kbps.
