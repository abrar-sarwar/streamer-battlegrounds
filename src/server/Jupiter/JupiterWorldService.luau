--!strict
-- JUPITER 2011 -- THE FORGOTTEN EXPEDITION: the playable world, built procedurally (no meshes exist yet) under
-- Workspace.JupiterWorld at Config.World.Origin. Everything is anchored parts; decorative parts have collision,
-- queries and shadows off. Built in chunks (yielding) so it never freezes the server, and fully deterministic
-- (fixed seed) so every server gets the same planet. One Destroy() removes it all.
--
-- Layout relative to the origin O (landing pad). Players arrive facing -Z, the Cathedral is straight ahead:
--   Region 1 Landing Zone    (0, 0, 0)          radius 90
--   Region 2 Key Wastelands  (0, 0, -140..-640) x +-500
--   Region 3 Forgotten Colony(520, 0, -330)
--   Region 4 Key Cathedral   (0, 0, -900)       arena radius 200
--   Region 5 The Great Storm (-1700, 500, -1900) scenery only, unreachable
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Jupiter.JupiterEventConfig)
local Props = require("./Props")

local JupiterWorldService = {}

local o = Config.World.Origin
local O = Vector3.new(o.X, o.Y, o.Z)
JupiterWorldService.Origin = O

local function at(x: number, y: number, z: number): Vector3
	return O + Vector3.new(x, y, z)
end

-- Fixed points other systems rely on (world space).
JupiterWorldService.ArenaCenter = at(0, 0, -900)
JupiterWorldService.ArenaRadius = 200
JupiterWorldService.JoePerch = at(300, 175, -1190)
JupiterWorldService.StoryPoint = at(0, 0, -840) -- where Mateo kneels and writes in the dust
JupiterWorldService.SpectatorDeck = at(0, 120, 120)
JupiterWorldService.EnemySpawns = {} :: { Vector3 }
JupiterWorldService.Shelters = {} :: { Vector3 } -- safe-structure centres for The Final Expedition

local folder: Folder? = nil
local ready = false
local building = false

local budget = 0
local function pace(n: number?)
	budget += n or 1
	if budget >= 120 then
		budget = 0
		task.wait()
	end
end

