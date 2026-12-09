# Joe, "The Keeper of the Keys" — implementation and test record

All powers, the villain persona and the Jupiter Incident are fictional game lore. Real-name, likeness, voice and
villain-portrayal rights review is required before launch.

## Run and test
1. `cd` into this worktree, `rojo serve --port 34875` (other worktrees use 34872-34874), connect the Studio plugin.
   Or `rojo build -o joe.rbxl` and open that file.
2. Play. Backtick toggles the dev panel (Studio only): play as Joe, grant/revoke access, fill ultimate,
   and the "SECRET EVENT" section (counterpart bot, counterpart presses G, forced winners, tie, spam, disconnect,
   cinematic failure, reset).
3. `lune run tests/joe.test.luau` and `lune run tests/config.test.luau`.

## Architecture
| Concern | Where |
|---|---|
| Data / tunables | `shared/Streamers/joe.luau`, `Config.Joe`, `Config.Incident`, `Config.Access` |
| Access | `shared/Combat/Entitlements.luau`, `server/Combat/AccessService.luau` |
| Moves | `server/Abilities/joe/` (header of each file documents its Fx events) |
| Passive | `shared/Combat/Paranoia.luau`, `server/Combat/ParanoiaService.luau` (`Config.Joe.Paranoia.Enabled`) |
| Secret event | `server/Combat/ClashService.luau`, `shared/Combat/ClashRules.luau` |
| Presentation | `client/Fx/Joe*.client.luau`, `client/Fx/Incident.client.luau`, `client/Fx/Lib/{JoeKeys,ShipScene}.luau` |

Shared-system changes for team review (`CombatService`): `Protected` flag, hooks `CanSelect`, `TargetBonus`,
`InterceptAwaken`, new `BeginAwakened` / `Defeat`, roster list replaces the hard-coded character ids; HUD also hides
during the clash and scripted cameras.

## Access
Locked by default. Allowed: `Config.Access.joe.UserIds` (currently empty), the experience creator (user-owned
games only), timed `Events`, or `Public = true`. Studio sessions start granted. Session grants do not persist
(no DataStore was added).

## Clash rules
Tie: up to 2 sudden deaths of 2 s, then most accepted presses overall, then a server coin flip. Press cap 14/s.
Abort (server error / both gone) refunds meters and re-arms the event. Achievement hooks fire from
`ClashService.Achievement`; no badge ids exist yet (create badges, then award from that signal).

## Verified in Studio (one client; the counterpart was a server dummy bot)
- Damage on a dummy: 18 / 20 / 26 / 24 and 45 / 35 / 40 / 70.
- Standalone awakening; no-answer fallback to normal awakening; both press orders; 60 studs apart = no event.
- Revoked access: switched away, direct select remote refused, locked card shown.
- **Joe wins:** bot CaseOh defeated, Joe awakened, health kept, only `the_confession` on cooldown (45 s).
- **CaseOh wins (real G keypresses, as CaseOh):** bot Joe lost, CaseOh awakened,
  only `i_got_a_gun` on cooldown (25 s).
- CaseOh wins (forced) with the player as Joe: player defeated and respawned unanchored.
- Forced tie -> sudden death -> victory; counterpart disconnect -> remaining player wins; dev reset aborts cleanly;
  injected cinematic failure leaves gameplay unlocked.
- Screenshots looked at: clash UI, one awakening frame, one confession frame, forbidden door, locked card.

## Not verified
- Any session with two real players: spectators, latency, real disconnects, third-party interruption.
- Touch and controller input; frame rate and memory; reduced-effects settings.
- Flashback and both victory cinematics, most animations and move effects (they ran without script errors,
  but nobody has looked at them).
- Door escape by dashing, multiple captives, Joe dying mid-door or mid-confession, blocking each move, Paranoia in
  play, entitlement outside Studio, input-spam dev button.
- Edits after the last Studio run: none to gameplay.

## Known gaps
- No Joe character model: the player's own avatar with small cosmetic additions. Spaceship figures are blocky.
- All sounds are built-in placeholders; voice hooks are silent.
- Animations are procedural KeyframeSequences registered locally; like the other characters they must be published
  and given asset ids before they play in a live game.
- Awakened M1s have no key-assisted strike visuals.
- Kai and Cuffem live on unmerged branches. Expect conflicts in `CombatService`, `Config`, `Register`,
  `CharacterSelect`, `Hud`, `DevTools` and `Main` when combining them.
