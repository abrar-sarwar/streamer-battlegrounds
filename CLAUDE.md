# Streamer Battlegrounds: Claude Code conventions

Roblox battlegrounds + open-world game. Design source of truth: `Game Design Decisions.md`, `Streamer Roster.md`, `World Plan.md`. Do not contradict them without flagging it.

## Ownership
Abrar owns: character development, abilities, animations, VFX, cinematics, combat balance. Shared systems (combat core, data, UI, maps) belong to the team: propose changes in a PR, never rewrite silently.

## Architecture
- `src/server` server scripts, `src/client` client scripts, `src/shared/Streamers/<Id>.luau` one ModuleScript per streamer (moves, damage, cooldowns), `src/shared/Combat` shared constants/hitbox logic, `src/shared/Cosmetics`.
- Server is authoritative for damage, cooldowns, hitstun, blocks. Client only plays animation/FX and sends intent.
- Health and hype are bars with no visible numbers. Constants live only in `src/shared/Combat/Config.luau`.
- Launch roster in the docs is IGoZoom + Ky Senate; internal ids may use real-name placeholders but the in-game names are parody names. Real names, likenesses and voices need a rights review before launch.

## Source of truth and Studio sync
- GitHub + Rojo own everything under `src/`. Edit code in files, never in Studio scripts that Rojo maps.
- Studio MCP is for inspection, playtests and scratch work only. Anything it creates goes in `Workspace.MCPScratch` (not Rojo-mapped) and is deleted afterward.
- Start sync: `rojo serve`, then Connect in the Studio Rojo plugin.

## Toolchain (pinned in `rokit.toml`)
`rokit install`, then: `stylua src tests`, `selene src`, `rojo build -o build.rbxl`, `lune run tests/config.test.luau`. CI runs the same. Wally is pinned but has no arm64 macOS build (needs Rosetta).

## Assets
Git LFS tracks .blend/.fbx/.glb/.psd/.png/audio/video (see `.gitattributes`). Blender sources in `assets/blender`, exports in `assets/animations`, textures in `assets/textures`, audio in `assets/audio`. Roblox asset IDs are text: record them in `src/shared/Cosmetics/AssetIds.luau`, never the binary.

## Boundaries
No force-push, no merge to main, no publishing the experience. Work on `feature/*` branches and open PRs. Do not commit secrets. Do not report anything as working unless it was run.