local function sub(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- ───────────── regions ─────────────

local function buildGround(root: Folder)
	local g = sub(root, "Ground")
	Props.part(
		g,
		"Plain",
		Vector3.new(2200, 6, 1800),
		CFrame.new(at(0, -3, -600)),
		Color3.fromRGB(108, 46, 26),
		Enum.Material.Slate
	)
	-- darker dune bands break the flat colour and give scale cues
	local rng = Random.new(2011)
	for _ = 1, 40 do
		local w, l = rng:NextInteger(120, 420), rng:NextInteger(40, 120)
		Props.part(
			g,
			"Dune",
			Vector3.new(w, rng:NextNumber(1.5, 5), l),
			CFrame.new(at(rng:NextInteger(-1000, 1000), 0.2, rng:NextInteger(-1400, 200)))
				* CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			Color3.fromRGB(
				rng:NextInteger(80, 140),
				rng:NextInteger(34, 56),
				rng:NextInteger(18, 30)
			),
			Enum.Material.Sand,
			{ Deco = true }
		)
		pace()
	end
end

local function buildMountains(root: Folder)
	local m = sub(root, "Mountains")
	local rng = Random.new(77)
	-- dark ranges ringing the playable plain (the world edge reads as terrain, not a cliff)
	for i = 1, 70 do
		local side = i % 4
		local x, z
		if side == 0 then
			x, z = rng:NextInteger(-1500, 1500), rng:NextInteger(-1900, -1560)
		elseif side == 1 then
			x, z = rng:NextInteger(-1500, -1120), rng:NextInteger(-1600, 420)
		elseif side == 2 then
			x, z = rng:NextInteger(1120, 1500), rng:NextInteger(-1600, 420)
		else
			x, z = rng:NextInteger(-1300, 1300), rng:NextInteger(330, 560)
		end
		local h = rng:NextInteger(160, 520)
		local w = rng:NextInteger(120, 340)
		local p = Props.part(
			m,
			"Peak",
			Vector3.new(w, h, w * rng:NextNumber(0.7, 1.3)),
			CFrame.new(at(x, h / 2 - 8, z))
				* CFrame.Angles(
					rng:NextNumber(-0.08, 0.08),
					rng:NextNumber(0, math.pi),
					rng:NextNumber(-0.08, 0.08)
				),
			Color3.fromRGB(
				rng:NextInteger(26, 44),
				rng:NextInteger(18, 28),
				rng:NextInteger(20, 32)
			),
			Enum.Material.Basalt,
			{ Deco = true }
		)
		p.CanCollide = true -- they are the boundary
		pace()
	end
	-- invisible walls inside the ring so nobody climbs or walks out past the playable plain
	local wallMat = { Transparency = 1, Collide = true, Deco = false } :: any
	for _, w in
		{
			{ Vector3.new(2300, 600, 4), at(0, 280, 310) },
			{ Vector3.new(2300, 600, 4), at(0, 280, -1510) },
			{ Vector3.new(4, 600, 1900), at(-1110, 280, -600) },
			{ Vector3.new(4, 600, 1900), at(1110, 280, -600) },
		}
	do
		Props.part(
			m,
			"BoundaryWall",
			w[1],
			CFrame.new(w[2]),
			Color3.new(0, 0, 0),
			Enum.Material.SmoothPlastic,
			wallMat
		)
	end
end

local function buildCraters(root: Folder)
	local c = sub(root, "Craters")
	local rng = Random.new(5)
	for _ = 1, 14 do
		local r = rng:NextInteger(25, 90)
		local pos = at(rng:NextInteger(-800, 800), 0.15, rng:NextInteger(-800, -120))
		if
			(pos - JupiterWorldService.ArenaCenter).Magnitude > 260
			and (pos - O).Magnitude > 140
		then
			local flat = CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90))
			Props.part(
				c,
				"Crater",
				Vector3.new(0.4, r * 2, r * 2),
				flat,
				Color3.fromRGB(34, 18, 14),
				Enum.Material.Basalt,
				{ Shape = Enum.PartType.Cylinder, Deco = true }
			)
			Props.part(
				c,
				"Rim",
				Vector3.new(0.5, r * 2.5, r * 2.5),
				flat * CFrame.new(-0.05, 0, 0),
				Color3.fromRGB(92, 40, 24),
				Enum.Material.Slate,
				{ Shape = Enum.PartType.Cylinder, Deco = true }
			)
			pace()
		end
	end
end

