# SubStitcher

Opus chaptered audiobook player, encoder and editor with colored subtitles and fancy fonts. Transcribe to vtt subtitles, search through all Chapters, History, Playlist, Bookmarks, Fonts, Colors, Words, Subs, LUTs. Dictionary word lookup. Basic Video Editing. Mac (dmg or homebrew), Linux (appimage, AUR), Windows (zip)

![](images/audiobook.gif)

### Encoding opus Chaptered Audiobooks
- Encode 12kbps audiobooks which is 5x/8x/10x smaller than 64/96/128kbps
- 32kpbs only use for audio like Quran recitations and it's about 2.5x larger in file size due to vbr and will probably end up average 40kbps
- opus (2012) is a superior audio codec compared to mp3 (1993) or aac (1997) at low bitrates
- max 100 hours and 999 chapters per audiobook
- if exceed limits will offer to automatically split into multiple audiobooks showing the split points
- Title Case chapter titles and regular expression replace
- Repeat 1x (default) or 2x, 3x, 4x, 5x for repeating for language learning chapter repitition which would be a vocab, phrase or sentence
- Remove silence -26dB, -30dB, -34dB, -38dB, -42dB, -46dB, reduces transcribing hallucinations
- Hiss (reduction) preview a random audio to compare
- Batch Trim Audio beginning and end, previews 6 trimmed audios
- Extract chapters with names from audiobooks or use beginning number in chapter name
- Edit Metadata (chapters, author, title) of opus audiobook
- Paste List of text to rename files, two surah lists
- denoise audio with DeepFilterNet3 (36MB for runtime and model).  Old audio with static, hiss, keyboard clicking, fan noise removes all that noise and leaves just the speech. ~22x realtime speed on Mac M1.
- if encounter an offset mp3 error then one or more mp3s are defective.  Fix by re-encoding just that directory with source below.  It'll move originals to source directory and new ones are ready to process
-  `mkdir -p source && for f in *.mp3; do [ -e "source/$f" ] && { echo "skip: source/$f exists" >&2; continue; }; mv -- "$f" source/ && ffmpeg -nostdin -loglevel error -err_detect ignore_err -i "source/$f" -vn -f wav - | lame -V2 --vbr-new --silent - "./$f"; done`
- Previously every mp3 was re-encoded to avoid this situation but it takes more time.  This is such a rare occurence it's best to just deal with the offset errors.  Usually you will see that it stopped Auto-Create Quran Verse by Verse audiobook.  It's usually an offset error due to a corrupt mp3 although the sound is still fine.

![](images/encode.jpg)

### Fonts
- ligatures fonts, missing ligatures, alternates, fonts must be uppercase
- 50+ fonts
- demo fonts
- free (free for commerical use)
- each missing and each alternate font, subs must be converted
- ligature demo fonts, subs need converting only once
- alternates don't work with mixed CJK and Latin text on same subtitle line
- favorites list
- choose own custom folder for own fonts, refresh for added fonts, must restart app though to clear out removed fonts
- custom folder can have subfolders although all fonts will be sorted alphabetically
- 500+ LUTs (color presets) applied to subtitles and existing color palettes, images and videos

![](images/fonts.jpg)

