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

-- Kai Cenat
CombatService.RegisterAbility("just_gimme_my_money", require("./kai_cenat/JustGimmeMyMoney"))
CombatService.RegisterAbility("wheres_your_proof", require("./kai_cenat/WheresYourProof"))
CombatService.RegisterAbility("thats_lapis", require("./kai_cenat/ThatsLapis"))
CombatService.RegisterAbility("broken_chair", require("./kai_cenat/BrokenChair"))
CombatService.RegisterAbility("firework_frenzy", require("./kai_cenat/FireworkFrenzy"))
CombatService.RegisterAbility("hundred_hour_marathon", require("./kai_cenat/HundredHourMarathon"))
CombatService.RegisterAbility("dance_domain", require("./kai_cenat/DanceDomain"))
CombatService.RegisterAbility("chat_clip_that", require("./kai_cenat/ChatClipThat"))

-- Cuffem
CombatService.RegisterAbility("gangsta_x3", require("./cuffem/GangstaX3"))
CombatService.RegisterAbility("soundboard", require("./cuffem/Soundboard"))
CombatService.RegisterAbility("deal_with_consequences", require("./cuffem/DealWithConsequences"))
CombatService.RegisterAbility("gangsta_talking", require("./cuffem/GangstaTalking"))
CombatService.RegisterAbility("river_monster", require("./cuffem/RiverMonster"))
CombatService.RegisterAbility("toxic_fart", require("./cuffem/ToxicFart"))
CombatService.RegisterAbility("papa_handsome", require("./cuffem/PapaHandsome"))
CombatService.RegisterAbility("gangsta_or_monsta", require("./cuffem/GangstaOrMonsta"))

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
