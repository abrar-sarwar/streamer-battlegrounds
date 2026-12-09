# Combat and gameplay overhaul: first pass

Branch `feature/combat-gameplay-overhaul`, based on `feature/all-characters`. Not merged. This is a first pass at the
brief, not a finished game: see "Not done".

## Problems found and fixed

| Problem | Cause | Fix |
| --- | --- | --- |
| Q skipped across the map | 260 studs/s over ~75 studs; network ownership moved to the server mid-dash; a 3-axis LinearVelocity held vertical velocity; server rewrote rotation every frame | Owner-predicted dash on a fixed-distance curve (`DashMath`), horizontal force only, server validates state, cooldown and contact |
| Q with no input dashed backward | default direction | defaults to forward |
| Stun could be chained forever | every hit refreshed hitstun | `ComboGuard`: 5 s cap, then 1.3 s that cannot be stunned |
| A light punch stood a ragdolled fighter up into a stun | hitstun replaced the ragdoll | light hits no longer change a ragdolled state |
| Blocking a finisher gave nothing back | no attacker penalty | +0.4 s attacker recovery |
| Falling into the void soft-locked the player | parts destroyed, Humanoid alive | respawn |
| Dev panel covered the arena | open by default | hidden until backtick |

## Changes

- **Dash:** Forward 32 studs / 0.45 s (cooldown 3 s), side 16 / 0.28 (1.8 s), back 20 / 0.34 (2.2 s). Separate
  cooldowns. Stops at walls and, going forward, at fighters (0.5 s stagger). White speed lines, dust, wind sound,
  small FOV kick.
- **Combat:** hit-confirm side/back dash cancel out of M1 hits 1-3; held F re-raises the guard after a stun or dash;
  M1 hitbox shortened to 1.5..7.5 studs.
- **UI:** flat HUD with cooldown seconds, "PRESS G" prompt with sound, control hint; saved settings menu (effects,
  music, voice volume, shake, effect intensity, performance mode, reduced flashing); character list with a one-line
  style description.
- **Dev tools:** state and damage readout in the backtick panel.
- All tunables are in `src/shared/Combat/Config.luau`.

## Verification

**Automated (Lune):** 270 config/combat checks and 72 Joe rule checks, selene, stylua, rojo build.

**Studio, one player, dummies:**

- Dash travel measured 31.8 / 15.8 / 15.8 / 19.8 studs, peak about 103 studs/s; three quick presses gave one dash;
  stopped about 3 studs from a wall, upright; staggered a dummy on contact.
- M1 chain damage: Speed 15, CaseOh 19, Kai 15, Cuffem 15, Joe 13.
- All 20 awakened abilities dealt damage and returned to Idle.
- Normal abilities that attack all dealt damage. Counters (Speed 4, CaseOh 3, Kai 3, Cuffem 3, Joe 3) dealt none
  with no incoming hit, as designed, and were not triggered in this pass.
- Cuffem's fourth move hit at 6.5 and 10 studs but missed from 4.5.
- Clash with a bot and a forced Joe win: Joe awakened with only THE 2011 CONFESSION on cooldown.
- Frame time on this Mac (capped at 60): 16.7 ms average and 18.3 ms p95 both idle and fighting. This only shows
  it holds 60 here; it says nothing about phones or many players.

**Not tested:** two or more real players, latency, touch and controller, other screen sizes, settings persistence
(needs Studio API access), the stun cap and block punish in live play (unit tests only for the cap), speed lines and
sounds by a human eye and ear beyond one screenshot.

## Not done

- **Animations (brief section 7):** unchanged procedural clips. Production needs, per character: idle, walk, run,
  jump, land, four dashes, four M1s, block, two hit reactions, knockdown, get-up, 8 abilities, awakening; authored,
  published, ids recorded in `src/shared/Cosmetics/AssetIds.luau`. Procedural clips do not play in a live game.
- **Character identity and ability pass (sections 8-9):** no per-character rebalancing.
- **Audio (section 10):** still built-in placeholders. Volume routing is by sound name and length.
- No M1 animation prediction (swings still wait for the server), no landing effects, guard-break and hit effects
  unchanged, no camera collision work, no mobile layout pass.

## Next

1. Two-player Studio test (Test, 2 players), then a latency test.
2. Predict M1 swings on the client.
3. Authored animations, starting with M1 chains, dashes and hit reactions.
4. Licensed impact sounds.
