--!strict
-- The comfort switches: player attributes with these names, and what each may be set to. The first value is the usual
-- one. The bed's panel offers them, the server checks and stores them, and they travel along to the match.
local Comfort = {}

export type Value = boolean | string
Comfort.VALUES = {
	ComfortStill = { false, true }, -- true holds the arena still, for the whole squad
	ComfortSmooth = { false, true }, -- true hides tight clusters of bumps
	ComfortNumbers = { "medium", "small", "large", "off" }, -- damage numbers
	ComfortBorder = { "thick", "thin" }, -- the flesh around the screen
} :: { [string]: { Value } }

function Comfort.allows(name: any, value: any): boolean
	local values = Comfort.VALUES[name]
	return values ~= nil and table.find(values, value) ~= nil
end

return Comfort
