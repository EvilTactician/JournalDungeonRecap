-- Drops, money, consumables, repairs, experience and reputation.

local R = JournalDungeonRecap
local J = Journal

local RARE = 3
local floor = math.floor

-- Turns one of the game's message formats ("%s receives loot: %sx%d.", "%1$s won: %3$s") into a
-- pattern, and says which capture is which argument.
local function reader(message)
	if not message then return function () end end
	local order, count = {}, 0
	local pattern = message:gsub("[%^%(%)%.%[%]%*%+%-%?]", "%%%0")
	pattern = pattern:gsub("%%(%d?)%$?([sd])", function (index, kind)
		count = count + 1
		order[count] = tonumber(index) or count
		return kind == "d" and "(%d+)" or "(.+)"
	end)
	pattern = "^" .. pattern .. "$"
	return function (text)
		-- Most messages match none of these: nothing is made for those.
		if not text:find(pattern) then return nil end
		local found = { text:match(pattern) }
		local args = {}
		for i = 1, count do args[order[i]] = found[i] end
		return args
	end
end
R.MessageReader = reader

-----------------------------------------
-- drops

local expected = {}           -- "name:item" -> when it was won; the item may still say it was received
local disenchanting = {}      -- "name:item" -> rolled to disenchant it

local function itemId(link)
	return tonumber(link:match("|?H?item:(%d+)"))
end

local function qualityOf(link)
	local _, _, quality = GetItemInfo(link)
	if quality then return quality end
	local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
	for i = 0, 7 do
		local color = ITEM_QUALITY_COLORS[i]
		if color and hex and color.hex:lower():find(hex:lower(), 1, true) then return i end
	end
	return 1
end

local function addVendorValue(run, link, count, again)
	local price = select(11, GetItemInfo(link))
	if price then
		run.vendor = run.vendor + price * count
	elseif not again then
		J.After(2, function () addVendorValue(run, link, count, true) end)
	end
end

local function received(name, link, count, won)
	local run, id = R.run, itemId(link)
	if not run or not id then return end
	local key = name .. ":" .. id
	if won then
		expected[key] = GetTime()
	elseif expected[key] and GetTime() - expected[key] < 600 then
		expected[key] = nil
		return
	end
	if name == UnitName("player") then addVendorValue(run, link, count) end
	local quality = qualityOf(link)
	if quality >= RARE then
		run.drops[#run.drops + 1] = { name = name, link = link, id = id, quality = quality, count = count > 1 and count or nil,
			at = R.Elapsed(run) }
	end
	R.Changed()
end