local function buildLanding(root: Folder)
	local l = sub(root, "Region1_LandingZone")
	Props.part(
		l,
		"LandingPad",
		Vector3.new(180, 2, 180),
		CFrame.new(at(0, 1, 0)),
		Color3.fromRGB(46, 46, 52),
		Enum.Material.DiamondPlate,
		{ Shape = Enum.PartType.Cylinder, Collide = true }
	)
	l:FindFirstChild("LandingPad").CFrame = CFrame.new(at(0, 1, 0))
		* CFrame.Angles(0, 0, math.rad(90))
	Props.symbol(l, at(0, 2.2, 0), 40)
	for i = 1, 3 do
		local a = math.rad(i * 120 + 30)
		Props.commTower(l, at(math.cos(a) * 110, 0, math.sin(a) * 110), (i - 2) * 9, 60 + i * 12)
	end
	-- defensive line: sandbag-style barricades and floodlights facing the wastelands
	for i = -4, 4 do
		local pos = at(i * 24, 4, -105 - math.abs(i) * 4)
		Props.part(
			l,
			"Barricade",
			Vector3.new(18, 8, 6),
			CFrame.new(pos) * CFrame.Angles(0, math.rad(i * 3), 0),
			Color3.fromRGB(86, 76, 62),
			Enum.Material.Concrete
		)
		if i % 2 == 0 then
			local lamp = Props.part(
				l,
				"FloodLight",
				Vector3.new(3, 3, 3),
				CFrame.new(pos + Vector3.new(0, 10, 0)),
				Color3.fromRGB(255, 230, 190),
				nil,
				{ Neon = true, Deco = true }
			)
			local pl = Instance.new("PointLight")
			pl.Range = 55
			pl.Brightness = 1.5
			pl.Color = Color3.fromRGB(255, 220, 170)
			pl.Parent = lamp
		end
		pace()
	end
	local rng = Random.new(11)
	for _ = 1, 10 do
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(55, 85)
		Props.crate(
			l,
			CFrame.new(at(math.cos(a) * r, 3, math.sin(a) * r)) * CFrame.Angles(0, a, 0),
			Vector3.new(rng:NextInteger(4, 8), rng:NextInteger(4, 7), rng:NextInteger(4, 8))
		)
	end
	Props.terminal(
		l,
		CFrame.new(at(-30, 4, -60)) * CFrame.Angles(0, math.rad(25), 0),
		"EXPEDITION RELAY\nSIGNAL LOST 2011\nDO NOT ANSWER THE KEYS"
	)
	-- spectator deck: a railed platform above the pad where fallen players watch until the next recovery window
	local deck = JupiterWorldService.SpectatorDeck
	Props.part(
		l,
		"SpectatorDeck",
		Vector3.new(60, 2, 60),
		CFrame.new(deck - Vector3.new(0, 1, 0)),
		Color3.fromRGB(40, 40, 48),
		Enum.Material.DiamondPlate
	)
	for _, off in
		{
			Vector3.new(30, 3, 0),
			Vector3.new(-30, 3, 0),
			Vector3.new(0, 3, 30),
			Vector3.new(0, 3, -30),
		}
	do
		local horizontal = off.X ~= 0
		Props.part(
			l,
			"DeckRail",
			if horizontal then Vector3.new(1, 6, 60) else Vector3.new(60, 6, 1),
			CFrame.new(deck + off),
			Props.GOLD,
			Enum.Material.Metal,
			{ Transparency = 0.4 }
		)
	end
	-- broken spacecraft of the first expedition, nose-down in the dunes
	local wreck = sub(l, "Wreck")
	local wcf = CFrame.new(at(-150, 14, -40))
		* CFrame.Angles(math.rad(14), math.rad(30), math.rad(8))
	Props.part(
		wreck,
		"Hull",
		Vector3.new(26, 22, 90),
		wcf,
		Color3.fromRGB(70, 70, 76),
		Enum.Material.Metal
	)
	Props.part(
		wreck,
		"Nose",
		Vector3.new(18, 16, 24),
		wcf * CFrame.new(0, 0, -52) * CFrame.Angles(math.rad(-12), 0, 0),
		Color3.fromRGB(60, 60, 66),
		Enum.Material.Metal
	)
	Props.part(
		wreck,
		"Wing",
		Vector3.new(70, 3, 28),
		wcf * CFrame.new(0, -4, 14) * CFrame.Angles(0, 0, math.rad(12)),
		Color3.fromRGB(54, 54, 60),
		Enum.Material.Metal
	)
	table.insert(JupiterWorldService.EnemySpawns, at(-90, 4, -150))
	table.insert(JupiterWorldService.EnemySpawns, at(90, 4, -150))
end

local function buildWastelands(root: Folder)
	local w = sub(root, "Region2_KeyWastelands")
	local rng = Random.new(2)
	for i = 1, 75 do
		local pos = at(rng:NextInteger(-520, 520), 0, rng:NextInteger(-640, -150))
		if (pos - JupiterWorldService.ArenaCenter).Magnitude > 230 then
			local scale = rng:NextNumber(0.8, 3.6)
			-- keys driven into the ground at crooked angles
			Props.key(
				w,
				"BuriedKey",
				CFrame.new(pos + Vector3.new(0, 3 * scale, 0))
					* CFrame.Angles(
						rng:NextNumber(-0.5, 0.5),
						rng:NextNumber(0, 6.28),
						rng:NextNumber(-0.5, 0.5)
					),
				scale,
				scale > 2.6
			)
		end
		if i % 3 == 0 then
			Props.helmet(
				w,
				CFrame.new(at(rng:NextInteger(-500, 500), 1.2, rng:NextInteger(-640, -150)))
					* CFrame.Angles(0, rng:NextNumber(0, 6.28), rng:NextNumber(-0.3, 0.3)),
				rng:NextNumber(0.8, 1.4)
			)
		end
		pace(2)
	end
	for _ = 1, 8 do
		local pos = at(rng:NextInteger(-450, 450), 0, rng:NextInteger(-600, -200))
		Props.part(
			w,
			"MetalStructure",
			Vector3.new(rng:NextInteger(8, 30), rng:NextInteger(20, 70), rng:NextInteger(8, 30)),
			CFrame.new(pos + Vector3.new(0, 20, 0))
				* CFrame.Angles(0, rng:NextNumber(0, 3), rng:NextNumber(-0.12, 0.12)),
			Color3.fromRGB(58, 56, 60),
			Enum.Material.CorrodedMetal
		)
		pace()
	end
	Props.symbol(w, at(-220, 0.3, -380), 28)
	Props.symbol(w, at(260, 0.3, -520), 22)
	-- key skeleton monuments (giant)
	for i = 1, 4 do
		Props.key(
			w,
			"GiantKey",
			CFrame.new(at(-380 + i * 190, 120, -480 - (i % 2) * 90))
				* CFrame.Angles(0, i, math.rad(i % 2 == 0 and 12 or -9)),
			22,
			true,
			Props.DARK_GOLD
		)
		pace(6)
	end
	for _, p in
		{
			at(-300, 3, -300),
			at(0, 3, -330),
			at(300, 3, -300),
			at(-200, 3, -520),
			at(200, 3, -520),
			at(0, 3, -600),
		}
	do
		table.insert(JupiterWorldService.EnemySpawns, p)
	end