- download 41 demo fonts + two free foreign fonts or search for them to download on font websites
- custom fonts can all be in one directory within various subdirectories, it recursively loads the fonts
- ![customfonts.zip 19 MB](https://github.com/mrfragger/substitcher/raw/main/images/customfonts.zip)
- in font panel set custom folder to this one and all fonts will be loaded
- [177Studio](https://177studio.com) with 18 fonts
- [Letterara Studio](https://letterarastudio.com) with 6 fonts
- [Grezline Studio](https://grezlinestudio.com) with 5 fonts

```bash
│  customfonts
├── alternates
│   ├── Aloevera.ttf (Salamahtype)
│   ├── Bentley Vintage.otf (Grezline)
│   ├── Bisque Veloute demo.otf (Krismagraph)
│   ├── Bremlin.otf (Grezline)
│   ├── Kambegi.ttf (Sealoung)
│   ├── Mount Hills.otf (Ergibi)
│   └── Sorean.otf (Grezline)
├── free foreign
│   ├── IBMPlexSans Japanese Furigana.ttf 15.5MB
│   └── Mengshen-Handwritten Chinese.ttf 19.7MB
├── ligatures177 
│   ├── Creating Families demo.otf
│   ├── Reminder According demo.otf
│   ├── Roommate Surrealism demo.otf
│   ├── Salvador Abstract demo.otf
│   └── Traditional Civilization demo.otf
├── ligaturesVarious123
│   ├── Axaria.ttf (Letterara)
│   ├── Bello Curve.ttf (Letterara)
│   ├── Carevo.ttf (Letterara)
│   ├── Emandline.ttf (Letterara) 
│   ├── Fortunish.ttf (Letterara) 
│   ├── Sophia Melanie.otf (Grezline)
│   └── Zentaro.ttf (Letterara)
├── misc123
│   ├── Chocolate Chips.otf (inermedia)
│   ├── Rebellion Squad.ttf (GraphicSauce)
│   └── Row Vatikano.ttf (authentype Lab)
├── missingligatures177
│   ├── Abstract Settings demo.otf
│   ├── Changing Material demo.otf
│   ├── Coastline Classical demo.otf
│   ├── Creates Presence demo.otf
│   ├── Engaging Realities demo.otf
│   ├── Fantastic Deception One demo.otf
│   ├── Healthcare Resilience demo.otf
│   ├── Historical Conditions demo.otf
│   ├── Material Lettering demo.otf
│   ├── Radical Blending demo.otf
│   └── Titanium Galleries demo.otf
├── mustBeUppercase
│   ├── Caroline Everett.otf (Grezline)
│   ├── Children Interests demo.otf (177)
│   ├── Intricate Narrative demo.otf (177)
│   └── Rocket Raccoon free.otf (Alpaprana)
└── seesawcase
│   ├── Harquil.ttf (Mentor Type)
│   ├── Sidethree.otf (ahweproject)
│   └── Zigzageo.ttf (deFharo)
```

### Glyph Viewer
only 1-9, basic latin and ligatures

![](images/glyphviewer.jpg)

### Transcribe
- Transcribe with 30 second segments to reduce hallucination with whisper.cpp, keeps model in memory for entire chapter
- Repeats vtt to remove repeated words, capitalize pronouns, Islamic terms and honorifics
- Auto-detect language
- Automatically translate to English only from a foreign language if using whisper 2 models but not turbo 3
- Custom Prompt should use language of audio being transcribed.  Use a few punctuation.  Remebers last 4 used prompts plus default.
<details>
<summary>Transcribe for the following languages: </summary>

- Afrikaans, Albanian, Amharic, Arabic, Armenian, Azerbaijani, Basque, Belarusian, Bengali, Bosnian, Bulgarian, Catalan, Cebuano, Chichewa, Chinese, Cantonese (CN), Cantonese (HK), Mandarin (TW), Corsican, Croatian, Czech, Danish, Dutch, English, Esperanto, Estonian, Filipino, Finnish, French, Western Frisian, Galician, Georgian, German, Greek, Gujarati, Haitian Creole, Hausa, Hawaiian, Hebrew, Hindi, Hmong, Hungarian, Icelandic, Igbo, Indonesian, Irish, Italian, Japanese, Javanese, Kannada, Kazakh, Khmer, Kinyarwanda, Korean, Kurdish, Kyrgyz, Lao, Latin, Latvian, Lithuanian, Luxembourgish, Macedonian, Malagasy, Malay, Malayalam, Maltese, Māori, Marathi, Mongolian, Myanmar, Nepali, Norwegian, Odia, Pashto, Persian, Polish, Portuguese, Punjabi, Romanian, Russian, Samoan, Scottish Gaelic, Serbian, Sesotho, Shona, Sindhi, Sinhala, Slovak, Slovenian, Somali, Spanish, Sundanese, Swahili, Swedish, Tajik, Tamil, Tatar, Telugu, Thai, Turkish, Turkmen, Ukrainian, Urdu, Uyghur, Uzbek, Vietnamese, Welsh, Xhosa, Yiddish, Yoruba, Zulu
</details>

![](images/transcribe2.jpg)

### Playback
- set playback speed 0.5x to 2.0x
- chapter title hide/show for anki audiobooks
- copy metadata audiobook author & title file size
- copy chapter list and write to text file

### Subtitles
- vtt subtitles if srt converts automatically to vtt
- set default font, font size, font line spacing
- apply default font, font size, font line spacing
- left/right arrows advanced to prev/next subtitle
- use primary / secondary at same time, i.e. bilingual subs
- remembers lasts chosen primary and/or secondary subs
- copy to clipboard primary or secondary subtitle line (u / U)
- copy to clipboard in memory (font conversion for primary)
- search foreign language subtitles
- blur shadow (uses 2x cpu usage) but dims it a bit
- font size ↑/↓ or Alt⌥+↑/↓ ...use later shortcuts when Font/Colors panel is open
- vtt subs one or two levels deep and it'll find matching vtt subs to the loaded audiobook
- example 1 level Bengali/Quran Arabic - 016-024 Tunaiji Verse by Verse.vtt
- example 2 level Quran Arabic - Tunaiji Verse by Verse Translations_vtt/Bengali/Quran Arabic - 016-024 Tunaiji Verse by Verse.vtt


![](images/japanese.gif)

### Dictionary Lookup Words
- d opens dictionary word overlay
- click on word to open Apple Dictionary on Mac
- or on Windows or Linux copy to clipboard
- filters out tons of common words (and, the, to, from, etc.)
- removes repeated words
- History of looked up words clicked on
- Clear or Copy All history to clipboard

![](images/dictionaryhistory.jpg)

- Pause mode 2s, 3s, 5s, 10s or Dictionary mode (forever)
- CJK (Chinese, Japanese, Korean) and Arabic subtitles
- tokenizes Japanese with tiny segmenter
- Chinese and Korean tokenizes pretty well
- Apple Dictionary has following languages to English available as of February 2026:
- Arabic, Bangla, Cantonese, Simplified Chinese, Traditional Chinese, Croatian, Czech, Danish, Dutch, Finnish, French, German, Greek, Gujarati, Hindi, Hungarian, Indonesian, Italian, Japanese, Kannada, Kazakh, Korean, Malay, Malayalam, Norwegian, Polish, Portuguese, Punjabi, Russian, Slovak, Spanish, Swedish, Tamil, Telugu, Thai, Turkish, Ukranian, Urdu, Vietnamese

![](images/dictionary.jpg)

### Subtitle  Manager
- bilingual subtitles
- audiobookname_vtt sub directory to keep many subs (autoloads)
- automatically changes font size based on length of subtitles
- v Subtitle Manager for bilingual subtitles and loading subs
- x swap top and bottom subtitles
- set font and color for 'active subtitle' which is the bottom one
- set font and color for each one top and bottom 
- converts srt to vtt automatically
- Split Long Lines (like Quran for long ayah) creating filename_split.vtt
- Unsplit verses (combines split lines to one so Quran ayah can be displayed as one)
- splits characters and duration into 1/2 if characters over 160
- splits characters and duration into 1/3 if characters over 240
- splits characters and duration into 1/4 if characters over 320
- splits characters and duration into 1/5 if characters over 400
- splits characters and duration into 1/6 if characters over 480
- create Edit Caption vtt to show fancy fonts with various color palettes
- can do two lines, text wraps so one line can show 5 lines for instance
- first line loads then -> advanced to second line
- Ctrl+c/cmd+c copy image to clipboard and Ctrl+v/cmd+v paste image from clipboard
![](images/bilingualsubs.jpg)

### Sleep Timer
-  set to 15, 30, 45, 60, 90, 120 minutes
- z sleep at chapter end
- sleep at End of Audiobook
- Z cancel sleep timer
- pause or adjusting playback speed also cancels sleep timer
- warning of 300 seconds before closing app
- if paused when setting sleep timer, playback is started
- set to Pause instead of Close app so translating or transcribing continues while you sleep

### Chapters
- search and prevent chapters from players based on chapter title
- shuffle chapters for lectures or vocab learning
- keeps track of which chapters have been shuffled so doesn't repeat
- shows duration of each chapter (ffprobe)
- search through all chapters in entire plays (under Subs panel)

![](images/chapters.jpg)

### History
- 200 max history items
- shows audiobook title with chapter title and time position
- duration of audiobook and days ago
- percent progress of total timeline position
- timeline position of where it'll resume
- press h 1-9 to quickly open history entries
- sorted by most recent
- only shows most recent chapter with a particular audiobook
- youtube streams also show

![](images/history.jpg)

### Playlist
- set up to 10 playlists and switch between them
- search through entire playlist
- p 1-9 to quickly open playlist entries

![](images/playlist.jpg)

### Bookmarks
- shows audiobook title with chapter title and time position
- pin up to 9 bookmarks
- press b 1-9 to quickly open bookmark entries
- mutiple bookmarks from same audiobook grouped together
- sorted by most recently added

### Colors
- 509 color palettes
- choose between coloring words or letters
- 20 and 12 colors per palette
- 24 same (similar) Palettes (font, stroke, shadow)
- 45 three (similar shade) Palettes
- monochromatic, food palettes
- letters work with alternates but not with ligatures
- favorites list, shortcut key R (rang रंग Hindi is color)

![](images/colors.jpg)

### Words
- analyzing vtt subtitles for word frequencies
- top 500 words by frequency
- click top 500 words to search subtitles and paragraphs
- top 8-word, 7-word, 6-word, 5-word, 4-word, 3-word phrases
- click phrases to do exact phrase match in subs and paragraphs
- words are automatically analyzed after 20 to 30 seconds of audiobook loading

### Subs
- search through entire subs and click on results to navigate to time position in audiobook
- search paragraphs too, paragraphs are ~ 8 sentences
- click paragraph to copy to clipboard 
- search through entire playlist chapters of entire playlist
- choose to Search: Subs (Subtitles and Paragraphs) or Chapters (PLaylist Chapters)
- search all chapters for every audiobook in playlist, requires indexing
- press ENTER to search subtitles
- / to start search (focus in search field)
- Ctrl+Backspace or Cmd+Backspace to clear search results
- TAB to focus elsewhere so keyboard shortcuts work

![](images/subs.jpg)

### Slicing / Editing Audio
- make cuts (slices of audio) in subdirectory audiobookname_cuts
- make an audiobook from audiobookname_cuts and transcribe for subs
- first encode video to audiobook then slice on audiobook, avoids keyframe issues for precise timing
- i and o to set in/out point 
- Listen plays 900ms of audio and pauses
- backward, Listen to audio from position
- foward, Listen to audio just before position
- ; Listen, seek to End of Sub
- j and k Listen, backward/forward 1s
- , and . Listen, backward/forward 100ms

### Adhan Clock
- prayer times
- White Days
- auto-detect location or set coordinates
- location is valid for 30 days (cached)
- mute to still see prayer times but not interrupt playback of an audiobook
- disbelievers can disable adhan clock

![](images/adhan.jpg)

### Anki to Opus 
- Anki to opus chaptered audiobook (4x repeat vocab, show 2x front, 2x back subs)
- if over 999 notes (rows with audio) then automatically creates multiple audiobooks part 1, part 2, part 3, etcetera
- choose a csv with some columns for front, back and have your audio files listed in a column so don't necessarily need an anki apkg file
- Arabic, Bengali, Chinese, Czech, Danish, Dutch, English, Filipino, French, German, Greek, Hebrew, Hindi, Hungarian, Indonesian, Italian, Japanese, Korean, Marathi, Norwegian, Pashto, Persian, Polish, Portuguese, Punjabi, Romanian, Russian, Spanish, Swedish, Tamil, Telugu, Thai, Turkish, Urdu, Vietnamese
- Nearly 1,000 anki to opus audiobooks on telegram channel https://t.me/Anki2Opus if too lazy to make your own

![](images/ankitoopus1.jpg)

![](images/ankitoopus2.jpg)

sample anki to opus audiobook from here [124MiB](https://ankiweb.net/shared/info/696438310)\
down to 13MiB with 4x repeating audio 1h 57m\
![Spanish - 599 Verb Conjugations by Frequency.zip](https://github.com/mrfragger/substitcher/raw/main/images/Spanish_-_599_Verb_Conjugations_by_Frequency.zip)\
try Pause mode 2s, Hide Chapter Title, Shuffle 

### Youtube
- stream playlists too but must select each item, no skip to next playlist item
- download video or audio and playlists with option to resume includes soundcloud and spreaker
- displays subs automatically if avaiable based on default language which can be set
- set to any language using youtube's auto-translate feature
- using auto-translate requires visiting youtube.com on firefox and leaving it there so it can find the cookie
- dual subs for auto-translated into any language and original language, use ytfixed.vtt ones
- still can choose orig (original file if which doesn't require a firefox cookie)
- choose audio streams in any languages available
- choose any subtitle languages and auto-translate to any language

![](images/youtubedualsubs.jpg)

<details>
<summary>list of languages</summary>

-  English, Afrikaans, Albanian (Shqip), Amharic (አማርኛ), Arabic (العربية), Armenian (Հայերեն), Azerbaijani (Azərbaycan), Belarusian (Беларуская), Bengali (বাংলা), Bhojpuri (भोजपुरी), Bosnian (Bosanski), Bulgarian (Български), Burmese (မြန်မာ), Catalan (Català), Chinese - Simplified (简体), Chinese - Traditional (繁體), Chinese - Cantonese (粵語), Croatian (Hrvatski), Czech (Čeština), Danish (Dansk), Dutch (Nederlands), Estonian (Eesti), Filipino (Tagalog), Finnish (Suomi), French (Français), Georgian (ქართული), German (Deutsch), Greek (Ελληνικά), Gujarati (ગુજરાતી), Hausa (هَرْشٜىٰن هَوْسَا), Hebrew (עברית), Hebrew (עברית), Hindi (हिन्दी), Hungarian (Magyar), Icelandic (Íslenska), Indonesian (Bahasa Indonesia), Italian (Italiano), Japanese (日本語), Javanese (Basa Jawa), Kannada (ಕನ್ನಡ), Kazakh (Қазақ тілі), Korean (한국어), Kyrgyz (Кыргызча), Lao (ລາວ), Latvian (Latviešu), Lithuanian (Lietuvių), Macedonian (Македонски), Malay (Bahasa Melayu), Malayalam (മലയാളം), Maltese (Malti), Marathi (मराठी), Mongolian (Монгол), Nepali (नेपाली), Norwegian (Norsk bokmål), Persian (فارسی), Polish (Polski), Portuguese (Português), Portuguese - Brazil (Português Brasil), Portuguese - Portugal (Português Portugal), Punjabi (ਪੰਜਾਬੀ), Romanian (Română), Russian (Русский), Serbian (Српски), Slovak (Slovenčina), Slovenian (Slovenščina), Spanish (Español), Swahili (Kiswahili), Swedish (Svenska), Tajik (Тоҷикӣ), Tamil (தமிழ்), Telugu (తెలుగు), Thai (ไทย), Turkish (Türkçe), Turkmen (Türkmençe), Ukrainian (Українська), Urdu (اردو), Uyghur (ئۇيغۇرچە), Uzbek (Oʻzbekcha), Vietnamese (Tiếng Việt)
</details>

### Video Editing
- basic video editing to make multiple cuts and combine cuts
- cuts in Substitcher use hardware accelerated cuts which take longer but are precise cuts
- cuts are huge in file size but combine all cuts encodes to x264 or x265 which are cpu encoded and small in file size
- LosslessCut works great but can't make accurate cuts
- blur up to two regions, only for cuts
- batch encode videos, choose parameters first
- even though ffmpeg is bundled with SubStitcher it is limited to audio only pretty much due to licensing restrictions since x264 and x265 are GPL so if wish to use Video Editing must install the full ffmpeg
- flutter limitations with media_kit don't allow filters to be applied in realtime unlike mpv lua scripts.  So can't have audio filtering nor LUTs showing on video
- HOME seek to start of media, END seek to end of media

![](images/videoediting.jpg)

### Motion-Tracking Blur (MacOS only)
- motion-tracking blur as well as invert mode which blurs out everything except motion-tracked object
- motion-tracking has to encode cut once, run motion-tracking for object on cut, then encode cut again, so be patient
- considering motion-tracking blur on Windows (Linux not possible)

![](images/motiontrackblur.gif)

### LUTs
- 500+ LUTS (lookup tables which are color presets for images/videos)
- all free and can be applied to video cuts
- Lut Picker showing original set in point frame with 5 LUTs previewed at a time
- choose category/author for quick navigation
- favorites list
- 200MB cache limit and clears on app close
- Preview all 500+ LUTS quickly use html thumbnail gallery
- ![SubStitcherLUTGallery.zip 5.4MB](https://github.com/mrfragger/substitcher/raw/main/images/SubStitcherLUTGallery.zip)

![](images/lutspicker.jpg)

### Quran index
- use with Quran Verse by Verse opus audiobooks to navigate to chapter, verse
- search topics and subtopics as well as Quran Verse by Verse vtt subtitles of whichever translation is loaded.  Each of the 15 Quran audiobooks have 81 translations available.
- subs are in 80+ languages translations and can be used with English index or any other language, just set vtt subs language once and it'll remember it
- or just search for topics with physical Quran
- topic index mostly from Hilali and Muhsin Khan Quran English translation
- manually type in surah and ayah or range like 38:36-40 or paste in
- (70:24-5) converts to 70:24-25 as well as 38:36-4 converts to 38:36-40
- Juz, Hizb (1/2 a Juz), Rub (1/4 a Hizb) added to English Quran index only
- Surah List usually has the verses in its respective language otherwise the English transliteration
- these are the vtt subs languages from https://quranenc.com :
- A_English_Saheeh, Afar,  Albanian, Amharic, Arabic, Asante, Assamese, Azerbaijani, Belarusian, Bengali, Bosnian, Bulgarian, Cebuano, Chichewa, Chinese, Croatian, Dari Persian, Dagbani, Dutch, English (Hilali Khan), Fula, French, German, Greek, Gujarati, Hausa, Hebrew, Hindi, Indonesian, Iranun, Italian, Japanese, Kannada, Kazakh, Khmer, Kinyarwanda, Kirundi, Korean, Kurdish, Kurmanji, Kyrgyz, Lingala, Lithuanian, Luganda, Luhya, Macedonian, Maguindanaon, Malayalam, Malagasy, Malay, Marathi, Moore, Nepali, Nko, Oromo, Pashto, Persian, Portuguese, Punjabi, Romanian, Russian, Serbian, Sinhalese, Somali, Spanish, Spanish Latin, Swahili, Swedish, Tagalog, Tajik, Tamil, Telugu, Thai, Turkish, Ukranian, Urdu, Uyghur, Uzbek, Vietnamese, Yao, Yoruba

![](images/quranindex.jpg)

### Tafsir (Quran Commentary)
- Mokhtasar (Mukhtasar) tafsir is an simplified commentary that was done around 2015 following the methodology of Ahl-us-Sunnah wal-Jamaa`ah and is available in the following languages:
- Akan, Afar, Albanian, Amharic, Arabic, Assamese, Azerbaijani, Bengali, Bosnian, Chinese, English, French, Fulani, German, Hausa, Hindi, Indonesian, Italian, Japanese, Khmer, Korean, Kurdish, Kyrgyz, Malagasy, Malayalam, Nepali, Oromo, Pashto, Persian, Portuguese, Russian, Serbian, Sinhalese, Spanish, Swahili, Tagalog, Tajik, Tamil, Telugu, Thai, Turkish, Urdu, Uyghur, Uzbek, Vietnamese
- all are from https://quranenc.com except Afar, Akan, Amharic, English, German, Hausa, Korean (1, 36-114), Malagasy, Nepali, Oromo, Portuguese, Russian, Swahili, Tajik, Urdu are from https://mokhtasr.com/en
- English Quran translations Hilali-Khan, Rowwad and Abdullah Hasan Yaqoub all from quranenc.com
- clicking on a verse reference places it into the search input field
- search tafsir text

![](images/tafsir.jpg)

### Hadith 
- from https://hadeethenc.com and takes up 203 MB but worth it for all the following languages:
- Albanian, Amharic, Arabic, Assamese, Bangla, Bosnian, Burmese, Chinese, Dutch, English, Filipino, French, Georgian, German, Gujarati, Hausa, Hindi, Hungarian, Indonesian, Italian, Japanese, Kannada, Khmer, Kurdish, Macedonian, Malagasy, Malayalam, Marathi, Mossi, Pashto, Persian, PersianAfghan, Portuguese, Punjabi, Romanian, Russian, Serbian, Sinhala, Spanish, Swahili, Swedish, Tamil, Telugu, Thai, Turkish, Ukrainian, Urdu, Uyghur, Vietnamese

### Quiz (deduction)
- Who Am I? Trial/Event, Key Element, Outcome from https://github.com/sudosar/quraniq-source
- once solved Quran verse is revealed, choose your language to show verse in official translation of verse in that language either in vtt or tafsir
- translated in 132 languages using https://tools.newzone.top/en/json-translate 
- (translate selected fields only) `[title,intro,clues[*],label,options[*],answer]`
- Acehnese, Afar, Afrikaans, Albanian, Amharic, Arabic, Armenian, Assamese, Aymara, Azerbaijani, Bashkir, Basque, Belarusian, Bengali, Bhojpuri, Bosnian, Breton, Bulgarian, Burmese, Cantonese, Catalan, Cebuano, Chinese_Simplified, Chinese_Traditional, Croatian, Czech, Danish, Dari, Dhivehi, Dutch, English, Esperanto, Estonian, Filipino_Tagalog, Finnish, Fulani, French, Galician, Georgian, German, Greek, Guarani, Gujarati, Haitian_Creole, Hausa, Hebrew, Hindi, Hungarian, Icelandic, Igbo, Indonesian, Irish, Italian, Japanese, Javanese, Kannada, Kapampangan, Kazakh, Khmer, Kinyarwanda, Konkani, Korean, Kurdish_Kurmanji, Kurdish_Sorani, Kyrgyz, Lao, Latin, Latvian, Lingala, Lithuanian, Lombard, Luganda, Luxembourgish, Macedonian, Maithili, Malagasy, Malay, Malayalam, Maltese, Maori, Marathi, Mongolian, Nepali, Norwegian, Occitan, Odia_Oriya, Oromo, Pangasinan, Pashto, Persian, Polish, Portuguese_Brazil, Portuguese_Portugal, Punjabi, Quechua, Romanian, Rundi_Kirundi, Russian, Sanskrit, Serbian, Shona, Sicilian, Sinhala, Slovak, Slovenian, Somali, Southern_Sotho, Spanish, Sundanese, Swahili, Swedish, Tajik, Tamil, Tatar, Telugu, Thai, Tsonga, Tswana, Turkish, Turkmen, Twi, Ukrainian, Urdu, Uyghur, Uzbek, Vietnamese, Welsh, Wolof, Xhosa, Yiddish, Yoruba, Zulu

### Related (same source as Quiz)
- Match each term to four categories, once complete reveals verse
- Tap words to verse order
- reveal Arabic word in ayah

### Alif
- learn Arabic alphabet with a study mode 
- guess mode (Start Quiz) shows 16 random letters to choose from

### Edit Captions vtt subs on images
- copy to clipboard or save to file as avif, jpg, png
- paste ctrl+v, cmd+v any image from clipboard

### avif Masonry Gallery
- choose a folder of images to process
- about 3x to 4x smaller than jpg
- random slideshow

### Join Images
- put many images into one
- export as avif, png or jpg
- export html with subdir of avif images that does a scroll slideshow or scroll zoom on different parts of an image or combine both

### Image to Animated svg (mac only)
- choose a folder of images and builds a gallery and choose an image with background or without then choose 5 favorite color palettes amongst 752.
- Save Animated svg which each second reveals the 5 color groups, holds 3s, then each 3s shows next favorite palette then back to 1st favorite then stops. 
- Lazy load them on html..  Specify height and width to get lazy load ot work.

## Juz Video Capture (macOS)

SubStitcher can record Quran Juz videos on its own, one file per Juz, and then compress them in a batch. It records the app window as you see it, so subtitle fonts, colours and placement look exactly as they do on screen.

### Requirements

- macOS 15 or newer
- **Screen & System Audio Recording** permission (quit and reopen SubStitcher after allowing it)
- A **Quran Verse by Verse** audiobook loaded, with its subtitles. The same reciter's audiobooks for every surah in the chosen Juz must be in the same folder.
- For compression only: Homebrew ffmpeg (`brew install ffmpeg`). The bundled ffmpeg is not used because it lacks x264 and x265 as it's LGPL licensed.
- For hiding the volume pop-up only: **Accessibility** permission

### How to use

1. Set up the window, fonts and subtitle placement the way you want the videos to look.
2. Open the **Quran** tab and press **Capture**, next to **Record** in the Juz section.
3. Choose your settings and press **Start capture**.

Each Juz is played from its first ayah to its last while being recorded. When all are done, they are compressed one at a time. The title bar shows progress, for example `Capturing Juz 20 (27:56 to 29:45) (up to Juz 22) — Esc stops`.

### Capture settings

| Setting | Options | Recommended |
|---|---|---|
| From Juz / To Juz | 1–30 | 1 to 30 |
| Frame rate | 30 or 60 fps | 30 fps |
| Capture codec | H.264 or HEVC | HEVC |
| Area | Whole window, or drag to select part of it | Whole window |
| Save to | Any folder | `~/Movies/SubStitcher Capture` |
| Skip Juz already captured | On / off | On |
| Hide the volume pop-up while recording | On / off | On |

### Encoding settings

| Setting | Options | Recommended |
|---|---|---|
| Encode all after capturing | On / off | On |
| Resolution | Original, 1080p, 720p (never upscales) | 1080p |
| Video | x265 or x264 | x265 |
| CRF | 28 (smaller), 23 (better), 18 (best) | 18 |
| Audio | AAC or Opus | Opus |
| Bitrate | 16k, 32k, 192k | 32k |
| Delete originals after a successful encode | On / off (only deletes if the new file is smaller) | On |

Settings are remembered between launches.

### Output

Videos are saved in a subfolder named after the audiobook, without the surah range and year:

```
SubStitcher Capture/
└── Quran quranenc English - (Rowwad) Verse by Verse/
    ├── Juz 01.mp4
    ├── Juz 01 (compressed).mp4
    └── ...
```

With **Skip Juz already captured** on, you can stop and resume later. A Juz that was captured but not yet compressed is encoded in the next run.

### While capturing

- Recording happens in real time.
- The window stays on top, and the Mac is kept awake.
- **Don't move, resize or minimise the window.** The recording area is fixed when each Juz starts.
- Only two keys work: **Esc** stops capturing, and **M** hides or shows the adhan clock.
- Adhan times don't pause playback during a capture.
- The mouse pointer is not recorded.
- Stopping discards the unfinished Juz and skips encoding. Completed Juz are kept.
- If playback stalls for 45 seconds, capture stops with a message.
- With the volume pop-up hidden, the volume keys still work. Some external monitors have no software volume control, so the normal pop-up still appears there.

### Installation
<details>
<summary>macOS 12.0+ (Monterey October 2021) (arm64 Silicon m1,m2,m3,m4,m5) dmg or homebrew</summary>

[releases](https://github.com/mrfragger/substitcher/releases) or via homebrew in Terminal do

Homebrew
```bash
brew install --cask mrfragger/substitcher/substitcher
```
```brew update```\
```brew info substitcher```\
```brew upgrade substitcher```\
```brew uninstall substitcher```

after installing dmg from releases or via homebrew in terminal remove quarantine flag
```bash
xattr -dr com.apple.quarantine /Applications/SubStitcher.app
```
iOS can use VLC (no subs though for audiobooks)
or nPlayer $5 which handles vtt subs with opus audiobooks
</details>

<details>
<summary>Windows x64</summary>

just unzip SubStitcher-windows-x64.zip [releases](https://github.com/mrfragger/substitcher/releases)\
if nothing appears, may need to install [Visual C++ 2015-2022 Redistributable](https://aka.ms/vs/17/release/vc_redist.x64.exe)
</details>

<details>
<summary>Linux Appimage, AUR</summary>

Linux Appimage\
appimage right click on file and choose Properties, then Permissions\
check Allow executing file as program\
or do below
```bash
chmod +x  substitcher-x64.AppImage
```
Transcribing with whisper.cpp won't work on CPUs without AVX which is usually ones before 2014

Linux Arch [AUR package](https://aur.archlinux.org/packages/substitcher-bin) yay or paru
```bash
yay -S substitcher-bin
```
```bash
paru -S substitcher-bin
```
</details>

### Various
<details>
<summary>Opus audio codec</summary>

- outperforms MP3 and AAC at very low bitrates (~12 kb/s)
-  **Hybrid Architecture** SILK (linear predictive coding) for speech-like signals.

- **Low Algorithmic Delay and Frame Flexibility** Supports frame sizes from 2.5 ms up to 60 ms, allowing very low latency if needed. Fine control of bitrate and delay trade-offs further improves coding of speech/music at low rates

- `-application voip` gives best quality at a given bitrate for voice signals. It enhances the input signal by high-pass filtering and emphasizing formants and harmonics


- LACE / NoLACE (Libopus 1.5+) At low bitrates like 12 kb/s, the decoder runs a neural network post-filter that restores detail lost during encoding. LACE (Lossless Audio Concept Enhancement) handles single-speaker speech; NoLACE (Non-Linear LACE) extends this to more complex signals. The encoder flags audio features at encode time, and the ML model on the decoder side uses those flags to reconstruct naturalness — meaning a 12 kb/s file decoded by libopus 1.5+ can sound comparable to 20+ kb/s standard opus.

- Substitcher uses libopus 1.6.1 released in January 2026. libopus 1.5 was released March 2024.
</details>

<details>
<summary>Miscellaneous</summary>

- Substicher is a flutter app so small in size.  It appears big but isn't all that huge.
- 28 MB fonts, 65 MB LUTs, 36 MB DeepFilterNet3 (denoise), 17 MB adhan, 14 MB ffmpeg, 5 MB whisper.cpp, 12 MB quran index, 322 MB tafsir, 203 MB hadeeth
- So Mac app size is about 95 MB real size of flutter app not accounting for all the assets
- Never will get a light theme nor support music
- Reason is most audiobook players don't support subtitles, and ones that do, do so due to video support and having a cover image in background intefers with subtitles in most cases
- It just puts a 16x9 black png image with META_BLOCK_PICTURE some info which conforms to vorbis comment specification
- Developed since 2022 but in Dec 2025 decided to port from mpv front-end lua scripts with uosc ui, LUTs to a flutter / dart app (not just Mac/Linux anymore) and make it purely an audiobook player with some basic video editing
- convert otf, ttf, woff, woff2 fonts (free) https://fontsource.org/tools/converter
- Easy to translate vtt subtitle to almost any language (free) https://tools.newzone.top/en/subtitle-translator
</details>

<details>
<summary>Mac App Recommendations</summary>

- all are free and most are open source
- Transnomino, file-renamer https://www.transnomino.com
- Hayate, file manager, durations https://revivals47.github.io/hayate-app/
- Lulu, open-source firewall https://objective-see.org/products/lulu.html
- Stats, menu bar stats monitoring https://github.com/exelban/stats
- Mole, for terminal, cleans up disk space https://github.com/tw93/Mole
- Keyty, keyboard and mouse visualizer for video tutorial recording https://github.com/keytyapp/Keyty
</details>
