# Streamer Battlegrounds: Game Design Decisions

This file records every decision made so far about what the game is and how it works. The full character list lives in **Streamer Roster.md**.

## 1. What the game is

**Genre:** Roblox anime style fighting game mixed with an open world grinding game. Think Blox Fruits and The Strongest Battlegrounds combined.

**Theme:** Players fight as parody versions of famous streamers and YouTubers (IShowSpeed, Kai Cenat, MrBeast, and more).

**Audience:** Roblox players around 12 years old. Every character is someone this age group watches.

**One line pitch:** Pick your favorite streamer, grind the open world, and fight other players in the arena.

## 2. Game modes (decided: both)

**Open World (PvE)**
* Islands with NPC enemies, quests, and one boss per island
* One starter island at launch, more islands added in updates
* World events every so often, like a raid that sends an NPC chat army after the server
* Main source of mastery XP and coins

**Arena (PvP)**
* Battlegrounds style fights against other players
* Join from a portal in the hub or from the menu
* Free for all at launch, 1v1 and 2v2 queues later
* Wins give bonus mastery XP so PvP players progress too

## 3. Getting characters (decided: everyone is free)

* Every streamer is unlocked from the start
* Players pick whichever streamer they want to try and can switch any time
* No spins, no rolling for characters, no buying characters
* Skill decides who wins fights

## 4. Combat (decided: battlegrounds combo style)

Every character shares the same controls:

* **M1:** 4 hit punch combo, the last hit knocks the enemy back
* **F:** block (a perfect block stuns the attacker)
* **Q:** dash
* **1 2 3 4:** four abilities unique to each streamer
* **G:** ultimate, unlocked when the hype meter fills

**Hype meter:** fills from dealing damage and taking damage.

**Server authority:** the server decides every hit to stop exploiters. The client only plays effects and animations.

## 5. Characters

**Names (decided: parody names)**
* No real names and no real faces, to avoid Roblox takedowns
* Each name changes a word or a sound so fans still get the joke (Kai Cenat becomes Ky Senate, MrBeast becomes MrFeast)
* Characters use a cartoon look

**Content rules**
* No gambling themes (Roblox is strict about this and players are young)
* Jokes about size or looks stay friendly and match how the creator jokes about themselves
* Political streamers are left out to keep the game neutral

**Roles:** Rushdown, Bruiser, Tank, Zoner, Summoner, Trickster, Support, Duelist

**Launch roster (decided):** IGoZoom (IShowSpeed) and Ky Senate (Kai Cenat)

**Suggested update order**
1. AMP pack: Fanoom, Duke Tennis
2. YouTube legends: MrFeast, PewPewPie
3. Roblox pack: Flamango, CreekRaft
4. Shooters: TheToastedCashew, Jinxo
5. Tank pack: BriefcaseOh, Candler

**Future idea:** crew synergy bonuses, like a damage buff when two AMP characters are on the same team.

## 6. Progression (decided: Overwatch style)

The grind rewards mastery and cosmetics. Power comes from skill, so nobody pays or grinds for stronger characters.

**Streamer Mastery**
* Each streamer has their own mastery level from 1 to 50
* Mastery rises by playing that streamer in either mode
* Milestones unlock rewards for that streamer:
  * Level 5: emblem (player icon)
  * Level 10: spray
  * Level 15: name card
  * Level 20: voice line
  * Level 25: victory pose
  * Level 30: recolor skin
  * Level 40: title
  * Level 50: mastery skin, gold border, animated emblem

**Account level:** total level across every streamer. Unlocks general emblems, titles, and name card borders.

**Weekly challenges:** for example "Win 3 arena matches as Ky Senate" or "Defeat the island boss." Rewards coins and bonus XP.

**Profile card:** shows your emblem, title, name card, and top streamer mastery so other players see what you earned.

## 7. Money (decided: cosmetics and passes)

* **Shop:** skins, auras, kill effects, emotes for Robux or premium currency
* **Season Pass:** free track and paid track each season
* **2x Mastery XP pass**
* **VIP servers**
* Items are sold directly. No paid loot boxes or random paid rewards.

## 8. Tech setup

* **Rojo** so the team codes in VS Code and pushes to GitHub
* One ModuleScript per streamer holding their moves, damage, and cooldowns, so adding a character means adding one file
* One shared combat system for hitboxes, stuns, and blocking
* **ProfileStore** to save mastery, cosmetics, and coins
* Folders: `src/server`, `src/client`, `src/shared/Streamers`, `src/shared/Cosmetics`

## 9. Timeline (decided: small team, a few weeks)

* **Week 1:** Rojo setup, shared combat (M1, block, dash), IGoZoom fully playable
* **Week 2:** Ky Senate playable, arena mode, hype meter and ultimates
* **Week 3:** starter island with NPCs and one boss, mastery XP, data saving
* **Week 4:** profile and cosmetics UI, shop, playtesting, publish

## 10. Still open

* Team roles: who owns combat, maps, UI, and models and animations
* World theme (one idea: "Stream City," with islands themed after famous streams)
* Final move specs for launch characters: damage, cooldowns, animation notes
* Which characters come after launch, using the suggested order as a starting point