-- { reader, name's argument or nil for yourself, link's, count's }: the longer formats first.
local LOOT = {
	{ reader(LOOT_ITEM_SELF_MULTIPLE), nil, 1, 2 },
	{ reader(LOOT_ITEM_SELF), nil, 1 },
	{ reader(LOOT_ITEM_MULTIPLE), 1, 2, 3 },
	{ reader(LOOT_ITEM), 1, 2 },
}
local WON = {
	{ reader(LOOT_ROLL_YOU_WON_NO_SPAM_NEED), nil, 2 },
	{ reader(LOOT_ROLL_YOU_WON_NO_SPAM_GREED), nil, 2 },
	{ reader(LOOT_ROLL_YOU_WON_NO_SPAM_DE), nil, 2, disenchant = true },
	{ reader(LOOT_ROLL_WON_NO_SPAM_NEED), 1, 3 },
	{ reader(LOOT_ROLL_WON_NO_SPAM_GREED), 1, 3 },
	{ reader(LOOT_ROLL_WON_NO_SPAM_DE), 1, 3, disenchant = true },
	{ reader(LOOT_ROLL_YOU_WON), nil, 1 },
	{ reader(LOOT_ROLL_WON), 1, 2 },
}
local rolledToDisenchant = reader(LOOT_ROLL_ROLLED_DE)
local allPassed = reader(LOOT_ROLL_ALL_PASSED)

local function match(list, message)
	for _, form in ipairs(list) do
		local args = form[1](message)
		if args then return form, form[2] and args[form[2]] or UnitName("player"), args[form[3]], tonumber(form[4] and args[form[4]]) or 1 end
	end
end

R.OnRun("CHAT_MSG_LOOT", function (message)
	local form, name, link, count = match(WON, message)
	if form then
		local id = itemId(link)
		if not id then return end
		R.Notices.RollOver(id)
		local key = name .. ":" .. id
		if form.disenchant or disenchanting[key] then
			disenchanting[key] = nil
		else
			received(name, link, 1, true)
		end
		return
	end
	form, name, link, count = match(LOOT, message)
	if form then
		received(name, link, count)
		return
	end
	local args = rolledToDisenchant(message)
	if args then
		local id = itemId(args[2])
		if id then disenchanting[args[3] .. ":" .. id] = true end
		return
	end
	args = allPassed(message)
	if args and itemId(args[1]) then R.Notices.RollOver(itemId(args[1])) end
end)

-----------------------------------------
-- money

local function amount(message, form)
	return tonumber(message:match((form:gsub("%%d", "(%%d+)")))) or 0
end

R.OnRun("CHAT_MSG_MONEY", function (message)
	R.run.coin = R.run.coin + amount(message, GOLD_AMOUNT) * 10000 + amount(message, SILVER_AMOUNT) * 100
		+ amount(message, COPPER_AMOUNT)
	R.Changed()
end)

-----------------------------------------
-- Looking through the bags and at the gear is the heaviest thing here, so it's never done in
-- combat: a second after the last change, or after the fight.

local look = {}               -- "bags" and "gear" -> what looks
local due = {}                -- the ones with something new to see

local function lookNow()
	if InCombatLockdown() then return end
	for what in pairs(look) do
		if due[what] then
			due[what] = nil
			look[what]()
		end
	end
end

local function lookSoon(what)
	due[what] = true
	if not InCombatLockdown() then J.Debounce("recaplook", 1, lookNow) end
end

R.OnRun("PLAYER_REGEN_ENABLED", function ()
	if next(due) then J.Debounce("recaplook", 1, lookNow) end
end)

-----------------------------------------
-- consumables: an item you had whose spell you cast, and there's one less of it

local spellOf = {}            -- item -> its spell's name, or false
local carried = {}            -- item -> how many, at the last look
local carriedBy = {}          -- spell name -> { items }
local checking = 0

function look.bags()
	-- Something is being used: countUsed looks again after it.
	if checking > 0 then return end
	wipe(carried)
	wipe(carriedBy)
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, GetContainerNumSlots(bag) do
			local item = GetContainerItemID(bag, slot)
			if item and not carried[item] then
				local spell = spellOf[item]
				if spell == nil then
					spell = GetItemSpell(item) or false
					-- Not known to the client yet: ask again at the next look.
					if GetItemInfo(item) then spellOf[item] = spell end
				end
				if spell then
					carried[item] = GetItemCount(item)
					carriedBy[spell] = carriedBy[spell] or {}
					table.insert(carriedBy[spell], item)
				end
			end
		end
	end
end

local function countUsed(items)
	checking = checking - 1
	local run = R.run
	for _, item in ipairs(items) do
		local before, now = carried[item], GetItemCount(item)
		if before and now < before then
			carried[item] = now
			if run then
				run.used[item] = (run.used[item] or 0) + before - now
				R.WantPrice(item)
				R.Changed()
			end
		end
	end
	lookSoon("bags")
end

function R.ItemMaybeUsed(spell)
	local items = carriedBy[spell]
	if not items then return end
	checking = checking + 1
	J.After(0.7, function () countUsed(items) end)
end

R.OnRun("BAG_UPDATE", function () lookSoon("bags") end)

-----------------------------------------
-- repairs: what fixing your gear costs now, over what it did when the run began

local SLOTS = { 1, 3, 5, 6, 7, 8, 9, 10, 16, 17, 18 }
local repairTip = CreateFrame("GameTooltip", "JournalDungeonRecapTooltip", nil, "GameTooltipTemplate")
local lastRepair

function look.gear()
	local run = R.run
	if not run then return end
	local total = 0
	repairTip:SetOwner(WorldFrame, "ANCHOR_NONE")
	for _, slot in ipairs(SLOTS) do
		local _, _, cost = repairTip:SetInventoryItem("player", slot)
		total = total + (cost or 0)
	end
	-- Less than before: repaired on the way. That was wear from this run or before, and counts once.
	if lastRepair and total > lastRepair then
		run.repairs = run.repairs + total - lastRepair
		R.Changed()
	end
	lastRepair = total
end
R.OnRun("UPDATE_INVENTORY_DURABILITY", function () lookSoon("gear") end)

-- The run is ending: the wear of the last fight belongs to it.
function R.FinishLoot()
	if due.gear then
		due.gear = nil
		look.gear()
	end
end

-----------------------------------------
-- experience and reputation

local lastXP, lastMax

R.OnRun("PLAYER_XP_UPDATE", function (unit)
	if unit and unit ~= "player" then return end
	local xp, top = UnitXP("player"), UnitXPMax("player")
	if lastXP then
		local gained = xp - lastXP
		if gained < 0 then gained = lastMax - lastXP + xp end
		R.run.xp = R.run.xp + gained
		R.Changed()
	end
	lastXP, lastMax = xp, top
end)

local standingUp = reader(FACTION_STANDING_INCREASED)
R.OnRun("CHAT_MSG_COMBAT_FACTION_CHANGE", function (message)
	local args = standingUp(message)
	if args then
		local reputation = R.run.reputation
		reputation[args[1]] = (reputation[args[1]] or 0) + tonumber(args[2])
		R.Changed()
	end
end)

-----------------------------------------

function R.ResetLoot()
	wipe(expected)
	wipe(disenchanting)
	checking = 0
	lastRepair = nil
	lastXP, lastMax = UnitXP("player"), UnitXPMax("player")
	lookSoon("bags")
	lookSoon("gear")
end

-- What the run made and cost: { coin, vendor, consumables, repairs, profit, count }, in copper.
function R.Costs(run)
	if run.costs then return run.costs end
	local consumables, count = 0, 0
	for item, used in pairs(run.used) do
		consumables = consumables + R.Price(item) * used
		count = count + used
	end
	consumables = floor(consumables + 0.5)
	return { coin = run.coin, vendor = run.vendor, consumables = consumables, repairs = run.repairs, count = count,
		profit = run.coin + run.vendor - consumables - run.repairs }
end
