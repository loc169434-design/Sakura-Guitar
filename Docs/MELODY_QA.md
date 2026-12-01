# Melody Quality Gate & Reference Verification

## Method

Every credited song in `Sakura Guitar/Resources/guitar-curriculum.json` is verified automatically against a downloaded public-domain MIDI file (Mutopia Project) or a permanent-revision LilyPond `<score>` melody block (Wikipedia) by `Tools/melody_check/check_melodies.py`:

1. **Reference extraction (`Tools/melody_check/fetch_references.py`)**:
   - Mutopia Project `.mid` files are parsed with `mido` (highest-pitched note per onset in the melody track over the matched excerpt). Public-domain `.mid` sources are committed under `Tools/melody_check/sources/`; CC-BY sources are stored by permanent URL + SHA-256 hash only.
   - Wikipedia `<score>` LilyPond blocks are downloaded from pinned `oldid` revision URLs (`action=raw`) and parsed into `[midi, beats]` note sequences.
   - Extracted excerpts are saved under `Tools/melody_check/references/<lesson-id>.json` with `source_url`, `source_license`, `sha256_of_downloaded_file`, `excerpt_note`, and `notes`.
2. **Lesson melody extraction**:
   - For each credited song, `check_melodies.py` extracts the highest-pitched note at each event onset in `guitar-curriculum.json`, lasting until the next onset.
3. **Alignment & scoring**:
   - **Pitch score**: Transposition-invariant, octave-folded (`mod 12`) interval-sequence Needleman–Wunsch alignment against the reference excerpt; `matched_ref_notes / len(ref_notes)` (pass `≥ 0.90`).
   - **Rhythm score**: Fraction of reference notes whose aligned lesson onset (relative to the first melody onset and normalized to total reference duration) falls within `1/8` beat (`0.125`) of the reference onset (pass `≥ 0.75`).
   - **Key score**: Fraction of lesson melody pitch classes belonging to the reference pitch-class set shifted by the modal transposition `delta` (pass `≥ 0.90`).
4. **Playability & strum-style gates**:
   - All 43 lessons pass fret bounds (`0..24`), simultaneous fret span (`≤ 4` frets excluding open strings), and all 12 credited songs stay in first position (`frets 0..4`).
   - All 9 `strum-styles` lessons (`pop`, `ballad`, `slowrock`, `valse`, `bolero`, `reggae`, `bossa`, `rumba`, `flamenco`) match their documented bar-1 stroke sequences in `check_melodies.py`.
5. **CI / Swift gate (`Tests/ContentChecks.swift`)**:
   - `./Tools/run_checks.sh` reads `Tools/melody_check/melody-report.json` and preconditions `passed == true` for every credited song.

## Per-Song Results

