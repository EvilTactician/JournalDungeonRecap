-- The accolades. Everyone gets at least one and at most three.
--
-- Each has a name, what it's for, and value(player, party): the highest one above zero wins it, a
-- tie goes to whoever did more damage. The first in the list are handed out first.

local R = JournalDungeonRecap

local MOST = 3

local function field(name, least)
	return function (player)
		local value = player[name] or 0
		return value >= (least or 1) and value or 0
	end
end

R.AWARDS = {
	{ "Big Numbers", "Most damage done", field("damage") },
	{ "Pocket Medic", "Most healing done", field("healing") },
	{ "Meat Shield", "Most damage taken", field("taken") },
	{ "Stood in the Fire", "Most damage taken, not the tank", function (player, party)
		return player ~= party.tank and player.taken or 0
	end },
	{ "Loot Goblin", "Most drops", function (player) return #player.loot end },
	{ "Cursed by the Dice", "No drops at all", function (player, party)
		return #player.loot == 0 and party.drops >= 3 and 1 or 0
	end },
	{ "Shush!", "Most interrupts", field("interrupts", 2) },
	{ "Sheepdog", "Most crowd control", field("control", 2) },
	{ "Critical Acclaim", function (player)
		return "Biggest hit, " .. R.Number(player.biggest) .. (player.biggestSpell and (" " .. player.biggestSpell) or "")
	end, field("biggest") },
	{ "Floor Inspector", "Most deaths", field("deaths", 2) },
	{ "Leeroy", "Most pulls that weren't the tank's", function (player, party)
		return player ~= party.tank and player.pulls >= 3 and player.pulls or 0
	end },
	{ "Kill Stealer", "Most killing blows", field("kills", 5) },
	{ "Walking Apothecary", "Most potions", field("potions", 2) },
	{ "Cleanup Crew", "Most dispels", field("dispels", 2) },
	{ "Overachiever", "Most overhealing", field("overheal") },
	{ "Teacher's Pet", "No deaths", function (player, party)
		return player.deaths == 0 and party.deaths >= 3 and 1 or 0
	end },
}

local CONSOLATION = {
	{ "damage", "Almost Big Numbers", "Second most damage" },
	{ "healing", "Spare Bandage", "Second most healing" },
	{ "interrupts", "Quiet, Please", "Second most interrupts" },
	{ "control", "Junior Sheepdog", "Second most crowd control" },
}

-- The players to show, five at most: tank, healer, then damage, the busiest first. Each gets
-- loot (its drops) and awards ({ name, why }), on a view of the player's record: the record itself
-- is saved, and shouldn't carry them.
function R.Party(run)
	local list, party = {}, { drops = 0, deaths = 0 }
	for _, player in pairs(run.players) do
		if player.name then
			list[#list + 1] = setmetatable({ loot = {}, awards = {}, work = player.damage + player.healing + player.taken },
				{ __index = player })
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
		party.deaths = party.deaths + player.deaths
		if player.role == "TANK" and not party.tank then party.tank = player end
	end
	if not party.tank then
		for _, player in ipairs(list) do
			if player.taken > 0 and (not party.tank or player.taken > party.tank.taken) then party.tank = player end
		end
	end

	if #list > 1 then
		for _, award in ipairs(R.AWARDS) do
			local winner, best
			for _, player in ipairs(list) do
				local value = award[3](player, party)
				if value > 0 and #player.awards < MOST and (not best or value > best
						or (value == best and player.damage > winner.damage)) then
					winner, best = player, value
				end
			end
			-- Only the real winner: not the next in line when that one has enough already.
			if winner then
				for _, player in ipairs(list) do
					if award[3](player, party) > best then winner = nil break end
				end
			end
			if winner then
				table.insert(winner.awards, { award[1], type(award[2]) == "function" and award[2](winner) or award[2] })
			end
		end
	end
	for _, player in ipairs(list) do
		if #player.awards == 0 then
			local given
			for _, second in ipairs(CONSOLATION) do
				local ahead = 0
				for _, other in ipairs(list) do
					if other ~= player and other[second[1]] >= player[second[1]] then ahead = ahead + 1 end
				end
				if not given and ahead == 1 and player[second[1]] > 0 then given = { second[2], second[3] } end
			end
			player.awards[1] = given or (#list == 1 and { "One-Player Army", "Did it alone" })
				or { "Moral Support", "Was there for everyone" }
		end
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
