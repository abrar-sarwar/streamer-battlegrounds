--!strict
-- Registers every ability runner with CombatService. One module per ability under Abilities/<streamer>/.
local CombatService = require("../Combat/CombatService")

CombatService.RegisterAbility("speed_blitz", require("./ishow_speed/SpeedBlitz"))
CombatService.RegisterAbility("primal_bark", require("./ishow_speed/PrimalBark"))

return {}
