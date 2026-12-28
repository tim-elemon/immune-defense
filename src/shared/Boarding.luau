--!strict
-- Who waits at a patient's bed, and for how long. Pure rules, so Lune can test them.
local Boarding = {}

Boarding.MAX = 4

-- Players who were already waiting keep their place; newcomers fill what is left.
function Boarding.roster<T>(waiting: { T }, onPad: { T }): { T }
	local list: { T } = {}
	for _, p in waiting do
		if table.find(onPad, p) then
			table.insert(list, p)
		end
	end
	for _, p in onPad do
		if #list < Boarding.MAX and not table.find(list, p) then
			table.insert(list, p)
		end
	end
	return list
end

-- Seconds left, or nil while nobody waits. 0 means: go.
function Boarding.tick(
	left: number?,
	count: number,
	dt: number,
	wait: number,
	fullWait: number
): number?
	if count == 0 then
		return nil
	end
	local now = if left then left - dt else wait
	if count >= Boarding.MAX then
		now = math.min(now, fullWait)
	end
	return math.max(0, now)
end

function Boarding.sign(count: number, left: number?): string
	if not left then
		return "Step up to enter"
	end
	return `{count}/{Boarding.MAX} · Entering patient in {math.ceil(left)}`
end

return Boarding
