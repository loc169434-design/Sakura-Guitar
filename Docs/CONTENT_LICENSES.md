# Content Licenses & Song Credits

Except for the three original studies listed below, all newly added song arrangements in `Sakura Guitar/Resources/guitar-curriculum.json` are original arrangements created for **Sakura Guitar** of works verified to be in the public domain (composers deceased before 1926 or traditional folk melodies). Strumming style lessons use generic chord progressions only.

| id | title | composer | death year / traditional | licensing basis | arrangement | source |
|---|---|---|---|---|---|---|
| `song-auld-lang-syne` | Auld Lang Syne | Robert Burns / Traditional Scottish | 1796 / Traditional | `public-domain` (life + 70+ / pre-1926 PD) | Original first-position melody arrangement by Sakura Guitar | https://en.wikipedia.org/wiki/Auld_Lang_Syne |
| `song-first-noel` | The First Noel | Traditional English | Traditional (published 1833) | `public-domain` (traditional folk carol, 1833) | Original first-position melody arrangement by Sakura Guitar | https://en.wikipedia.org/wiki/The_First_Noel |
| `song-pachelbel-canon` | Canon in D (Chủ đề) | Johann Pachelbel | 1706 | `public-domain` (died 1706) | Original first-position fingerstyle arrangement by Sakura Guitar | https://imslp.org/wiki/Canon_and_Gigue_in_D_major,_P.37_(Pachelbel,_Johann) |
| `song-brahms-lullaby` | Brahms' Lullaby | Johannes Brahms | 1897 | `public-domain` (died 1897; published 1868) | Original first-position melody arrangement by Sakura Guitar | https://imslp.org/wiki/5_Lieder,_Op.49_(Brahms,_Johannes) |
| `song-greensleeves` | Greensleeves | Traditional English | Traditional (16th century) | `public-domain` (traditional folk melody) | Original first-position fingerstyle arrangement by Sakura Guitar | https://en.wikipedia.org/wiki/Greensleeves |
| `song-scarborough-fair` | Scarborough Fair | Traditional English | Traditional | `public-domain` (traditional folk ballad) | Original first-position fingerstyle arrangement by Sakura Guitar | https://en.wikipedia.org/wiki/Scarborough_Fair_(ballad) |
| `song-silent-night` | Silent Night | Franz Xaver Gruber | 1863 | `public-domain` (died 1863; composed 1818) | Original first-position fingerstyle arrangement by Sakura Guitar | https://en.wikipedia.org/wiki/Silent_Night |
| `song-londonderry-air` | Londonderry Air | Traditional Irish | Traditional (published 1855) | `public-domain` (traditional folk air, 1855) | Original first-position fingerstyle arrangement by Sakura Guitar | https://en.wikipedia.org/wiki/Londonderry_Air |
| `song-minuet-in-g` | Minuet in G (BWV Anh. 114) | Christian Petzold | 1733 | `public-domain` (died 1733) | Original first-position fingerstyle arrangement by Sakura Guitar | https://imslp.org/wiki/Notebook_for_Anna_Magdalena_Bach_(Bach,_Johann_Sebastian) |
| `song-fur-elise` | Für Elise (Chủ đề) | Ludwig van Beethoven | 1827 | `public-domain` (died 1827) | Original first-position fingerstyle arrangement by Sakura Guitar | https://imslp.org/wiki/Bagatelle_in_A_minor,_WoO_59_(Beethoven,_Ludwig_van) |
| `song-lagrima` | Lágrima (Chuyển soạn) | Francisco Tárrega | 1909 | `public-domain` (died 1909) | Original first-position fingerstyle arrangement by Sakura Guitar | https://imslp.org/wiki/L%C3%A1grima_(T%C3%A1rrega,_Francisco) |
| `song-adelita` | Adelita (Chuyển soạn) | Francisco Tárrega | 1909 | `public-domain` (died 1909) | Original first-position fingerstyle arrangement by Sakura Guitar | https://imslp.org/wiki/Adelita_(T%C3%A1rrega,_Francisco) |

---

## Real Guitar Chord Photographs (`CC BY-SA 3.0`)

All 19 bundled real guitarist chord reference photographs (`Sakura Guitar/Assets.xcassets/ChordPhotos/chord_photo_<slug>.imageset` on iOS and `android/app/src/main/assets/chord_photos/<slug>.jpg` on Android) are sourced from **Wikimedia Commons** under the **Creative Commons Attribution-ShareAlike 3.0 Unported (`CC BY-SA 3.0`)** license (https://creativecommons.org/licenses/by-sa/3.0/) and tightly cropped to `800×450` (`16:9`) around the guitar fretboard and fretting fingers via `Tools/fetch_chord_photos.py`:

- **© Alexander Mikhalenko — Wikimedia Commons (`CC BY-SA 3.0`)** (`Category:Chords for guitar (Alexander Mikhalenko)`):
  - `em` (`Em`): `File:Accord Em photo.jpg`
  - `e` (`E`): `File:Accord E photo.jpg`
  - `am` (`Am`): `File:Accord Am photo.jpg`
  - `a` (`A`): `File:Accord A photo.jpg`
  - `c` (`C`): `File:Accord C photo.jpg`
  - `g` (`G`): `File:Accord G photo.jpg`
  - `d` (`D`): `File:Accord D photo.jpg`
  - `dm` (`Dm`): `File:Accord Dm photo.jpg`
  - `e7` (`E7`): `File:Accord E7 photo.jpg`
  - `a7` (`A7`): `File:Accord A7 photo.jpg`
  - `d7` (`D7`): `File:Accord D7 photo.jpg`
  - `g7` (`G7`): `File:Accord G7 photo.jpg`
  - `f_barre` (`F·chặn`): `File:Accord F photo.jpg`
  - `bm` (`Bm`): `File:Accord Hm photo.jpg`
  - `b7` (`B7`): `File:Accord H7 photo.jpg`
  - `fsharp_m` (`F#m`): `File:Accord F-diese-m photo.jpg`
  - `am7` (`Am7`): `File:Accord Am7 photo.jpg`
- **© Elenaf — Wikimedia Commons (`CC BY-SA 3.0`)**:
  - `f` (`F` mini-barre): `File:FA con mini barrè - F with mini bar.JPG`
  - `cadd9` (`Cadd9`): `File:DOadd9 accordo chitarra - Cadd9 guitar chord.JPG`


## Original works added for 2.0.2

The eight-bar studies “First Light” (Nắng sớm), “Quiet River” (Dòng sông êm) and “Evening Star” (Sao chiều) were composed for this project. See the note sequences in `Tools/curriculum/build_curriculum.py` and the title metadata in the two catalogs. Their credit uses `original` and does not refer to a public-domain source.

The 36-second promotional cue was composed separately in `Tools/store/score.py`. Only instrument 1 from the bundled sample bank is used, the FreePats [Spanish Classical Guitar](https://github.com/freepats/spanish-classical-guitar) nylon samples distributed under CC0. The video uses the existing application icon and actual Android captures. No downloaded commercial recording is included.
