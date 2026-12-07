# Joe client presentation contract

Server is authoritative; client scripts only present. All remotes live in `ReplicatedStorage.CombatRemotes`.

## Fx events (`Fx.OnClientEvent(kind, ...)`)
- `"Ability", model, abilityId, stage, ...` — stages and args are documented in the header of each module in
  `src/server/Abilities/joe/` (read them; they are the source of truth). `End` fires exactly once per cast.
- `"M1", model, index, variant` / `"Awaken", model, duration` / `"AwakenEnd", model` (existing).
- `"AwakenLook", model` — model entered awakened play without a transformation (clash winner).
- `"AwakenReserve", model, window` / `"AwakenReserveEnd", model` — anticipation before a possible shared event.
  Must look like the start of an ordinary awakening (the event is secret).
- `"Paranoia", joeModel, stage` — sent only to the affected player. 0 off, 1 key rattle, 2 brief shadow
  figures (translucent, clearly unreal), 3 same plus bonus. Never block vision or input.
- `"Incident", stage, caseohModel, joeModel, sessionId, ...` — see header of `src/server/Combat/ClashService.luau`.
- `"IncidentFail"` — dev: make the local incident cinematic error out; gameplay must stay unlocked.

## Clash remote (`Clash`)
See ClashService header. Client sends `(sessionId, down, seq)`; seq is an increasing integer starting at 1 per
session (both press and release consume one). Never send scores. Ignore key repeat. Keyboard G, a large touch
button, gamepad ButtonA. `Phase` "Countdown"/"Active" carry server `startsAt` + duration (`workspace:GetServerTimeNow()`).
The normal `CombatAwaken` binding (Controls.client) must not swallow clash input: bind the clash action at a higher
priority with `ContextActionService:BindActionAtPriority` and unbind it on every exit.

## Model attributes
`StreamerId` ("joe"), `Awakened`, `State`, `Alive`. Player attributes: `Unlocked_joe` (server-set),
`ReducedShake`, `ReducedFlashing` (also `Config.CaseOh.ReducedShake/ReducedFlashing`), `CinematicCamera`
(set true while a script owns the camera; always restore CameraType Custom, subject Humanoid, FOV).

## Shared client modules
- `src/client/Fx/Lib/JoeKeys.luau`: `Get(scale, parent)`, `Release(model)`, `Sound(name, position?, volumeScale?)`.
- `src/client/Fx/Lib/ShipScene.luau` (to be written): the one spacecraft set, reused from `CaseohVision`.
  `ShipScene.Create({ CaseOhVariant = bool? }) -> scene`; `scene.Folder`; `scene:Shot(name) -> (CFrame, fov)` with
  names `Corridor, Wide, Speed, Unknown, CaseOh, Joe, Door, Jupiter`; `scene:Step(dt)` (lights, flicker);
  `scene:Lock()` (door shuts, key turns, lock sound); `scene:Run(u)` (the captive figure runs for the exit, u 0..1);
  `scene:Destroy()`. Local-only, built far from the map. Bloodless; the second fallen astronaut stays unidentified.

## Animation clip names (`src/shared/Animation/JoeClips.luau`, registered as `joe_<Name>`)
Locomotion overrides use the same base names CaseOh overrides (idle/walk/run/jump/fall/land/block/dash/M1/etc).
Ability clips: ChatPoint, ChatPunch1..ChatPunch4, ChatPullback, ChatFinal, Calm, HelloTilt, ShadowSink,
ShadowRise, HelloStrike, SmileStance, SmileTrigger, SmilePunch, KeysSummon, KeysCommand, KeysLower, Portals,
Command, Close, Snap, TouchForehead, DoorSummon, DoorUnlock, DoorClose, DoorLock, GrabKey, GrabMiss,
ConfessionHold, AwakenSmile, AwakenDropKey, AwakenRaise, AwakenLock, ReachExit, ClashCommand, ClashStruggle,
ClashVictory, KeyExamine (rare idle), AwakenedIdle.
Play with `Clips.ForStreamer("joe", name)` + `Clips.GetId`, tolerating a missing clip (see CaseohSnack.client).