end

local function buildColony(root: Folder)
	local c = sub(root, "Region3_ForgottenColony")
	local cx, cz = 520, -330
	local rng = Random.new(3)
	local notes = {
		"LOG 03: the first key came\nup through the floor.\nIt was warm.",
		"LOG 09: Okonkwo says the keys\nhum at night. We are not\nsleeping.",
		"LOG 14: it is not the planet.\nSomeone is on the other end\nof the keys.",
		"LOG 21: the suits are\nwalking. Nobody is in them.",
		"LAST LOG: if you land here,\nleave. He is already\nwaiting at the cathedral.",
	}
	for i = 1, 9 do
		local a = (i / 9) * math.pi * 2
		local r = if i == 1 then 0 else 110
		local pos = at(cx + math.cos(a) * r, 0, cz + math.sin(a) * r)
		local w, d, h = rng:NextInteger(26, 44), rng:NextInteger(22, 38), rng:NextInteger(16, 30)
		local b = sub(c, "Building" .. i)
		local rot = CFrame.new(pos) * CFrame.Angles(0, a + math.pi / 2, 0)
		Props.part(
			b,
			"Floor",
			Vector3.new(w, 1, d),
			rot * CFrame.new(0, 0.5, 0),
			Color3.fromRGB(70, 68, 70),
			Enum.Material.Concrete
		)
		-- three walls, a missing quarter of roof: ruined, with a way in
		Props.part(
			b,
			"WallBack",
			Vector3.new(w, h, 1.5),
			rot * CFrame.new(0, h / 2, d / 2),
			Color3.fromRGB(104, 98, 92),
			Enum.Material.Concrete
		)
		Props.part(
			b,
			"WallL",
			Vector3.new(1.5, h * rng:NextNumber(0.5, 1), d),
			rot * CFrame.new(-w / 2, h / 4, 0),
			Color3.fromRGB(104, 98, 92),
			Enum.Material.Concrete
		)
		Props.part(
			b,
			"WallR",
			Vector3.new(1.5, h, d * 0.6),
			rot * CFrame.new(w / 2, h / 2, d * 0.2),
			Color3.fromRGB(96, 90, 86),
			Enum.Material.Concrete
		)
		Props.part(
			b,
			"Roof",
			Vector3.new(w * 0.55, 1.2, d),
			rot
				* CFrame.new(-w * 0.22, h, 0)
				* CFrame.Angles(0, 0, math.rad(rng:NextInteger(-8, 8))),
			Color3.fromRGB(64, 62, 66),
			Enum.Material.Metal
		)
		if i <= #notes then
			Props.terminal(
				b,
				rot * CFrame.new(0, 3.5, d / 2 - 1.6) * CFrame.Angles(0, math.pi, 0),
				notes[i]
			)
		end
		if i % 2 == 0 then
			Props.key(
				b,
				"KeyThroughWall",
				rot * CFrame.new(w / 3, h / 2, 0) * CFrame.Angles(0, 0, math.rad(80)),
				2.4,
				false
			)
		end
		pace(3)
	end
	Props.symbol(c, at(cx, 0.3, cz + 40), 30)
	for _, p in { at(cx - 60, 3, cz + 80), at(cx + 80, 3, cz - 60), at(cx, 3, cz - 120) } do
		table.insert(JupiterWorldService.EnemySpawns, p)
	end
end

