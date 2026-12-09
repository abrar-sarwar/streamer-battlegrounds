--!strict
-- Jupiter event remotes. ONE server -> client RemoteEvent. There is deliberately no client -> server remote:
-- the client can neither start the event nor report anything about it (developer commands go through chat and
-- are checked on the server).
--   "State"(stateName, endsAt?, info?)  every client: current event state, absolute end time (GetServerTimeNow)
--   "Milestone"(name)                   every client: ShipVisible | EnginesOn
--   "Fade"(toBlack: boolean, seconds)   participants: screen fade
--   "World"(onJupiter: boolean)         one player: switch the local atmosphere to / from Jupiter
--   "Notice"(text)                      one player: developer feedback line
--   "Reset"()                           every client: drop every overlay/lock (cleanup, always safe)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = Instance.new("Folder")
folder.Name = "JupiterRemotes"

local event = Instance.new("RemoteEvent")
event.Name = "Event"
event.Parent = folder
-- Second remote: server -> client combat presentation only (telegraphs, projectiles, spawns, boss effects).
--   "Telegraph"(shape "Circle"|"Line"|"Cone", origin, size, seconds, extra?)  ground warning, client draws it
--   "Projectile"(id, origin, direction, speed, life, kind)                    client animates, server judges hits
--   "Spawn"(position) / "Death"(position, variantId)                          emerge / break-apart effects
--   "Shake"(amount, seconds), "Flash"(seconds), "Boss"(kind, ...)             camera/screen/boss presentation
local fx = Instance.new("RemoteEvent")
fx.Name = "Fx"
fx.Parent = folder
folder.Parent = ReplicatedStorage

-- The folder also carries the current state as attributes (State, EndsAt) so a client that connects after the
-- last broadcast (late join, slow load) still reads the truth.
return { Event = event, Fx = fx, Folder = folder }
