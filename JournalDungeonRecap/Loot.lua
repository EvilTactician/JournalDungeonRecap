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

-- What you looted: run.loot[item] = { count }. Things that stack count whatever becomes of them: they
-- may be in the reagent bank a second later. Things that don't (gear, recipes, lockboxes) count only
-- while they're in your bags and not soulbound: held of them were at the last look, fresh have come since.
local function addLoot(run, id, count)
	local entry = run.loot[id] or { count = 0, fresh = 0 }
	run.loot[id] = entry
	entry.count = entry.count + count
	entry.fresh = entry.fresh + count
	R.WantPrice(id, 8)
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
	if name == UnitName("player") then addLoot(run, id, count) end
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
local selling = false         -- a vendor's window is open: what goes now is sold

local tooltip = CreateFrame("GameTooltip", "JournalDungeonRecapTooltip", nil, "GameTooltipTemplate")

local function isSoulbound(bag, slot)
	tooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
	tooltip:SetBagItem(bag, slot)
	for i = 2, min(5, tooltip:NumLines()) do
		if _G["JournalDungeonRecapTooltipTextLeft" .. i]:GetText() == ITEM_SOULBOUND then return true end
	end
	return false
end

local function isSingle(item)
	return select(8, GetItemInfo(item)) == 1
end

local found = {}              -- looted item that doesn't stack -> how many are in the bags, not soulbound

local function settleHeld(run)
	for item, entry in pairs(run.loot) do
		if isSingle(item) then
			local now = min(entry.count, found[item] or 0)
			local before = (entry.held or 0) + entry.fresh
			if selling and before > now then entry.sold = (entry.sold or 0) + before - now end
			entry.held, entry.fresh = now, 0
		end
	end
	R.Changed()
end

function look.bags()
	-- Something is being used: countUsed looks again after it. At a vendor: once the window closes.
	if checking > 0 or selling == "open" then
		due.bags = true
		return
	end
	local run = R.run
	wipe(carried)
	wipe(carriedBy)
	wipe(found)
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, GetContainerNumSlots(bag) do
			local item = GetContainerItemID(bag, slot)
			if item and run and run.loot[item] and isSingle(item) and not isSoulbound(bag, slot) then
				found[item] = (found[item] or 0) + 1
			end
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
	if run and next(run.loot) then settleHeld(run) end
end

-- Also between two halves of a run. Not after the end: what it was worth is what you left with.
R.On("MERCHANT_SHOW", function () selling = "open" end)
R.On("MERCHANT_CLOSED", function ()
	if selling ~= "open" then return end -- it comes twice
	selling = "closed"
	J.After(0.5, function ()
		local run = R.run
		if selling == "closed" and run and (run.since or not R.IsCleared(run)) then look.bags() end
		if selling == "closed" then selling = false end
	end)
end)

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
local repairCost = {}         -- slot and item -> what repairing it cost at the last look

function look.gear()
	local run = R.run
	if not run then return end
	tooltip:SetOwner(WorldFrame, "ANCHOR_NONE")
	for _, slot in ipairs(SLOTS) do
		local link = GetInventoryItemLink("player", slot)
		if link then
			local _, _, cost = tooltip:SetInventoryItem("player", slot)
			cost = cost or 0
			-- An item just put on starts from the wear it came with. One that costs less than before was
			-- repaired on the way: what it had lost still counts, and new wear is added to it.
			local key = slot .. link
			local before = repairCost[key]
			if before and cost > before then
				run.repairs = run.repairs + cost - before
				R.Changed()
			end
			repairCost[key] = cost
		end
	end
end
R.OnRun("UPDATE_INVENTORY_DURABILITY", function () lookSoon("gear") end)

-- The run is ending: the wear of the last fight belongs to it, and what's in the bags now counts.
function R.FinishLoot()
	for what in pairs(look) do
		if due[what] then
			due[what] = nil
			look[what]()
		end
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
	wipe(repairCost)
	lastXP, lastMax = UnitXP("player"), UnitXPMax("player")
	lookSoon("bags")
	lookSoon("gear")
end

-- What one kind of looted item is worth: copper, how many of them count, and whether that's the bot's price.
local function lootValue(item, entry)
	local price, fromBot = R.Price(item)
	local count = isSingle(item) and (entry.held or 0) + entry.fresh or entry.count
	local sold = entry.sold or 0
	return count * price + sold * R.VendorPrice(item), count + sold, fromBot and sold == 0
end

-- What the run made and cost: { coin, loot, consumables, repairs, profit, count }, in copper.
function R.Costs(run)
	if run.costs then return run.costs end
	local loot, consumables, count = 0, 0, 0
	for item, entry in pairs(run.loot or {}) do loot = loot + lootValue(item, entry) end
	for item, used in pairs(run.used) do
		consumables = consumables + R.Price(item) * used
		count = count + used
	end
	return { coin = run.coin, loot = loot, consumables = consumables, repairs = run.repairs, count = count,
		profit = run.coin + loot - consumables - run.repairs }
end

local TOP_LOOT = 12

-- The most valuable things looted, { item, count, value, from the bot }, and how many more there are.
function R.TopLoot(run)
	if run.topLoot then return run.topLoot, run.moreLoot end
	local list = {}
	for item, entry in pairs(run.loot or {}) do
		local value, count, fromBot = lootValue(item, entry)
		if value > 0 then list[#list + 1] = { item, count, value, fromBot } end
	end
	table.sort(list, function (a, b)
		if a[3] ~= b[3] then return a[3] > b[3] end
		return a[1] < b[1]
	end)
	local more = max(0, #list - TOP_LOOT)
	for i = #list, TOP_LOOT + 1, -1 do list[i] = nil end
	return list, more
end

-- A stored run keeps today's prices, and only the loot its tooltip shows.
function R.SettleCosts(run)
	if run.costs then return end
	local top, more = R.TopLoot(run)
	run.costs = R.Costs(run)
	run.topLoot, run.moreLoot = top, more
	run.loot = nil
	R.Changed()
end
