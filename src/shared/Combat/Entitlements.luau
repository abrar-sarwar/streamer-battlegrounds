--!strict
-- Pure access rules for restricted characters (no Roblox APIs, unit-tested). The server is the only caller that
-- matters: AccessService publishes the result to the client for presentation.
local Entitlements = {}

export type Policy = {
	Public: boolean,
	Creator: boolean,
	StudioDefault: boolean,
	UserIds: { number },
	Events: { { StartsAt: number, EndsAt: number } },
}

export type Context = {
	UserId: number,
	CreatorUserId: number, -- 0 for group-owned experiences
	IsStudio: boolean,
	UnixTime: number,
	Override: boolean?, -- explicit session grant (true) or revoke (false); wins over everything
	GrantUntil: number?, -- temporary grant expiry (unix seconds)
}

function Entitlements.Allowed(policy: Policy?, c: Context): boolean
	if policy == nil then
		return true -- unrestricted character
	end
	if c.Override ~= nil then
		return c.Override
	end
	if policy.Public then
		return true
	end
	if c.IsStudio and policy.StudioDefault then
		return true
	end
	if policy.Creator and c.CreatorUserId > 0 and c.UserId == c.CreatorUserId then
		return true
	end
	if table.find(policy.UserIds, c.UserId) then
		return true
	end
	if c.GrantUntil and c.UnixTime < c.GrantUntil then
		return true
	end
	for _, e in policy.Events do
		if c.UnixTime >= e.StartsAt and c.UnixTime < e.EndsAt then
			return true
		end
	end
	return false
end

return Entitlements
