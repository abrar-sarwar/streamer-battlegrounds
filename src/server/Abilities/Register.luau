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

-- CaseOh
CombatService.RegisterAbility("earthquake", require("./caseoh/Earthquake"))
CombatService.RegisterAbility("youre_banned", require("./caseoh/YouAreBanned"))
CombatService.RegisterAbility("lego_brick", require("./caseoh/LegoBrick"))
CombatService.RegisterAbility("perfect_impact", require("./caseoh/PerfectImpact"))
CombatService.RegisterAbility("i_got_a_gun", require("./caseoh/IGotAGun"))
CombatService.RegisterAbility("the_cow", require("./caseoh/TheCow"))
CombatService.RegisterAbility("avalanche", require("./caseoh/Avalanche"))
CombatService.RegisterAbility("midnight_snack", require("./caseoh/MidnightSnack"))

-- Joe
CombatService.RegisterAbility("type_in_chat", require("./joe/TypeInChat"))
CombatService.RegisterAbility("hello", require("./joe/Hello"))
CombatService.RegisterAbility("the_smile", require("./joe/TheSmile"))
CombatService.RegisterAbility("the_keys", require("./joe/TheKeys"))
CombatService.RegisterAbility("i_have_the_keys", require("./joe/IHaveTheKeys"))
CombatService.RegisterAbility("false_reality", require("./joe/FalseReality"))
CombatService.RegisterAbility("forbidden_door", require("./joe/ForbiddenDoor"))
CombatService.RegisterAbility("the_confession", require("./joe/Confession"))

return {}