| id | pitch | rhythm | key | status | source | source license | sha256 (prefix) |
|---|---|---|---|---|---|---|---|
| `song-auld-lang-syne` | 1.000 | 1.000 | 1.000 | PASS | [Wikipedia oldid=1387840666](https://en.wikipedia.org/w/index.php?title=Auld_Lang_Syne&oldid=1387840666&action=raw) | CC-BY-SA-4.0 (factual PD melody) | `28d384524053` |
| `song-first-noel` | 1.000 | 1.000 | 1.000 | PASS | [Mutopia first_noel.mid](https://www.mutopiaproject.org/ftp/Traditional/first_noel/first_noel.mid) | Public Domain | `5529d7e72598` |
| `song-pachelbel-canon` | 1.000 | 1.000 | 1.000 | PASS | [Mutopia CanonInD.mid](https://www.mutopiaproject.org/ftp/PachelbelJ/CanonInD/CanonInD.mid) | CC-BY-3.0 | `1358ba0799ae` |
| `song-brahms-lullaby` | 1.000 | 1.000 | 1.000 | PASS | [Mutopia LullabyBrahms-C.mid](https://www.mutopiaproject.org/ftp/BrahmsJ/LullabyBrahms-C/LullabyBrahms-C.mid) | Public Domain | `9a0d0124ebe2` |
| `song-greensleeves` | 1.000 | 1.000 | 1.000 | PASS | [Mutopia greensleeves.mid](https://www.mutopiaproject.org/ftp/Traditional/greensleeves/greensleeves.mid) | Public Domain | `04a6e03dd612` |
| `song-scarborough-fair` | 1.000 | 1.000 | 1.000 | PASS | [Wikipedia oldid=1388692810](https://en.wikipedia.org/w/index.php?title=Scarborough_Fair_(ballad)&oldid=1388692810&action=raw) | CC-BY-SA-4.0 (factual PD melody) | `3795f23ccd48` |
| `song-silent-night` | 1.000 | 1.000 | 1.000 | PASS | [Mutopia stille-orig.mid](https://www.mutopiaproject.org/ftp/GruberFX/stille-orig/stille-orig.mid) | Public Domain | `9ed03f099e24` |
| `song-londonderry-air` | 1.000 | 1.000 | 1.000 | PASS | [Wikipedia oldid=1388242190](https://en.wikipedia.org/w/index.php?title=Londonderry_Air&oldid=1388242190&action=raw) | CC-BY-SA-4.0 (factual PD melody) | `62e96c9262c9` |
| `song-minuet-in-g` | 0.985 | 0.985 | 1.000 | PASS | [Mutopia anna-magdalena-04.mid](https://www.mutopiaproject.org/ftp/BachJS/BWVAnh114/anna-magdalena-04/anna-magdalena-04.mid) | Public Domain | `fd87a6673e18` |
| `song-fur-elise` | 0.972 | 0.889 | 1.000 | PASS | [Mutopia fur_Elise_WoO59.mid](https://www.mutopiaproject.org/ftp/BeethovenLv/WoO59/fur_Elise_WoO59/fur_Elise_WoO59.mid) | Public Domain | `1c12c21c7bbf` |
| `song-lagrima` | 1.000 | 1.000 | 1.000 | PASS | [Mutopia lagrima-duo.mid](https://www.mutopiaproject.org/ftp/TarregaF/lagrima-duo/lagrima-duo.mid) | Public Domain | `3dc625ce4663` |
| `song-adelita` | 1.000 | 1.000 | 1.000 | PASS | [Mutopia adelita-duo.mid](https://www.mutopiaproject.org/ftp/TarregaF/adelita-duo/adelita-duo.mid) | Public Domain | `9e051884171a` |

## What Changed

Running the gate against the initial Phase 6 songs caught 11/12 failures from memory-authored drafts:
- **Replaced**: `song-aura-lee` (no downloadable public-domain score reference and chord-strum-only) was replaced with `song-first-noel` (Mutopia Public Domain, 9-bar first-position G major melody).
- **Converted from chord-strums to real melodies**: `song-auld-lang-syne` (G major melody) and `song-silent-night` (6/8 D major fingerstyle arrangement matching Gruber's `stille-orig.mid`).
- **Corrected from reference scores**:
  - `song-lagrima`: fixed bars 1–8 to Tárrega's actual opening motif and B-section turnaround (transposed `-9` semitones to G major, frets 0–3).
  - `song-adelita`: replaced invented melody with Tárrega's actual Boije manuscript melody from `adelita-duo.mid` (octave lower in E minor, frets 0–4).
  - `song-scarborough-fair`: corrected to the traditional D Dorian 16-bar melody (frets 0–3).
  - `song-londonderry-air`: corrected intervals and phrasing to the traditional Irish air (transposed to G major, frets 0–4).
  - `song-pachelbel-canon`: aligned top voice to `CanonInD.mid` bars 1–8 (transposed to G major, frets 0–3) without inter-beat accompaniment notes masking the melody.
  - `song-minuet-in-g`: expanded from 8 bars to the full 16-bar Part A matching `anna-magdalena-04.mid`.
  - `song-brahms-lullaby`: corrected bar 2 dotted rhythm and bar 7 rest phrasing.
  - `song-greensleeves`: aligned bar 1 downbeat and minor/Dorian accidentals (`F4`/`F#4`) to `greensleeves.mid`.
- **Kept unchanged**: `song-fur-elise` passed on the first run (`pitch=0.972, rhythm=0.889, key=1.000`).

## Limitations

- Automated interval, onset-timing, and pitch-class checks verify melodic accuracy and rhythm alignment against public-domain references, but **cannot evaluate musical taste, voice-leading polish, or guitar ergonomic feel**.
- Audio comparisons (`Tools/melody_check/out/<id>.wav` and `<id>-ref.wav`) are synthesized with a simple mono Karplus–Strong pluck for listening inspection by the developer/user.
