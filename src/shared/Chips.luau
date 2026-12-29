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

-- The sound of a pickup or a buff, by its name in CueTimes. `on` is when it plays: "flash" when the card triggers, "lit"
-- when it starts to work, "grow" with every step it gains; `from` is how much deeper the first step sounds than the
-- last. `rest` is the least time between two, for cards that trigger all the time.
Chips.SOUND = {
	antigen_tag = { on = "flash", volume = 0.9 },
	recycle = { on = "flash", volume = 0.7 },
	opsonin_shield = { on = "flash", volume = 0.6 },
	rapid_phagocytosis = { on = "flash", volume = 0.7 },
	memory_recall = { on = "flash", volume = 0.8 },
	hook_reload = { on = "flash", volume = 0.7 },
	point_blank_fury = { on = "flash", volume = 0.7 },
	body_check = { on = "flash", volume = 0.7 },
	evasive_reload = { on = "flash", volume = 0.7 },
	vortex_engulf = { on = "flash", volume = 0.6 },
	wall_hunter = { on = "flash", volume = 0.35 },
	blood_tether = { on = "flash", volume = 0.8 },
	adrenal_siphon = { on = "flash", volume = 0.35, rest = 0.25 },
	tissue_graft = { on = "flash", volume = 0.7 },
	flesh_shield = { on = "grow", volume = 0.7 },
	flesh_shield_block = { on = "flash", card = "flesh_shield", volume = 0.8 },
	germinal_poise = { on = "flash", volume = 0.7 },
	repair_conduit = { on = "flash", volume = 0.6, rest = 0.5 },
	most_wanted = { on = "flash", volume = 0.9 },
	engulfment_dash = { on = "flash", volume = 0.6 },
	ligand_beacon = { on = "lit", volume = 0.6 },
	giant_cell = { on = "grow", volume = 0.6, from = 1, to = 0.65 },
	combo_chamber = { on = "lit", volume = 0.5 },
	bloodlust_momentum = { on = "lit", volume = 0.9 },
	second_wind = { on = "lit", volume = 0.6 },
	affinity_maturation = { on = "grow", volume = 0.6, from = 0.67, to = 1 },
	untouched_focus = { on = "lit", volume = 0.6 },
	held_breath = { on = "lit", volume = 0.6 },
	savage_momentum = { on = "lit", volume = 0.8 },
	meat_grinder = { on = "grow", volume = 0.6, from = 0.7, to = 1 },
	tight_choke = { on = "lit", volume = 0.5 },
	chemotaxis = { on = "lit", volume = 0.35, rest = 6 },
} :: {
	[string]: {
		on: string,
		volume: number,
		card: string?,
		rest: number?,
		from: number?,
		to: number?,
	},
}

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

-- Whether a chip that went from one state to the next should be heard, and how fast its sound plays (never above 1).
function Chips.heard(id: string, before: State?, after: State?, now: number): (boolean, number)
	local sound = Chips.SOUND[id]
	if not sound or not after then
		return false, 1
	end
	if sound.on == "lit" then
		return Chips.show(after, now) and not Chips.show(before, now), 1
	elseif sound.on == "grow" and after.have > (if before then before.have else 0) then
		local from, to = sound.from or 1, sound.to or 1
		return true, from + (to - from) * math.clamp(after.have / after.need, 0, 1)
	end
	return false, 1
end

return Chips
