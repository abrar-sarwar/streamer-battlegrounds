--!strict
-- Registers every ability runner with CombatService. One module per ability under Abilities/<streamer>/.
local CombatService = require("../Combat/CombatService")

CombatService.RegisterAbility("speed_blitz", require("./ishow_speed/SpeedBlitz"))
CombatService.RegisterAbility("primal_bark", require("./ishow_speed/PrimalBark"))
CombatService.RegisterAbility("the_final_goal", require("./ishow_speed/TheFinalGoal"))
CombatService.RegisterAbility("backflip_breaker", require("./ishow_speed/BackflipBreaker"))
CombatService.RegisterAbility("around_the_world", require("./ishow_speed/AroundTheWorld"))
CombatService.RegisterAbility("reality_breaker", require("./ishow_speed/RealityBreaker"))
CombatService.RegisterAbility("world_cup", require("./ishow_speed/WorldCup"))
CombatService.RegisterAbility("beyond_the_limit", require("./ishow_speed/BeyondTheLimit"))

return {}
