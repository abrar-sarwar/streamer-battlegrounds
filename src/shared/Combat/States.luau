--!strict
-- Combat state machine permissions. Pure data, shared by server (authority) and client (UI hints only).
-- Moving/Sprinting are cosmetic locomotion on the client; the server tracks the combat states below.
local States = {}

export type State =
	"Idle"
	| "Attacking"
	| "Blocking"
	| "Dashing"
	| "Casting"
	| "Stunned"
	| "Ragdolled"
	| "Grabbed"
	| "Awakening"
	| "Cinematic"
	| "Dead"

export type Action = "M1" | "Block" | "Dash" | "Ability" | "Awaken" | "Recover" | "Sprint"

local allowed: { [string]: { [string]: boolean } } = {
	Idle = { M1 = true, Block = true, Dash = true, Ability = true, Awaken = true, Sprint = true },
	Attacking = {},
	Blocking = { Dash = true, Sprint = false },
	Dashing = {},
	Casting = {},
	Stunned = {},
	Ragdolled = { Recover = true },
	Grabbed = {},
	Awakening = {},
	Cinematic = {},
	Dead = {},
}

function States.Can(state: string, action: string): boolean
	local row = allowed[state]
	return row ~= nil and row[action] == true
end

-- States that interrupt any in-flight action when entered.
local interrupting = { Stunned = true, Ragdolled = true, Grabbed = true, Dead = true }
function States.Interrupts(state: string): boolean
	return interrupting[state] == true
end

return table.freeze(States)
