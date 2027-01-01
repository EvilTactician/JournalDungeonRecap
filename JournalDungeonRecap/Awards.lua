-- The accolades. Everyone gets at least one positive one, and three at most, the last of them the only
-- negative one, if any. First comes the best in gold, silver or bronze; then what's rare, another in
-- gold or silver, what's uncommon, another in bronze, and what's common. The column's tooltip has all.

local R = JournalDungeonRecap

local MOST = 3

local function percent(share)
	return math.floor(share * 100 + 0.5) .. "%"
end

local function share(value, total)
	return total > 0 and value / total or 0
end

-----------------------------------------
-- In gold, silver or bronze, for each player who reaches one.
-- value(player, party): the level, 3 for gold, 2 or 1, or nil; and what for.

local function level(value, bronze, silver, gold)
	return value >= gold and 3 or value >= silver and 2 or value >= bronze and 1 or nil
end

-- For four who do damage besides a healer; with fewer each one's share is larger by itself.
local function damageLevel(value, party, bronze, silver, gold)
	local scale = 4 / max(1, party.fighters)
	return level(value, bronze * scale, silver * scale, gold * scale)
end

local LEVELS = {
	{ "I'm the Boss Now", function (player, party)
		local part = share(player.bossDamage or 0, party.bossDamage)
		return damageLevel(part, party, 0.30, 0.35, 0.40), percent(part) .. " of the boss damage"
	end },
	{ "Big Numbers", function (player, party)
		local part = share(player.damage, party.damage)
		return damageLevel(part, party, 0.33, 0.40, 0.50), percent(part) .. " of the damage"
	end },
	{ "Guardian", function (player, party)
		if player ~= party.tank or party.size < 3 then return end
		local part = share(player.taken, party.taken)
		return level(part, 0.60, 0.75, 0.85), "Took " .. percent(part) .. " of the damage"
	end },
	{ "Pocket Medic", function (player, party)
		if player ~= party.healer or player.healing == 0 or party.wipes > 0 then return end
		if party.deaths > 0 then return 1, "No wipes" end
		local rescues = player.rescues or 0
		if rescues < 3 then return 2, "No deaths" end
		return 3, "No deaths, " .. rescues .. " rescues"
	end },
	{ "Shush!", function (player, party)
		if player.interrupts < 5 then return end
		local part = share(player.interrupts, party.interrupts)
		local reached = level(part, 0.25, 0.45, 0.65)
		if reached == 3 and player.interrupts < 15 then reached = 2 end
		return reached, percent(part) .. " of the interrupts"
	end },
}

-----------------------------------------
-- The others go to the highest value(player, party) above zero, or to each when tied.
-- Rarest first. what for: text, or a function (player, party).

local function field(name, least)
	return function (player)
		local value = player[name] or 0
		return value >= (least or 1) and value or 0
	end
end

local function critChance(player)
	return (player.hits or 0) >= 50 and player.crits / player.hits or 0
end

local function meleeShare(player, party)
	return share(player.melee or 0, party.melee)
end

-- At least a whole health bar of it, or a few hits would do.
local function aBarOf(player, amount)
	return (player.health or 0) > 0 and (amount or 0) >= player.health
end

local RARE = {
	{ "Last One Standing", "Won with everyone else dead", field("lastStands") },
	{ "Clutch", function (player) return "Not healer: " .. player.rescues .. " rescues" end, function (player, party)
		return player ~= party.healer and field("rescues", 2)(player) or 0
	end },
	{ "Up You Get", "Most resurrections", field("resurrects") },
	{ "Accidental Tank", function (player, party) return "Took " .. percent(meleeShare(player, party)) .. " of the melee" end,
		function (player, party)
			local part = meleeShare(player, party)
			return party.tank and player ~= party.tank and part >= 0.15 and aBarOf(player, player.melee) and part or 0
		end },
	{ "Spare Bandages", function (player, party) return "Not healer: " .. percent(share(player.healing, party.healing)) .. " healing" end,
		function (player, party)
			local part = share(player.healing, party.healing)
			return party.healer and player ~= party.healer and part >= 0.15 and part or 0
		end },
	{ "Teacher's Pet", "No deaths", function (player, party)
		return player.deaths == 0 and party.deaths >= 3 and 1 or 0
	end },
	{ "Pet Project", function (player) return "Pet did " .. percent(player.petDamage / player.damage) .. " of it" end,
		function (player)
			local part = share(player.petDamage or 0, player.damage)
			return part >= 0.40 and part or 0
		end },
	{ "The Last Word", "Most killing blows on bosses", field("bossKills", 2) },
}

