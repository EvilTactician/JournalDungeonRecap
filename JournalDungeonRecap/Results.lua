-- The results of a five player dungeon: a column per player, the boss kill times, and what the run
-- made you. Shown for the run you've just done, one still going, or one from the history.

local R = JournalDungeonRecap
local J = Journal

local COLUMN, GAP, PAD = 168, 8, 16
local HEAD, TOP, BOTTOM = 62, 424, 112
local AWARD, STAT, DROP = 36, 15, 20
local SHOWN_DROPS = 4

local STATS = {
	{ "Damage", "damage" }, { "Healing", "healing" }, { "Damage taken", "taken" }, { "Interrupts", "interrupts" },
	{ "Crowd control", "control" }, { "Potions", "potions" }, { "Deaths", "deaths" },
}

local window

local function dropButton(column)
	local button = CreateFrame("Button", nil, column)
	button:SetHeight(DROP)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetSize(17, 17)
	button.icon:SetPoint("LEFT", button, "LEFT")
	button.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	button.text = R.Label(button)
	button.text:SetPoint("LEFT", button.icon, "RIGHT", 5, 0)
	button.text:SetPoint("RIGHT", button, "RIGHT")
	button.text:SetHeight(12)
	button:SetScript("OnEnter", function (self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if self.link then
			GameTooltip:SetHyperlink(self.link:match("item:[%-%d:]+"))
		elseif self.more then
			for _, drop in ipairs(self.more) do GameTooltip:AddLine(drop.link) end
		else
			return
		end
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function () GameTooltip:Hide() end)
	button:SetScript("OnClick", function (self)
		if self.link then HandleModifiedItemClick(self.link) end
	end)
	return button
end

function R.LevelledUp(player)
	return player.level ~= nil and player.level2 > player.level
end

local function createColumn()
	local column = CreateFrame("Frame", nil, window)
	column:SetSize(COLUMN, TOP)
	R.Box(column, "card")
	column.ring = column:CreateTexture(nil, "BORDER")
	column.ring:SetSize(56, 56)
	column.ring:SetPoint("TOP", column, "TOP", 0, -9)
	column.ring:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
	-- The level, in a ring of its own on the edge of the class icon.
	local badge = CreateFrame("Frame", nil, column)
	badge:SetSize(24, 24)
	badge:SetPoint("CENTER", column.ring, "BOTTOMRIGHT", -5, 11)
	local back = badge:CreateTexture(nil, "BACKGROUND")
	back:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	back:SetVertexColor(0, 0, 0, 1)
	back:SetSize(19, 19)
	back:SetPoint("CENTER")
	local edge = badge:CreateTexture(nil, "ARTWORK")
	edge:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	edge:SetSize(42, 42)
	edge:SetPoint("TOPLEFT", badge, "CENTER", -12.4, 12.4)
	badge.text = R.Label(badge, nil, nil, "CENTER")
	badge.text:SetPoint("CENTER", badge, "CENTER", -0.5, 2)
	column.badge = badge
	column.name = R.Label(column, "GameFontNormalLarge", { 1, 0.97, 0.90 }, "CENTER")
	column.name:SetPoint("TOP", column.ring, "BOTTOM", 0, -4)
	column.name:SetWidth(COLUMN - 12)
	column.name:SetHeight(16)
	column.class = R.Label(column, "GameFontHighlight", nil, "CENTER")
	column.role = column:CreateTexture(nil, "ARTWORK")
	column.role:SetSize(16, 16)
	column.role:SetPoint("LEFT", column.class, "RIGHT", 4, 0)

	column.awards = {}
	for i = 1, 3 do
		local card = CreateFrame("Frame", nil, column)
		card:SetHeight(AWARD - 2)
		card:SetPoint("TOPLEFT", column, "TOPLEFT", 8, -110 - (i - 1) * AWARD)
		card:SetPoint("RIGHT", column, "RIGHT", -8, 0)
		R.Box(card)
		card.name = R.Label(card, "GameFontNormal", R.GOLD)
		card.name:SetPoint("TOPLEFT", card, "TOPLEFT", 7, -5)
		card.why = R.Label(card, "JournalDungeonRecapFontTiny", { 0.85, 0.79, 0.69 })
		card.why:SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", 7, 5)
		card.why:SetPoint("RIGHT", card, "RIGHT", -4, 0)
		card.why:SetHeight(11)
		column.awards[i] = card
	end
	-- All they earned. The window can still be dragged by it.
	column:EnableMouse(true)
	column:RegisterForDrag("LeftButton")
	column:SetScript("OnDragStart", function ()
		GameTooltip:Hide()
		window:StartMoving()
	end)
	column:SetScript("OnDragStop", function () window:GetScript("OnDragStop")(window) end)
	column:SetScript("OnEnter", function (self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(self.player.name)
		if R.LevelledUp(self.player) then
			GameTooltip:AddLine("Level " .. self.player.level .. " to " .. self.player.level2 .. " in this run", unpack(R.TEXT))
		end
		for _, award in ipairs(self.player.earned) do
			local color = R.AWARD_LOOK[award[3]][3]
			GameTooltip:AddDoubleLine(award[1], award[2], color[1], color[2], color[3], unpack(R.MUTED))
		end
		GameTooltip:Show()
	end)
	column:SetScript("OnLeave", function () GameTooltip:Hide() end)

	column.stats = {}
	for i, stat in ipairs(STATS) do
		local y = -224 - (i - 1) * STAT
		local label = R.Label(column, nil, R.MUTED)
		label:SetPoint("TOPLEFT", column, "TOPLEFT", 10, y)
		label:SetText(stat[1])
		local value = R.Label(column, nil, nil, "RIGHT")
		value:SetPoint("TOPRIGHT", column, "TOPRIGHT", -10, y)
		column.stats[i] = value
	end

	column.drops = {}
	for i = 1, SHOWN_DROPS do
		local button = dropButton(column)
		button:SetPoint("TOPLEFT", column, "TOPLEFT", 10, -338 - (i - 1) * DROP)
		button:SetPoint("RIGHT", column, "RIGHT", -8, 0)
		column.drops[i] = button
	end
	-- Between the numbers and the drops.
	column.rule = column:CreateTexture(nil, "ARTWORK")
	column.rule:SetTexture(0.62, 0.46, 0.25, 0.8)
	column.rule:SetHeight(1)
	column.rule:SetPoint("TOPLEFT", column, "TOPLEFT", 9, -332)
	column.rule:SetPoint("RIGHT", column, "RIGHT", -9, 0)
	return column
end

local function killCell()
	local cell = CreateFrame("Frame", nil, window.times)
	cell:SetHeight(38)
	cell.bar = cell:CreateTexture(nil, "ARTWORK")
	cell.bar:SetHeight(4)
	cell.bar:SetPoint("TOPLEFT", cell, "TOPLEFT")
	cell.bar:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -4, 0)
	cell.time = R.Label(cell)
	cell.time:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, -7)
	cell.name = R.Label(cell, nil, R.MUTED)
	cell.name:SetPoint("TOPLEFT", cell.time, "BOTTOMLEFT", 0, -2)
	cell.name:SetPoint("RIGHT", cell, "RIGHT", -4, 0)
	cell.name:SetHeight(11)
	cell.note = R.Label(cell, nil, R.BAD)
	cell.note:SetPoint("LEFT", cell.time, "RIGHT", 6, 0)
	cell:EnableMouse(true)
	cell:SetScript("OnEnter", function (self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(self.boss)
		if self.wipes > 0 then GameTooltip:AddLine(R.Plural(self.wipes, "wipe", "wipes") .. " before the kill", 1, 1, 1) end
		GameTooltip:Show()
	end)
	cell:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return cell
end

-- A figure in the header with what it is under it.
local function figure(x, tip)
	local host = CreateFrame("Frame", nil, window)
	host:SetSize(110, 40)
	host:SetPoint("TOPRIGHT", window, "TOPRIGHT", x, -14)
	host.value = R.Label(host, "GameFontHighlightLarge", nil, "CENTER")
	host.value:SetPoint("TOP", host, "TOP")
	host.label = R.Label(host, nil, R.MUTED, "CENTER")
	host.label:SetPoint("TOP", host.value, "BOTTOM", 0, -4)
	if tip then
		host:EnableMouse(true)
		host:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
			tip(window.run)
			GameTooltip:Show()
		end)
		host:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end
	function host:Set(value, label)
		self.value:SetText(value)
		self.label:SetText(label)
	end
	return host
