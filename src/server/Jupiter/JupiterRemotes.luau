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
folder.Parent = ReplicatedStorage

-- The folder also carries the current state as attributes (State, EndsAt) so a client that connects after the
-- last broadcast (late join, slow load) still reads the truth.
return { Event = event, Folder = folder }