local UNCOMMON = {
	{ "Sheepdog", "Most crowd control", field("control", 2) },
	{ "Cleanup Crew", "Most dispels", field("dispels", 2) },
	{ "On the Pull", "Not tank: Most pulls", function (player, party)
		return party.tank and player ~= party.tank and player.pulls >= 3 and player.pulls or 0
	end },
	{ "Untouchable", "Least damage taken, no deaths", function (player, party)
		return party.size > 2 and player ~= party.tank and player.deaths == 0 and 1 / (player.taken + 1) or 0
	end },
	{ "Loaded Dice", function (player) return "Best crit chance, " .. percent(critChance(player)) end, critChance },
}

local COMMON = {
	{ "Well Prepared", "Most elixirs and food buffs", field("prepared", 2) },
	{ "Buff Dispenser", "Most buffs cast", field("buffs", 3) },
	{ "Walking Apothecary", "Most potions used", field("potions", 2) },
	{ "Critical Roll", function (player) return "Most crits, " .. R.Number(player.crits) end, field("crits", 10) },
	{ "Loot Goblin", "Most drops", function (player) return #player.loot end },
	{ "Kill Stealer", "Most killing blows", field("kills", 5) },
	{ "Big Hitter", function (player)
		return "Biggest hit, " .. R.Number(player.biggest) .. (player.biggestSpell and (" " .. player.biggestSpell) or "")
	end, field("biggest") },
}

local function isFighter(player, party)
	return player ~= party.tank and player ~= party.healer
end

local function othersMelee(player, party)
	return player == party.tank and party.melee > 0 and 1 - meleeShare(player, party) or 0
end

local function satOut(player)
	local fights = (player.fought or 0) + (player.sat or 0)
	return fights >= 8 and player.sat / fights or 0
end

local function missed(player)
	return (player.strikes or 0) >= 50 and player.misses / player.strikes or 0
end

local function wasted(player)
	return share(player.overheal, player.healing + player.overheal)
end

-- The tank's would drown out everyone else's.
local function fireShare(player, party)
	return player ~= party.tank and share(player.fire or 0, party.fire) or 0
end

local NEGATIVE = {
	{ "Leeroy Jenkins", "Not tank: Pulled a boss", function (player, party)
		return party.tank and player ~= party.tank and player.bossPulls or 0
	end },
	{ "Unimposing", function (player, party) return "Others took " .. percent(othersMelee(player, party)) .. " of melee" end,
		function (player, party)
			local part = othersMelee(player, party)
			return part > 0.5 and part or 0
		end },
	{ "AFK", function (player) return "Sat out " .. percent(satOut(player)) .. " of the fights" end, function (player, party)
		local part = player ~= party.healer and satOut(player) or 0
		return part > 0.25 and part or 0
	end },
	{ "Forgot the Potion", function (player) return player.deaths .. " deaths, no potions" end, function (player)
		return player.potions == 0 and player.deaths >= 2 and player.deaths or 0
	end },
	{ "Low Mileage", function (player) return "Out of mana " .. player.dry .. " times" end, field("dry", 2) },
	{ "Swing and a Miss", function (player) return percent(missed(player)) .. " of attacks missed" end, function (player)
		local part = missed(player)
		return part > 0.08 and part or 0
	end },
	{ "Mind the Gap", "Most falling damage", function (player)
		return (player.fell or 0) > 0 and player.fell >= (player.health or 0) / 4 and player.fell or 0
	end },
	{ "Stood in the Fire", "Most spell and fire damage", function (player, party)
		local part = fireShare(player, party)
		return party.tank and part >= 0.40 and aBarOf(player, player.fire) and part or 0
	end },
	{ "Undergeared", function (player, party) return "Lowest damage, " .. percent(share(player.damage, party.damage)) end,
		function (player, party)
			if party.damagers < 2 or not isFighter(player, party) then return 0 end
			local part = share(player.damage, party.damage)
			return part < 0.75 / party.fighters and 1 - part or 0
		end },
	{ "Floor Inspector", "Most deaths", field("deaths", 2) },
	{ "Overachiever", function (player) return percent(wasted(player)) .. " of healing wasted" end, function (player, party)
		local part = player == party.healer and wasted(player) or 0
		return part > 0.40 and part or 0
	end },
	{ "Cursed by the Dice", "No drops at all", function (player, party)
		return #player.loot == 0 and party.drops >= 3 and 1 or 0
	end },
}

-- rank: when its turn is, for the positive ones.
local function handOut(list, party, awards, kind, rank)
	for _, award in ipairs(awards) do
		local best = 0
		for _, player in ipairs(list) do best = max(best, award[3](player, party)) end
		for _, player in ipairs(list) do
			if best > 0 and award[3](player, party) == best then
				local why = award[2]
				table.insert(player[kind], { award[1], type(why) == "function" and why(player, party) or why, kind, rank })
			end
		end
	end
end

local KINDS = { "bronze", "silver", "gold" }

local RANK = { rare = 1, levels = { 4, 2, 2 }, uncommon = 3, common = 5 }

-- The three to show. levels, plain and bad are all a player has, best and rarest first.
local function pick(player)
	local levels, plain, bad = player.levels, player.plain, player.bad
	if #levels + #plain == 0 then plain[1] = { "Moral Support", "Was there for everyone", "plain", RANK.common } end
	local room = MOST - (bad[1] and 1 or 0)
	local few, ordinary = min(#levels, 1), 0
	while few + ordinary < room do
		local one, other = levels[few + 1], plain[ordinary + 1]
		if one and (not other or RANK.levels[one[4]] < other[4]) then
			few = few + 1
		elseif other then
			ordinary = ordinary + 1
		else
			break
		end
	end
	for i = 1, few do table.insert(player.awards, levels[i]) end
	for i = 1, ordinary do table.insert(player.awards, plain[i]) end
	table.insert(player.awards, bad[1])
	for _, awards in ipairs({ levels, plain, bad }) do
		for _, award in ipairs(awards) do table.insert(player.earned, award) end
	end
end

-- The players to show, five at most: tank, healer, then damage, the busiest first. Each gets
-- loot (its drops), awards ({ name, why, kind }, those shown) and earned (all of them), on a view of the
-- player's record: the record itself is saved, and shouldn't carry them.
function R.Party(run)
	local list, party = {}, { drops = 0, deaths = 0, wipes = run.wipes, damage = 0, bossDamage = 0, healing = 0, taken = 0,
		interrupts = 0, melee = 0, fire = 0, damagers = 0 }
	for _, player in pairs(run.players) do
		if player.name then
			list[#list + 1] = setmetatable({ loot = {}, awards = {}, earned = {}, levels = {}, plain = {}, bad = {},
				work = player.damage + player.healing + player.taken }, { __index = player })
		end
	end
	table.sort(list, function (a, b)
		if a.work ~= b.work then return a.work > b.work end
		return a.name < b.name
	end)
	while #list > 5 do table.remove(list) end

	for _, player in ipairs(list) do
		for _, drop in ipairs(run.drops) do
			if drop.name == player.name then table.insert(player.loot, drop) end
		end
		party.drops = party.drops + #player.loot
		if player.role == "TANK" and not party.tank then party.tank = player end
		if player.role == "HEALER" and not party.healer then party.healer = player end
		for _, name in ipairs({ "deaths", "damage", "bossDamage", "healing", "taken", "interrupts", "melee" }) do
			party[name] = party[name] + (player[name] or 0)
		end
	end
	party.size = #list
	party.fighters = #list - (party.healer and 1 or 0)
	for _, player in ipairs(list) do
		if player ~= party.tank then party.fire = party.fire + (player.fire or 0) end
		if isFighter(player, party) then party.damagers = party.damagers + 1 end
	end

	if #list > 1 then
		for _, award in ipairs(LEVELS) do
			for _, player in ipairs(list) do
				local reached, why = award[2](player, party)
				if reached then table.insert(player.levels, { award[1], why, KINDS[reached], reached, #player.levels }) end
			end
		end
		handOut(list, party, RARE, "plain", RANK.rare)
		handOut(list, party, UNCOMMON, "plain", RANK.uncommon)
		handOut(list, party, COMMON, "plain", RANK.common)
		handOut(list, party, NEGATIVE, "bad")
		for _, player in ipairs(list) do
			table.sort(player.levels, function (a, b)
				if a[4] ~= b[4] then return a[4] > b[4] end
				return a[5] < b[5]
			end)
			pick(player)
		end
	elseif list[1] then
		list[1].awards[1] = { "One-Player Army", "Did it alone", "plain" }
		list[1].earned[1] = list[1].awards[1]
	end

	local rank = { TANK = 1, HEALER = 2, DAMAGER = 3 }
	table.sort(list, function (a, b)
		local ra, rb = rank[a.role] or 3, rank[b.role] or 3
		if ra ~= rb then return ra < rb end
		if a.work ~= b.work then return a.work > b.work end
		return a.name < b.name
	end)
	return list, party
end