local function buildCathedral(root: Folder)
	local k = sub(root, "Region4_KeyCathedral")
	local A = JupiterWorldService.ArenaCenter
	-- arena floor: black stone disc with a glowing gold ring and the sigil in the middle
	local flat = CFrame.new(A + Vector3.new(0, 1, 0)) * CFrame.Angles(0, 0, math.rad(90))
	Props.part(
		k,
		"ArenaFloor",
		Vector3.new(2, 420, 420),
		flat,
		Props.STONE,
		Enum.Material.Basalt,
		{ Shape = Enum.PartType.Cylinder, Collide = true }
	)
	Props.part(
		k,
		"ArenaRing",
		Vector3.new(0.4, 400, 400),
		flat * CFrame.new(-1.15, 0, 0),
		Props.GOLD,
		nil,
		{ Shape = Enum.PartType.Cylinder, Neon = true, Deco = true }
	)
	Props.part(
		k,
		"ArenaInlay",
		Vector3.new(0.5, 392, 392),
		flat * CFrame.new(-1.2, 0, 0),
		Props.STONE,
		Enum.Material.Basalt,
		{ Shape = Enum.PartType.Cylinder, Deco = true }
	)
	Props.symbol(k, A + Vector3.new(0, 2.3, 0), 70)
	-- an impossibly large colonnade: columns built for something bigger than a person
	local n = 14
	for i = 0, n - 1 do
		local a = (i / n) * math.pi * 2
		local p = A + Vector3.new(math.cos(a) * 250, 0, math.sin(a) * 250)
		if not (math.abs(p.X - A.X) < 55 and p.Z > A.Z) then -- leave the south side open as the entrance
			local cf = CFrame.new(p + Vector3.new(0, 150, 0)) * CFrame.Angles(0, -a, 0)
			Props.part(k, "Column", Vector3.new(34, 300, 34), cf, Props.STONE, Enum.Material.Basalt)
			Props.part(
				k,
				"ColumnBand",
				Vector3.new(36, 6, 36),
				cf * CFrame.new(0, -90, 0),
				Props.GOLD,
				Enum.Material.Metal,
				{ Deco = true }
			)
			Props.part(
				k,
				"ColumnBand",
				Vector3.new(36, 6, 36),
				cf * CFrame.new(0, 90, 0),
				Props.GOLD,
				Enum.Material.Metal,
				{ Deco = true }
			)
			Props.key(
				k,
				"ColumnKey",
				cf * CFrame.new(0, 90, -22) * CFrame.Angles(0, 0, math.pi),
				5,
				false
			)
			pace(8)
		end
	end
	-- gigantic keys as arches behind the arena (the cathedral proper) and the main doors
	for i = -2, 2 do
		local base = A + Vector3.new(i * 90, 0, -255)
		Props.key(
			k,
			"ArchKey",
			CFrame.new(base + Vector3.new(0, 200, 0)) * CFrame.Angles(0, 0, math.rad(i * 3)),
			48,
			true,
			Props.DARK_GOLD
		)
		pace(6)
	end
	Props.part(
		k,
		"BackWall",
		Vector3.new(560, 260, 24),
		CFrame.new(A + Vector3.new(0, 130, -300)),
		Props.STONE,
		Enum.Material.Basalt
	)
	Props.part(
		k,
		"Roofbeam",
		Vector3.new(560, 18, 60),
		CFrame.new(A + Vector3.new(0, 290, -250)),
		Props.STONE,
		Enum.Material.Basalt,
		{ Deco = true }
	)
	-- stairs up from the wastelands to the arena
	for s = 0, 5 do
		Props.part(
			k,
			"Step",
			Vector3.new(160, 1.2, 12),
			CFrame.new(A + Vector3.new(0, 0.6 + s * 0.2, 235 + (5 - s) * 12)),
			Props.STONE,
			Enum.Material.Basalt
		)
	end
	-- four shelters for The Final Expedition: walled, roofed alcoves at the arena rim, open toward the centre
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		local c = A + Vector3.new(math.cos(a) * 150, 0, math.sin(a) * 150)
		local face = CFrame.lookAt(c, A)
		local s = sub(k, "Shelter" .. (i + 1))
		Props.part(
			s,
			"Roof",
			Vector3.new(34, 3, 30),
			face * CFrame.new(0, 24, 0),
			Color3.fromRGB(60, 56, 70),
			Enum.Material.Metal
		)
		Props.part(
			s,
			"WallL",
			Vector3.new(3, 24, 30),
			face * CFrame.new(-16, 12, 0),
			Color3.fromRGB(60, 56, 70),
			Enum.Material.Metal
		)
		Props.part(
			s,
			"WallR",
			Vector3.new(3, 24, 30),
			face * CFrame.new(16, 12, 0),
			Color3.fromRGB(60, 56, 70),
			Enum.Material.Metal
		)
		Props.part(
			s,
			"WallBack",
			Vector3.new(34, 24, 3),
			face * CFrame.new(0, 12, 15),
			Color3.fromRGB(60, 56, 70),
			Enum.Material.Metal
		)
		local beacon = Props.part(
			s,
			"ShelterBeacon",
			Vector3.new(4, 4, 4),
			face * CFrame.new(0, 28, 0),
			Color3.fromRGB(120, 255, 200),
			nil,
			{ Shape = Enum.PartType.Ball, Neon = true, Deco = true }
		)
		local pl = Instance.new("PointLight")
		pl.Color = Color3.fromRGB(120, 255, 200)
		pl.Range = 40
		pl.Parent = beacon
		s:SetAttribute("Center", c + Vector3.new(0, 4, 0))
		s:SetAttribute("Radius", 15)
		CollectionService:AddTag(s, "JupiterShelter")
		table.insert(JupiterWorldService.Shelters, c + Vector3.new(0, 4, 0))
	end
	-- Joe's perch: a lone spire on the cathedral's eastern flank
	local P = JupiterWorldService.JoePerch
	Props.part(
		k,
		"PerchSpire",
		Vector3.new(26, P.Y - O.Y, 26),
		CFrame.new(Vector3.new(P.X, O.Y + (P.Y - O.Y) / 2 - 2, P.Z)),
		Props.STONE,
		Enum.Material.Basalt
	)
	Props.part(
		k,
		"PerchPlatform",
		Vector3.new(44, 3, 44),
		CFrame.new(P - Vector3.new(0, 1.5, 0)),
		Props.STONE,
		Enum.Material.Basalt
	)
	Props.symbol(k, P + Vector3.new(0, 0.3, 0), 14)