end

local function moneyLine(i, label, tip)
	local host = CreateFrame("Frame", nil, window.money)
	host:SetHeight(14)
	host:SetPoint("TOPLEFT", window.money, "TOPLEFT", 11, -24 - (i - 1) * 14)
	host:SetPoint("RIGHT", window.money, "RIGHT", -11, 0)
	local left = R.Label(host, nil, R.MUTED)
	left:SetPoint("LEFT", host, "LEFT")
	left:SetText(label)
	host.value = R.Label(host, nil, nil, "RIGHT")
	host.value:SetPoint("RIGHT", host, "RIGHT")
	if tip then
		host:EnableMouse(true)
		host:SetScript("OnEnter", function (self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			tip(window.run)
			GameTooltip:Show()
		end)
		host:SetScript("OnLeave", function () GameTooltip:Hide() end)
	end
	return host
end

local function summary(run)
	local dead, total = R.CountBosses(run)
	local lines = { string.format("%s: %s %s in %s, %d of %d bosses, %s, %s.", R.title, R.Name(run),
		R.IsCleared(run) and "cleared" or "ended", R.Clock(R.RunTime(run)), dead, total, R.Plural(run.wipes, "wipe", "wipes"),
		R.Plural(run.deaths, "death", "deaths")) }
	local parts = {}
	for _, player in ipairs((R.Party(run))) do
		parts[#parts + 1] = player.name .. ": " .. player.awards[1][1]
	end
	lines[2] = table.concat(parts, ", ") .. "."
	return lines
end

local function create()
	window = CreateFrame("Frame", "JournalDungeonRecapResults", UIParent)
	window:SetHeight(HEAD + TOP + BOTTOM + 60)
	window:SetFrameStrata("HIGH")
	window:SetToplevel(true)
	window:Hide()
	table.insert(UISpecialFrames, "JournalDungeonRecapResults")
	R.Box(window)
	R.Movable(window, "results", "CENTER", 0, 20)
	R.CloseButton(window)

	window.title = R.Label(window, "GameFontNormalHuge", R.GOLD)
	window.title:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -14)
	window.sub = R.Label(window, nil, R.MUTED)
	window.sub:SetPoint("TOPLEFT", window.title, "BOTTOMLEFT", 0, -5)

	window.deaths = figure(-24, R.DeathsTip)
	window.deaths:SetWidth(70)
	window.wipes = figure(-94)
	window.wipes:SetWidth(60)
	window.bosses = figure(-154)
	window.time = figure(-264)

	window.columns = {}
	for i = 1, 5 do window.columns[i] = createColumn() end

	window.times = CreateFrame("Frame", nil, window)
	window.times:SetHeight(BOTTOM)
	window.times:SetPoint("TOPLEFT", window, "TOPLEFT", PAD, -HEAD - TOP - GAP)
	R.Box(window.times, "card")
	local heading = R.Label(window.times, "GameFontNormal", R.GOLD)
	heading:SetPoint("TOPLEFT", window.times, "TOPLEFT", 11, -9)
	heading:SetText("Boss kill times")
	window.cells = J.CreatePool(killCell)

	window.money = CreateFrame("Frame", nil, window)
	window.money:SetSize(230, BOTTOM)
	window.money:SetPoint("TOPRIGHT", window, "TOPRIGHT", -PAD, -HEAD - TOP - GAP)
	window.times:SetPoint("RIGHT", window.money, "LEFT", -GAP, 0)
	R.Box(window.money, "card")
	heading = R.Label(window.money, "GameFontNormal", R.GOLD)
	heading:SetPoint("TOPLEFT", window.money, "TOPLEFT", 11, -9)
	heading:SetText("What you made")
	window.coin = moneyLine(1, "Coin", R.CoinTip)
	window.loot = moneyLine(2, "Loot", R.LootTip)
	window.consumables = moneyLine(3, "Consumables", R.ConsumablesTip)
	window.repairs = moneyLine(4, "Repairs", R.RepairsTip)
	window.profit = moneyLine(5, "Profit", R.ProfitTip)

	local close = J.CreateButton(window, "Close", 90, 24)
	close:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -PAD, 14)
	close:SetScript("OnClick", function () window:Hide() end)
	window.post = J.CreateButton(window, "Post summary to party", 170, 24)
	window.post:SetPoint("RIGHT", close, "LEFT", -8, 0)
	window.post:SetScript("OnClick", function ()
		for _, line in ipairs(summary(window.run)) do SendChatMessage(line, "PARTY") end
	end)
	local history = J.CreateButton(window, "Earlier runs", 110, 24)
	history:SetPoint("RIGHT", window.post, "LEFT", -8, 0)
	history:SetScript("OnClick", R.ShowHistory)

	-- A run still going, or loot still being rolled on.
	local wait = 0
	window:SetScript("OnUpdate", function (self, elapsed)
		wait = wait - elapsed
		if wait > 0 then return end
		wait = 1
		if self.serial ~= R.serial or (self.run.since and not self.run.completedAt) then self:Refresh() end
	end)

	function window:Refresh()
		self.serial = R.serial
		local run = self.run
		local list = R.Party(run)
		local width = max(4, #list) * (COLUMN + GAP) - GAP
		self:SetWidth(width + 2 * PAD)

		self.title:SetText(R.Name(run) .. (R.IsCleared(run) and " cleared" or ""))
		local levels = run.level and ("level " .. run.level .. (run.level2 and run.level2 > run.level and (" to " .. run.level2) or "")) or ""
		self.sub:SetText((run.difficulty and run.difficulty ~= "" and (run.difficulty .. ", ") or "") .. levels
			.. (run.unfinished and ", unfinished" or "") .. (run.date and (", " .. run.date) or "")
			.. (run.leftAt and not run.stored and ". Come back within half an hour to carry on." or "") .. (run.example and ". Made-up numbers." or ""))
		local best = R.Best(run)
		local record = R.Record(run)
		self.time:Set(R.Clock(R.RunTime(run)), record and (record == "best" and "New best time" or "First clear")
			or best and ("Time, best " .. R.Clock(best.time)) or "Time")
		self.time.value:SetTextColor(unpack(record and R.GOOD or R.TEXT))
		local dead, total = R.CountBosses(run)
		self.bosses:Set(dead .. " of " .. total, "Bosses killed")
		self.wipes:Set(run.wipes, run.wipes == 1 and "Wipe" or "Wipes")
		self.deaths:Set(run.deaths, run.deaths == 1 and "Death" or "Deaths")

		-- The highest of each number stands out.
		local highest = {}
		for i, stat in ipairs(STATS) do
			for _, player in ipairs(list) do highest[i] = max(highest[i] or 0, player[stat[2]]) end
		end
		local left = (width - (#list * (COLUMN + GAP) - GAP)) / 2
		for i, column in ipairs(self.columns) do
			local player = list[i]
			if player then
				column.player = player
				column:ClearAllPoints()
				column:SetPoint("TOPLEFT", self, "TOPLEFT", PAD + left + (i - 1) * (COLUMN + GAP), -HEAD)
				R.SetClassIcon(column.ring, player.class)
				-- Runs from before 1.0.9 don't know it.
				if player.level2 then
					column.badge.text:SetText(player.level2)
					column.badge.text:SetTextColor(unpack(R.LevelledUp(player) and R.GOLD or R.TEXT))
					column.badge:Show()
				else
					column.badge:Hide()
				end
				column.name:SetText(player.name)
				local class = player.class and (LOCALIZED_CLASS_NAMES_MALE[player.class] or player.class) or "?"
				column.class:SetText(class)
				column.class:SetTextColor(R.ClassColor(player.class))
				column.class:ClearAllPoints()
				column.class:SetPoint("TOP", column.name, "BOTTOM", player.role and -10 or 0, -4)
				R.SetRoleIcon(column.role, player.role)
				for n, card in ipairs(column.awards) do
					local award = player.awards[n]
					if award then
						card.name:SetText(award[1])
						card.why:SetText(award[2])
						local look = R.AWARD_LOOK[award[3]]
						card:SetBackdropColor(unpack(look[1]))
						card:SetBackdropBorderColor(unpack(look[2]))
						card.name:SetTextColor(unpack(look[3]))
						card:Show()
					else
						card:Hide()
					end
				end
				for n, stat in ipairs(STATS) do
					local value = player[stat[2]]
					column.stats[n]:SetText(R.Number(value))
					column.stats[n]:SetTextColor(unpack(value > 0 and value == highest[n] and stat[2] ~= "deaths" and #list > 1 and R.GOLD or R.TEXT))
				end
				for n, button in ipairs(column.drops) do
					local drop = player.loot[n]
					button.link, button.more = nil, nil
					if n == SHOWN_DROPS and #player.loot > SHOWN_DROPS then
						button.more = {}
						for k = n, #player.loot do table.insert(button.more, player.loot[k]) end
						button.icon:SetTexture("Interface\\Icons\\INV_Box_02")
						button.text:SetText(#button.more .. " more")
						button.text:SetTextColor(unpack(R.TEXT))
						button:Show()
					elseif drop then
						button.link = drop.link
						button.icon:SetTexture(J.ItemIcon(drop.id))
						button.text:SetText((drop.link:match("%[(.-)%]") or "?") .. (drop.count and (" x" .. drop.count) or ""))
						button.text:SetTextColor(J.QualityColor(drop.quality))
						button:Show()
					elseif n == 1 then
						button.icon:SetTexture(nil)
						button.text:SetText("No rare drops.")
						button.text:SetTextColor(unpack(R.MUTED))
						button:Show()
					else
						button:Hide()
					end
				end
				column:Show()
			else
				column:Hide()
			end
		end

		self.cells:Reset()
		-- One row up to four, two rows of up to ten above that.
		local space = width - 230 - GAP - 22
		local cells = min(#run.kills, 20)
		local perRow = cells <= 4 and 4 or max(4, math.ceil(cells / 2))
		for i = 1, cells do
			-- Too many to fit: the latest ones.
			local kill = run.kills[#run.kills - cells + i]
			local boss = R.BossByKey(run, kill[1])
			local cell = self.cells:Get()
			cell:SetWidth(space / perRow)
			cell:ClearAllPoints()
			cell:SetPoint("TOPLEFT", self.times, "TOPLEFT", 11 + (i - 1) % perRow * space / perRow, -29 - math.floor((i - 1) / perRow) * 40)
			cell.boss = boss and boss.name or "?"
			cell.time:SetText(R.Clock(kill[2]))
			cell.name:SetText(cell.boss)
			local wipes = boss and boss.wipes or 0
			-- No room for words with ten in a row.
			cell.note:SetText(wipes > 0 and (perRow > 6 and ("x" .. wipes) or R.Plural(wipes, "wipe", "wipes")) or "")
			cell.wipes = wipes
			cell.bar:SetTexture(unpack(wipes > 0 and R.BAD or R.GOOD))
		end

		local costs = R.Costs(run)
		self.coin.value:SetText(R.Money(costs.coin))
		self.loot.value:SetText(R.Money(costs.loot or 0))
		self.consumables.value:SetText(R.Money(-costs.consumables))
		self.repairs.value:SetText(R.Money(-costs.repairs))
		self.consumables.value:SetTextColor(unpack(costs.consumables > 0 and R.BAD or R.TEXT))
		self.repairs.value:SetTextColor(unpack(costs.repairs > 0 and R.BAD or R.TEXT))
		self.profit.value:SetText(R.Money(costs.profit))
		self.profit.value:SetTextColor(unpack(costs.profit >= 0 and R.GOOD or R.BAD))
		J.SetEnabled(self.post, GetNumPartyMembers() > 0 and not run.example)
	end
end

function R.ShowResults(run)
	if not window then create() end
	window.run = run
	window:Refresh()
	window:Show()
	window:Raise()
end

function R.HasResults()
	for _, run in ipairs(R.db.history) do
		if not run.raid then return true end
	end
	return false
end

-- The run you're in, or the latest finished one with results.
function R.ShowLatest()
	if R.run and not R.run.raid then
		R.ShowResults(R.run)
		return
	end
	for _, run in ipairs(R.db.history) do
		if not run.raid then
			R.ShowResults(run)
			return
		end
	end
	R.Print("no dungeon run to show yet. |cffffd200/recap example|r shows what the results look like.")
end

-----------------------------------------
-- /recap example

function R.ExampleRun()
	local run = {
		example = true, name = "Zul'Farrak", difficulty = "Normal", level = 46, level2 = 47, who = UnitName("player"),
		completedAt = 2486, elapsed = 2486, bosses = {}, kills = {}, players = {}, drops = {}, used = {}, reputation = {}, tracked = {},
		fallen = { { 640, "Malakor", "Sandfury Blood Drinker", "Shadow Bolt" }, { 1912, "Malakor", "Gahz'rilla", "Freeze Solid" },
			{ 1918, "Zulmar", "Gahz'rilla", "Gahz'rilla Slam" }, { 1921, "Tazra", "Gahz'rilla", ACTION_SWING } },
		wipes = 1, deaths = 4, xp = 48200,
		costs = { coin = 18400, loot = 11200, consumables = 13000, repairs = 3800, count = 6, profit = 12800 },
	}
	run.topLoot = { { 4338, 14, 6300, true }, { 9484, 1, 3200, true }, { 4306, 9, 1700, true } }
	local bosses = { { "Theka the Martyr", 370 }, { "Antu'sul", 705 }, { "Witch Doctor Zum'rah", 980 }, { "Nekrum Gutchewer", 1325 },
		{ "Shadowpriest Sezz'ziz", 1351 }, { "Hydromancer Velratha", 1660 }, { "Gahz'rilla", 2032, 1 }, { "Chief Ukorz Sandscalp", 2486 } }
	for i, b in ipairs(bosses) do
		run.bosses[i] = { key = i, name = b[1], entry = 0, wing = 0, killedAt = b[2], wipes = b[3] or 0 }
		run.kills[i] = { i, b[2] }
	end
	local players = {
		{ "Gorgrok", "WARRIOR", "TANK", 47200, 0, 165000, 9, 0, 1, 0, 612, "Shield Slam" },
		{ "Zulmar", "SHAMAN", "HEALER", 6100, 142600, 6400, 11, 0, 3, 1, 340, "Lightning Bolt" },
		{ UnitName("player"), select(2, UnitClass("player")), "DAMAGER", 138400, 1900, 21700, 14, 7, 4, 0, 1404, "Eviscerate" },
		{ "Malakor", "MAGE", "DAMAGER", 121900, 0, 14200, 5, 12, 2, 2, 1530, "Pyroblast" },
		{ "Tazra", "HUNTER", "DAMAGER", 104300, 0, 9800, 0, 6, 1, 1, 1912, "Aimed Shot" },
	}
	for i, p in ipairs(players) do
		run.players[i] = { name = p[1], class = p[2], role = p[3], damage = p[4], healing = p[5], taken = p[6], interrupts = p[7],
			control = p[8], potions = p[9], deaths = p[10], biggest = p[11], biggestSpell = p[12], overheal = p[5] / 5, dispels = 0,
			kills = i * 7, pulls = 0 }
	end
	-- What the accolades go by, besides.
	local more = {
		{ bossDamage = 21000, melee = 84000, fire = 30000, hits = 900, crits = 90 },
		{ bossDamage = 2000, melee = 3000, fire = 3000, rescues = 4, resurrects = 3, hits = 400, crits = 60 },
		{ bossDamage = 61000, melee = 12000, fire = 8000, hits = 1400, crits = 310, bossPulls = 1 },
		{ bossDamage = 38000, melee = 5000, fire = 9200, hits = 600, crits = 150 },
		{ bossDamage = 30000, melee = 5800, fire = 3000, hits = 800, crits = 170, petDamage = 44000 },
	}
	for i, fields in ipairs(more) do
		for name, value in pairs(fields) do run.players[i][name] = value end
		run.players[i].health = 3000
		run.players[i].level, run.players[i].level2 = 46, i % 2 == 1 and 47 or 46
	end
	local items = { { 1, 9476, "Big Bad Pauldrons" }, { 1, 9478, "Ripsaw" }, { 1, 9640, "Vice Grips" }, { 3, 9379, "Sang'thraze the Deflector" },
		{ 3, 9470, "Bad Mojo Mask" }, { 2, 9639, "The Hand of Antu'sul" }, { 4, 9484, "Spellshock Leggings" } }
	for i, item in ipairs(items) do
		run.drops[i] = { name = players[item[1]][1], id = item[2], quality = 3, at = i * 300,
			link = "|cff0070dd|Hitem:" .. item[2] .. ":0:0:0:0:0:0:0:0|h[" .. item[3] .. "]|h|r" }
	end
	return run
end
