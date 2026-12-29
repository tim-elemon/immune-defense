--!strict
-- The small status chips: which cards and perks have one, and what the server's "Chips" attribute means.
-- The server writes "id:have:need:until" for each (src/server/Status.luau); no Roblox calls, so Lune can test it.
local Chips = {}

-- A picture and a short word. A card that is missing here works all the time and only shows in the [V] list.
Chips.LOOK = {
	sticky_pseudopods = { "🕸️", "STICKY" },
	triage_splash = { "➕", "TRIAGE" },
	phagocytic_chain = { "🔗", "SPLIT" },
	cross_presentation = { "🎯", "CROSS" },
	mucus_trap = { "💧", "MUCUS" },
	vortex_engulf = { "🌊", "SURGE" },
	cytokine_echo = { "🔊", "ECHO" },
	repair_conduit = { "🔌", "CONDUIT" },
	antigen_tag = { "🧪", "ANTIGEN" },
	engulfment_dash = { "👣", "STRIDE" },
	complement_cascade = { "💥", "CASCADE" },
	giant_cell = { "🗿", "GIANT" },
	cytokine_storm = { "❄️", "STORM" },
	engulf = { "👄", "ENGULF" },
	combo_chamber = { "✌️", "COMBO" },
	bedside_manner = { "🛏️", "BEDSIDE" },
	opsonin_shield = { "🛡️", "SHIELD" },
	tissue_graft = { "🩹", "GRAFT" },
	ligand_beacon = { "📡", "BEACON" },
	swallow = { "🍽️", "FULL" },

	oxidative_burst = { "💥", "BURST" },
	netosis_anchor = { "⚓", "ANCHOR" },
	rapid_phagocytosis = { "🔄", "LAST TEN" },
	trap_overcharge = { "⚡", "SHOCK" },
	myeloperoxidase = { "🔥", "BURN" },
	bloodlust_momentum = { "🩸", "BLOODLUST" },
	sticky_webbing = { "🕸️", "WEB" },
	catalytic_reload = { "⏩", "CATALYST" },
	adrenal_siphon = { "💉", "SIPHON" },
	second_wind = { "💨", "WIND" },
	swarm_signal = { "🐝", "SWARM" },
	recycle = { "♻️", "RECYCLE" },
	body_check = { "💪", "CHECK" },
	chemotaxis = { "👃", "SCENT" },
	trap_jump = { "🦘", "JUMP" },
	blood_price = { "🩸", "PRICE" },
	live_wire = { "🧨", "WIRE" },

	affinity_maturation = { "📈", "AFFINITY" },
	memory_recall = { "🧠", "RECALL" },
	untouched_focus = { "👁️", "FOCUS" },
	evasive_reload = { "🔄", "EVADE" },
	chain_resonance = { "🔗", "CHAIN" },
	clonal_echo = { "🐌", "SLOW" },
	germinal_poise = { "⏳", "POISE" },
	crosslink_shot = { "🎯", "CROSSLINK" },
	pure_line = { "📏", "LONG" },
	endless_chain = { "♾️", "ENDLESS" },
	bank_shot = { "🎱", "BANK" },
	held_breath = { "🫁", "BREATH" },
	quickscope = { "⏱️", "QUICK" },
	antibody_spikes = { "📌", "SPIKES" },
	most_wanted = { "⭐", "WANTED" },
	airborne = { "🪂", "AIRBORNE" },

	blood_tether = { "🩸", "TETHER" },
	serrated_barb = { "🪝", "BARB" },
	double_lash = { "✌️", "LASH" },
	point_blank_fury = { "🎯", "FREE" },
	hook_reload = { "🔄", "RELOAD" },
	killer_slam = { "💥", "SLAM" },
	perforin_shrapnel = { "💣", "SHRAPNEL" },
	savage_momentum = { "🐾", "SAVAGE" },
	razor_reel = { "🪒", "RAZOR" },
	chain_hook = { "⛓️", "CHAIN" },
	meat_grinder = { "⚙️", "GRINDER" },
	flesh_shield = { "🛡️", "SKIN" },
	wall_hunter = { "🧗", "HUNTER" },
	tight_choke = { "🤏", "CHOKE" },
	throw = { "🤾", "THROW" },
	twin_hooks = { "🪝", "HOOKS" },
} :: { [string]: { string } }

export type State = { have: number, need: number, ends: number } -- `ends` is 0, or a time on the server's clock

function Chips.write(id: string, state: State): string
	return string.format("%s:%g:%g:%.1f", id, state.have, state.need, state.ends)
end

function Chips.read(text: string): { [string]: State }
	local out = {}
	for id, have, need, ends in string.gmatch(text, "([%w_]+):([%d%.]+):([%d%.]+):([%d%.]+)") do
		out[id] = {
			have = tonumber(have) :: number,
			need = tonumber(need) :: number,
			ends = tonumber(ends) :: number,
		}
	end
	return out
end

-- Whether it works right now, how far along it is (0 to 1), and the number to show.
function Chips.show(state: State?, now: number): (boolean, number, string)
	if not state then
		return false, 0, ""
	end
	local left = math.max(0, state.ends - now)
	if state.have == 0 then
		if state.ends == 0 then
			return false, 0, ""
		end
		return false, math.clamp(1 - left / state.need, 0, 1), tostring(math.ceil(left))
	end
	return state.ends > 0 or state.have >= state.need,
		math.clamp(state.have / state.need, 0, 1),
		if state.need > 1 then string.format("%g", state.have) else ""
end

return Chips