end

local function buildSky(root: Folder)
	local s = sub(root, "Sky")
	local rng = Random.new(9)
	-- layered cloud decks and floating rocks give planetary scale
	for i, y in { 380, 620, 900 } do
		for _ = 1, 9 do
			Props.part(
				s,
				"CloudDeck" .. i,
				Vector3.new(
					rng:NextInteger(500, 1100),
					rng:NextInteger(8, 22),
					rng:NextInteger(300, 700)
				),
				CFrame.new(
					at(
						rng:NextInteger(-1800, 1800),
						y + rng:NextInteger(-40, 40),
						rng:NextInteger(-2200, 500)
					)
				) * CFrame.Angles(0, rng:NextNumber(0, 3), 0),
				Color3.fromRGB(
					rng:NextInteger(150, 220),
					rng:NextInteger(50, 90),
					rng:NextInteger(30, 50)
				),
				Enum.Material.SmoothPlastic,
				{ Deco = true, Transparency = 0.55 + i * 0.1 }
			)
			pace()
		end
	end
	for _ = 1, 28 do
		local sz = rng:NextInteger(18, 90)
		Props.part(
			s,
			"FloatingRock",
			Vector3.new(sz, sz * rng:NextNumber(0.4, 0.9), sz * rng:NextNumber(0.6, 1.1)),
			CFrame.new(
				at(
					rng:NextInteger(-1000, 1000),
					rng:NextInteger(90, 420),
					rng:NextInteger(-1400, 150)
				)
			)
				* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), rng:NextNumber(0, 6)),
			Color3.fromRGB(46, 34, 32),
			Enum.Material.Basalt,
			{ Deco = true }
		)
		pace()
	end
	-- Region 5, the Great Storm: a swirl of banded discs with a red eye, far beyond the mountains
	local storm = sub(root, "Region5_GreatStorm")
	local C = at(-1700, 520, -1900)
	for i = 1, 14 do
		local r = 120 + i * 62
		local band = Props.part(
			storm,
			"StormBand",
			Vector3.new(6 + i, r * 2, r * 2),
			CFrame.new(C + Vector3.new(0, 0, 0))
				* CFrame.Angles(0, 0, math.rad(90))
				* CFrame.Angles(math.rad(i * 4), 0, 0),
			Color3.fromRGB(
				math.clamp(230 - i * 6, 90, 255),
				math.clamp(110 - i * 5, 30, 120),
				math.clamp(50 - i * 2, 10, 60)
			),
			Enum.Material.SmoothPlastic,
			{ Shape = Enum.PartType.Cylinder, Deco = true, Transparency = 0.35 + i * 0.03 }
		)
		Props.spin(band, (if i % 2 == 0 then 1 else -1) * (2 + i * 0.4))
	end
	local eye = Props.part(
		storm,
		"StormEye",
		Vector3.new(120, 120, 120),
		CFrame.new(C),
		Color3.fromRGB(255, 60, 30),
		nil,
		{ Shape = Enum.PartType.Ball, Neon = true, Deco = true }
	)
	local el = Instance.new("PointLight")
	el.Color = Color3.fromRGB(255, 80, 40)
	el.Range = 60
	el.Brightness = 3
	el.Parent = eye
	storm:SetAttribute("Center", C)
	-- dust storm emitters drifting across the wastelands
	local dust = sub(root, "Dust")
	for i = 1, 6 do
		local e = Props.part(
			dust,
			"DustSource",
			Vector3.new(220, 6, 220),
			CFrame.new(at(-500 + i * 190, 8, -150 - (i % 3) * 200)),
			Color3.new(0, 0, 0),
			nil,
			{ Transparency = 1, Deco = true }
		)
		local pe = Instance.new("ParticleEmitter")
		pe.Texture = "rbxasset://textures/particles/smoke_main.dds"
		pe.Color = ColorSequence.new(Color3.fromRGB(176, 92, 52))
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.65),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 30),
			NumberSequenceKeypoint.new(1, 90),
		})
		pe.Lifetime = NumberRange.new(6, 10)
		pe.Rate = 3
		pe.Speed = NumberRange.new(12, 20)
		pe.Rotation = NumberRange.new(0, 360)
		pe.EmissionDirection = Enum.NormalId.Right
		pe.Parent = e
	end
