# Combat audio

Branch `feature/combat-audio-overhaul`, from `feature/combat-gameplay-overhaul`.

## Status, kept separate on purpose
| Stage | State |
|---|---|
| Generated | 63 clips, 142 variations (`assets/audio/game/`), 4 sheets (`assets/audio/sheets/`) |
| Listened to by a person | **No.** Designed from signal recipes; nobody has judged them by ear |
| Uploaded to Roblox | **No** |
| Integrated | Yes (see below) |
| Tested in Studio | **No.** Lint, Lune tests and `rojo build` only |

Until the sheets are uploaded, the game plays the same built-in stand-ins as before (a few newly wired moments are silent).

## To finish
1. Listen: open `assets/audio/preview.html`. Say which clips to redo.
2. Upload the four files in `assets/audio/sheets/` as audio assets owned by the account or group that owns the game.
   Roblox moderates audio and limits monthly uploads; that is why there are four files.
3. Put the returned ids in `src/shared/Cosmetics/AssetIds.luau`.
4. Playtest. Regions and volumes live in `assets/make_audio.py`; rerun it (needs numpy and ffmpeg), then `stylua src`.
   Rerunning changes the sheets, so changed sheets need uploading again.

## Audit (before this change)
- Every game sound was a Roblox built-in: `bass.wav`, `kerplunk.wav`, `swordslash.wav`, `swordlunge.wav`,
  `clickfast.wav`, `electronicpingshort.wav`, `impact_water.mp3`, `glassbreak.wav`, `action_footsteps_plastic.mp3`.
- `bass.wav` alone stood in for punches, slams, gunfire, roars, rumbles, drones and awakenings (pitch-shifted).
- All four M1 hits used one file; swings, guard breaks, landings, jumps, knockouts and menus had little or nothing of their own.
- About 19 separate scripts each created `Sound` instances with their own rules: no variation, no voice limit, one SFX group.
- Character registries (`CaseohAudio`, `KaiAudio`, `CuffemAudio`, `JoeAudio`) already separated ids from code; Speed's scripts did not.

## What changed
- `client/Fx/Lib/SoundKit.luau`: playback, variation without immediate repeats, pitch/volume jitter, per-clip voice limits,
  same-instant de-duplication, spatial rolloff, sound groups, fallback while not uploaded.
- `shared/Audio/SoundBank.luau` (generated): clips, regions, and the registry-key to clip map.
- Combat: separate swing and hit sounds, M1 1-4, uppercut, downslam, block, guard break, clash, knockout, crater.
  Hit sounds still fire only from server-confirmed hit events.
- Movement: forward/back/side dash, double jump, landing and heavy landing, CaseOh footsteps.
- Characters: all four registries and Speed's scripts switch to their own clips once uploaded.
- Ultimates: riser timed to the pop, release blast, separate monster build for Cuffem; riser stops if interrupted.
- UI: button click, ultimate-ready chime.
- Settings: Master, Combat and Menu volume added; persisted by the existing settings system.

## Licensing
All clips are synthesized by `assets/make_audio.py` (original work). No samples, no third-party audio, no voices.
ElevenLabs was not used: browser tools were not available.

## Not done
- Voice lines and music stay empty (licensing).
- Ambient wind and map ambience, material-specific impacts, wall impacts, get-up, sprint, cosmetic/purchase sounds.
- Joe vs CaseOh clash has no bespoke cues beyond what its scripts already play.
- Animation markers were not added; sounds hang off the existing server events and effect stages.
- Loudness is peak-normalised with per-clip volumes, not LUFS-matched; mix needs a listening pass.
- Multiplayer, mobile and performance testing.

`assets/audio/manifest.csv` lists every file with usage, method, licence, asset id and status.
(`assets/audio/*.wav` directly in that folder are an earlier draft, unused.)
