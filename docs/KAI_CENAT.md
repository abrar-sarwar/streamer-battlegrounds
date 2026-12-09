# Kai Cenat ("The Hype King"): implementation notes

Branch `feature/kai-cenat-character` (worktree `../streamer-battlegrounds-kai`), branched from `feature/caseoh-character`
at `585bcd5` because the shared-core changes Kai needs (per-streamer M1/awakening overrides, in-place character switching)
exist only there and are **not in `main`**. Merge order: CaseOh PR first, then this one. Do not merge without approval.

In-game name is the parody name **Ky Senate** (`Game Design Decisions.md` §5); internal id is `kai_cenat`.
**Flagged design conflict:** `Streamer Roster.md` describes a different Kai kit (Summoner: Rizz, Crew Call, Class Is In
Session, Celebrity Cameo, Mafiathon). The brief's moveset replaces it; the roster doc needs updating by its owner.
Kai's "Hype" (passive) is separate from the shared ultimate meter `Config.HypeMax`; internally the passive says "Hype
points" / `KaiHype*`, the ultimate stays `Ult`.

## Where things are
| Area | Files |
|---|---|
| Data / balance | `src/shared/Streamers/kai_cenat.luau`, `Config.Kai` in `src/shared/Combat/Config.luau` |
| Passive (pure) | `src/shared/Combat/KaiHype.luau` (unit tested) |
| Passive (server) | `src/server/Combat/KaiService.luau` |
| Abilities (server) | `src/server/Abilities/kai_cenat/*.luau` (+ `Common.luau`), registered in `Abilities/Register.luau` |
| Core hooks (shared systems, PR note) | `CombatService`: `Entity.AttackSpeed` (+ `Config.M1.MinRecovery` floor), character whitelist |
| Animation | `src/shared/Animation/KaiClips.luau` (74 procedural clips, registered `kai_cenat_<Name>`) |
| Presentation | `src/client/Fx/KaiBase`, `KaiAwakening`, `KaiAwakened` `.client.luau`, `Fx/Lib/KaiFx.luau` |
| Audio registry | `src/shared/Cosmetics/KaiAudio.luau` (voice + music EMPTY on purpose) |
| Dev | DevPanel "PLAY AS: Kai", "Kai Hype = N"; DevTools `KaiHype` (Studio only) |

## Can't Stop Dancing
Hype points come only from valid landed hits (unblocked, applied damage > 0, live non-self target, dummies only in
Studio), budgeted per ability use (`Config.Kai.Hype.MaxPerUse`), rate-limited per target, capped at 24 points. Levels
0-4 at 0/5/10/15/20 points: attack speed +0/5/10/15/20% (hard cap 20%, floor `Config.M1.MinRecovery`), dance recovery
0/0.15/0.3/0.5/0.75 s after a completed M1 chain or an ability. The dance is a real vulnerability: Kai stays in
`Attacking` (cannot act), any real hit interrupts it and costs 3 + 2 points. Damage costs 3 points, out of combat decays
1.5/s after 4 s, death / respawn / character switch reset it. Awakened gain x1.5, same attack-speed cap. No health-based
bonus (tested).

## Ability table (all numbers in `Config.Kai` / `kai_cenat.luau`)
| Slot | Ability | Damage (hits) | CD |
|---|---|---|---|
| 1 | JUST GIMME MY MONEY! | 16 (6 x 1.5 + stomp 7) | 12 |
| 2 | WHERE'S YOUR PROOF?! | 20 (4 + 6 + 10) | 18 |
| 3 | THAT'S LAPIS! | 25 (12 + 13), 1 s window | 22 |
| 4 | Broken Chair | 22, guard break | 18 |
| G1 | FIREWORK FRENZY | up to 45 (5+6+7+8+19) | 25 |
| G2 | 100-HOUR MARATHON | 40 (12+14+14) | 25 |
| G3 | DANCE DOMAIN | 25 | 30 |
| G4 | CHAT, CLIP THAT! | 65 (12+8+10+35) | 45 |

## Status: what was actually done (honest)
**Run and passing:** `stylua`, `selene`, `rojo build`, `lune run tests/config.test.luau` (188 checks: ability table,
cooldowns, no one-shot, Hype thresholds, attack-speed cap and floor, per-use budgets, loss/decay, no health bonus),
plus a Lune smoke run that builds all 74 clips (ordered frames, no NaN).

**Written but NOT run in Roblox Studio (no playtest was done in this session):** every server ability, the client
presentation, the cinematic, Dance Domain and the clipping UI. Nothing here has been seen on screen. Expect tuning bugs:
camera shots, prop placement, clip poses, weld offsets for armor/sword/chain, particle looks. Treat them as unverified.

**Not done / known gaps**
- No multiplayer, latency, exploit or performance testing (the brief's Phase 8-9 test passes are still to do).
- Awakened walk/run reuse the normal gait; awakened idle is an upper-body overlay (`AwakenedBob`), not a full clip.
- Jump/fall animations are the shared ones (no Kai-specific Jump/Fall clip).
- Dance Domain uses no team check (the project has no teams yet); victims' camera is untouched.
- Clip cinematic: victim clone is cosmetic; the lethal outcome relies on the normal server death/respawn.
- Hit event is not fired for killing blows (existing core behaviour), so a killing hit grants no Hype.

## Animations and audio: required manual steps
All clips are procedural KeyframeSequences registered locally (Studio-only ids). **None are published Roblox
animations.** To ship: export each clip (Animation Editor import or the Blender pipeline), upload under the group,
record ids in `src/shared/Cosmetics/AssetIds.luau`, add markers named in `KaiClips.luau` (`Windup, Hit/Impact, Jump,
Land, Grab, Slam, CounterStart, CounterEnd, ProjectileRelease, DanceStart, BeatDrop, ClipCapture, ClipRelease,
Recovery, End`). Damage never depends on client markers (server timers own it).
Voice lines and the awakening music are empty hooks in `KaiAudio.luau`: do not use the real recording of the song or
Kai's voice without a licence; drop approved ids in and nothing else changes.

## Testing Kai
1. `rojo serve` from the worktree, connect the Studio plugin, Play.
2. Top-left menu button -> "KY SENATE", or Dev Panel -> "PLAY AS: Kai (Ky Senate)".
3. Dev Panel: "Kai Hype = N", "Fill ultimate / Awaken", "Reset cooldowns", dummies (attack/block) in the Combat Lab.
4. Keys: M1, F block, Q dash, 1-4 abilities, G awaken once the meter is full.