end

-- ───────────── public ─────────────

-- Builds the whole world (yields; call from a task). Safe to call again: it rebuilds from scratch.
function JupiterWorldService.Build()
	if building then
		return
	end
	JupiterWorldService.Destroy()
	building = true
	ready = false
	table.clear(JupiterWorldService.EnemySpawns)
	table.clear(JupiterWorldService.Shelters)
	local root = Instance.new("Folder")
	root.Name = Config.World.FolderName
	root.Parent = Workspace
	folder = root
	for _, f in
		{
			buildGround,
			buildMountains,
			buildCraters,
			buildLanding,
			buildWastelands,
			buildColony,
			buildCathedral,
			buildSky,
		}
	do
		f(root)
		task.wait()
	end
	building = false
	ready = folder == root
end

function JupiterWorldService.IsReady(): boolean
	return ready
end

-- Waits for the build to finish (bounded). Returns whether the world is usable.
function JupiterWorldService.WaitReady(timeout: number): boolean
	local t0 = os.clock()
	while not ready and os.clock() - t0 < timeout do
		task.wait(0.1)
	end
	return ready
end

function JupiterWorldService.Destroy()
	ready = false
	building = false
	if folder then
		folder:Destroy()
		folder = nil
	end
	local stale = Workspace:FindFirstChild(Config.World.FolderName)
	if stale then
		stale:Destroy()
	end
end

function JupiterWorldService.Folder(): Folder?
	return folder
end

-- Spawn spot for participant `index` on the landing pad (a ring around the centre; nobody inside anybody).
function JupiterWorldService.LandingCFrame(index: number): CFrame
	local a = index * 2.4
	local r = 10 + (index % 6) * 4
	local pos = O + Vector3.new(math.cos(a) * r, 5, math.sin(a) * r)
	return CFrame.lookAt(pos, O + Vector3.new(0, 5, -200))
end

-- Where participant `index` stands for the boss entrance: the southern rim of the arena, facing the Cathedral.
function JupiterWorldService.ArenaEntryCFrame(index: number): CFrame
	local col = (index - 1) % 6
	local row = math.floor((index - 1) / 6)
	local pos = JupiterWorldService.ArenaCenter + Vector3.new((col - 2.5) * 7, 5, 150 + row * 7)
	return CFrame.lookAt(pos, JupiterWorldService.ArenaCenter + Vector3.new(0, 5, -250))
end

function JupiterWorldService.FloorY(): number
	return O.Y - Config.Safety.BoundsFloorBelowOrigin
end

return JupiterWorldService
