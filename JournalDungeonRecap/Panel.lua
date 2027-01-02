-- The panel during a run: the clock, the bosses ticked off, wipes, money and the latest drops.
-- Redrawn only while it's open: the clock once a second, the rest when something has changed.

local R = JournalDungeonRecap
local J = Journal

local WIDTH, PAD, ROW = 270, 12, 19
local DROPS = 4

local panel

-----------------------------------------
-- rows

local function bossRow()
	local row = CreateFrame("Button", nil, panel)
	row:SetHeight(ROW)
	row.glow = row:CreateTexture(nil, "BACKGROUND")
	row.glow:SetAllPoints(row)
	row.glow:SetTexture(0.32, 0.10, 0.07, 0.9)
	row.line = row:CreateTexture(nil, "BORDER")
	row.line:SetPoint("TOPLEFT", row, "TOPLEFT")
	row.line:SetPoint("TOPRIGHT", row, "TOPRIGHT")
	row.line:SetHeight(1)
	row.line:SetTexture(0.36, 0.28, 0.18, 0.6)
	row.box = row:CreateTexture(nil, "ARTWORK")
	row.box:SetSize(17, 17)
	row.box:SetPoint("LEFT", row, "LEFT", 1, 0)
	row.box:SetTexture("Interface\\Buttons\\UI-CheckBox-Up")
	row.tick = row:CreateTexture(nil, "OVERLAY")
	row.tick:SetAllPoints(row.box)
	row.tick:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
	row.note = R.Label(row, nil, R.MUTED, "RIGHT")
	row.note:SetPoint("RIGHT", row, "RIGHT", -3, 0)
	row.wipes = R.Label(row, nil, R.MUTED, "RIGHT")
	row.wipes:SetPoint("RIGHT", row, "RIGHT", -62, 0)
	row.name = R.Label(row)
	row.name:SetPoint("LEFT", row.box, "RIGHT", 4, 0)
	row.name:SetHeight(12)
	row:SetScript("OnClick", function (self)
		if not self.action or not R.run then return end
		self.action(R.run, self.wing)
		panel:Refresh()
	end)
	row:SetScript("OnEnter", function (self)
		if not self.action or not R.run then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(self.name:GetText())
		local text, click = self.tip(R.run, self.wing)
		GameTooltip:AddLine(text, 1, 1, 1, true)
		if click and R.IsLeading() then
			GameTooltip:AddLine("You lead the group: this sets it for everyone with the addon.", R.MUTED[1], R.MUTED[2], R.MUTED[3], true)
		end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return row
end

local function wingTip(run, wing)
	if not run.tracked[wing] then return "Click to count this wing. Fighting one of its bosses does it too.", true end
	if run.queued == wing then return "This wing counts: you queued for it." end
	if R.WingFought(run, wing) then return "This wing counts: you've fought here." end
	return "Click to leave this wing out.", true
end

local function fullTip(run)
	return R.IsFullClear(run) and "Every wing counts. Click to count only the ones you've fought in."
		or "Click to count every wing. The results open once you've done them all.", true
end

local function lineRow()
	local row = CreateFrame("Button", nil, panel)
	row:SetHeight(15)
	row.right = R.Label(row, nil, R.TEXT, "RIGHT")
	row.right:SetPoint("RIGHT", row, "RIGHT")
	row.left = R.Label(row, nil, R.MUTED)
	row.left:SetPoint("LEFT", row, "LEFT")
	row.left:SetPoint("RIGHT", row.right, "LEFT", -6, 0)
	row.left:SetHeight(12)
	row:SetScript("OnEnter", function (self)
		if self.link then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetHyperlink(self.link:match("item:[%-%d:]+"))
			GameTooltip:Show()
		elseif self.tip and R.run then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			self.tip(R.run)
			GameTooltip:Show()
		end
	end)
	row:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return row
end

local function priceNote()
	GameTooltip:AddLine("Counted at what the auction house bot pays after the cut, or a vendor where that's more.",
		R.MUTED[1], R.MUTED[2], R.MUTED[3], true)
end

-- Also used by the results screen: what consumables were used and what each is worth.
function R.ConsumablesTip(run)
	GameTooltip:AddLine("Consumables used")
	local any = false
	for item, count in pairs(run.used) do
		any = true
		local price, fromBot = R.Price(item)
		GameTooltip:AddDoubleLine(count .. "x " .. (GetItemInfo(item) or ("item " .. item)),
			R.Money(price * count) .. (fromBot and "" or " (vendor)"), 1, 1, 1, 1, 1, 1)
	end
	if not any then
		GameTooltip:AddLine("None yet.", 1, 1, 1)
	else
		priceNote()
	end
end

function R.LootTip(run)
	GameTooltip:AddLine("Loot")
	local list, more = R.TopLoot(run)
	for _, row in ipairs(list) do
		local name, _, quality = GetItemInfo(row[1])
		local r, g, b = J.QualityColor(quality or 1)
		GameTooltip:AddDoubleLine((row[2] > 1 and (row[2] .. "x ") or "") .. (name or ("item " .. row[1])),
			R.Money(row[3]) .. (row[4] and "" or " (vendor)"), r, g, b, 1, 1, 1)
	end
	if (more or 0) > 0 then GameTooltip:AddLine("and " .. more .. " more", 1, 1, 1) end
	if #list == 0 then GameTooltip:AddLine("Nothing of value yet.", 1, 1, 1) else priceNote() end
	GameTooltip:AddLine("Gear and other things that don't stack only count while they're in your bags and not soulbound.",
		R.MUTED[1], R.MUTED[2], R.MUTED[3], true)
end

local function plainTip(title, text)
	return function ()
		GameTooltip:AddLine(title)
		GameTooltip:AddLine(text, 1, 1, 1, true)
	end
end
R.CoinTip = plainTip("Coin", "Your share of the money looted. Everyone in range got the same.")
R.RepairsTip = plainTip("Repairs", "What repairing the wear from this run costs, whether you've repaired yet or not.")
R.ProfitTip = plainTip("Profit", "Coin and loot, less consumables and repairs.")

function R.DeathsTip(run)
	GameTooltip:AddLine("Deaths")
	if #run.fallen == 0 then
		GameTooltip:AddLine(run.deaths == 0 and "None." or R.Plural(run.deaths, "death", "deaths"), 1, 1, 1)
	end
	for i = max(1, #run.fallen - 14), #run.fallen do
		local death = run.fallen[i]
		local cause = death[3] and (death[3] .. (death[4] and (", " .. death[4]) or "")) or death[4] or "?"
		GameTooltip:AddDoubleLine(R.Clock(death[1]) .. "  " .. (death[2] or "?"), cause, 1, 1, 1, unpack(R.BAD))
	end
end

function R.GainsTip(run)
	GameTooltip:AddLine("Experience and reputation")
	GameTooltip:AddDoubleLine("Experience", R.Number(run.xp), 1, 1, 1, 1, 1, 1)
	for faction, gained in pairs(run.reputation) do
		GameTooltip:AddDoubleLine(faction, "+" .. gained, 1, 1, 1, 1, 1, 1)
	end
end

-----------------------------------------

local function create()
	panel = CreateFrame("Frame", "JournalDungeonRecapPanel", UIParent)
	panel:SetWidth(WIDTH)
	panel:SetHeight(200)
	panel:SetFrameStrata("MEDIUM")
	panel:Hide()
	R.Box(panel)
	R.Movable(panel, "panel", "RIGHT", -60, 40)
	R.CloseButton(panel)

	panel.title = R.Label(panel, "GameFontNormalLarge", R.GOLD)
	panel.title:SetPoint("TOPLEFT", panel, "TOPLEFT", PAD, -11)
	panel.title:SetWidth(WIDTH - 2 * PAD - 20)
	panel.title:SetHeight(16)
	-- The whole name, for one that doesn't fit. The panel can still be dragged by it.
	local hover = CreateFrame("Frame", nil, panel)
	hover:SetAllPoints(panel.title)
	hover:EnableMouse(true)
	hover:RegisterForDrag("LeftButton")
	hover:SetScript("OnDragStart", function ()
		GameTooltip:Hide()
		panel:StartMoving()
	end)
	hover:SetScript("OnDragStop", function () panel:GetScript("OnDragStop")(panel) end)
	hover:SetScript("OnEnter", function (self)
		if not R.run then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
		GameTooltip:AddLine(R.run.name)
		local version = R.VersionText(R.run)
		if version then GameTooltip:AddLine(version, 1, 1, 1) end
		GameTooltip:Show()
	end)
	hover:SetScript("OnLeave", function () GameTooltip:Hide() end)
	panel.count = R.Label(panel, nil, R.MUTED)
	panel.count:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -5)
	panel.clock = R.Label(panel, "GameFontHighlightLarge", nil, "RIGHT")
	panel.clock:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -PAD, -30)
	panel.pace = R.Label(panel, nil, R.MUTED, "RIGHT")
	panel.pace:SetPoint("TOPRIGHT", panel.clock, "BOTTOMRIGHT", 0, -2)
	-- A raid's columns.
	panel.headings = {}
	for i, heading in ipairs({ { "Boss", "TOPLEFT", PAD + 2 }, { "Wipes", "TOPRIGHT", -PAD - 62 }, { "Killed at", "TOPRIGHT", -PAD - 3 } }) do
		local label = R.Label(panel, nil, R.MUTED, i > 1 and "RIGHT" or nil)
		label:SetPoint(heading[2], panel, heading[2], heading[3], -64)
		label:SetText(heading[1])
		panel.headings[i] = label
	end
	panel.message = R.Label(panel, nil, R.MUTED)
	panel.message:SetWidth(WIDTH - 2 * PAD)

	panel.rows = J.CreatePool(bossRow)
	panel.lines = J.CreatePool(lineRow)

	local wait = 0
	panel:SetScript("OnUpdate", function (self, elapsed)
		wait = wait - elapsed
		if wait > 0 then return end
		wait = 1
		if self.serial ~= R.serial then self:Refresh() else self:Tick() end
	end)
	panel:SetScript("OnShow", function (self) self:Refresh() end)

	function panel:Tick()
		if R.run then self.clock:SetText(R.Clock(R.RunTime(R.run))) end
	end

	function panel:Refresh()
		self.serial = R.serial
		self.rows:Reset()
		self.lines:Reset()
		for _, heading in ipairs(self.headings) do heading:Hide() end
		self.message:Hide()
		local run = R.run
		local y = -66

		local function place(row, height)
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, y)
			row:SetPoint("TOPRIGHT", self, "TOPRIGHT", -PAD, y)
			y = y - height
		end

		if not run then
			self.title:SetText(R.title)
			self.count:SetText("")
			self.clock:SetText("")
			self.pace:SetText("")
			self.message:SetText("No run at the moment. It starts by itself when you enter a dungeon or raid.")
			self.message:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, -36)
			self.message:Show()
			self:SetHeight(76)
			return
		end

		local dead, total = R.CountBosses(run)
		local version = R.VersionText(run)
		self.title:SetText(R.Name(run))
		self.count:SetText((version and total > 0 and (version .. ", ") or version or "")
			.. (total > 0 and (dead .. " of " .. total .. " bosses down") or ""))
		self:Tick()
		local behind = R.AgainstBest(run)
		if run.completedAt then
			self.pace:SetText("Cleared")
			self.pace:SetTextColor(unpack(R.GOOD))
		elseif run.since and R.FinalDead(run) then
			self.pace:SetText(dead < total and ("Final boss down, " .. (total - dead) .. " left") or "Cleared so far")
			self.pace:SetTextColor(unpack(R.GOOD))
		elseif not run.since then
			self.pace:SetText("Paused")
			self.pace:SetTextColor(unpack(R.MUTED))
		elseif behind then
			self.pace:SetText(behind == 0 and "level with your best"
				or R.Clock(math.abs(behind)) .. (behind > 0 and " behind your best" or " ahead of your best"))
			self.pace:SetTextColor(unpack(behind > 0 and R.BAD or R.GOOD))
		else
			self.pace:SetText("")
		end

		if #run.bosses == 0 then
			self.message:SetText(J.serverReady and "Fetching the boss list..." or "The boss list needs the Journal's server module.")
			self.message:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, y)
			self.message:Show()
			y = y - 22
		elseif run.raid then
			for _, heading in ipairs(self.headings) do heading:Show() end
			y = y - 13
		end

		-- Something to click: a wing, or the full clear.
		local function choice(text, note, color, action, tip, wing)
			local row = self.rows:Get()
			place(row, ROW)
			row.action, row.tip, row.wing = action, tip, wing
			row.glow:Hide()
			row.box:Hide()
			row.tick:Hide()
			row.note:SetText(note)
			row.note:SetTextColor(unpack(R.MUTED))
			row.wipes:SetText("")
			row.name:SetText(text)
			row.name:SetWidth(158)
			row.name:SetTextColor(unpack(color))
			return row
		end

		local wing
		if run.wings and #run.bosses > 0 and not run.finder then
			local full = R.IsFullClear(run)
			local row = choice("Full clear", "", full and R.GOLD or R.MUTED, R.ToggleFullClear, fullTip)
			row.box:Show()
			if full then row.tick:Show() end
		end
		for _, boss in ipairs(run.bosses) do
			local counts = R.InScope(run, boss)
			-- Through the Dungeon Finder there's no going to the other wings.
			if run.wings and not boss.rare and boss.wing ~= wing and (counts or not run.finder) then
				wing = boss.wing
				local down, all = 0, 0
				for _, other in ipairs(run.bosses) do
					if not other.rare and other.wing == wing then
						all = all + 1
						if other.killedAt then down = down + 1 end
					end
				end
				choice(run.wings[wing] or "", down .. "/" .. all, counts and R.GOLD or R.MUTED, R.ToggleWing, wingTip, wing)
			end
			if counts or (boss.rare and boss.killedAt) then
				local row = self.rows:Get()
				place(row, ROW)
				row.action = nil
				local fighting = R.IsFighting(boss)
				local note, color = "", R.MUTED
				if boss.killedAt then
					note = boss.killedAt < 0 and "Earlier" or R.Clock(boss.killedAt)
				elseif fighting then
					note, color = "Attempt " .. (boss.wipes + 1), R.BAD
				elseif boss.wipes > 0 and not run.raid then
					note, color = R.Plural(boss.wipes, "wipe", "wipes"), R.BAD
				elseif boss.final then
					note = "Final boss"
				end
				row.note:SetText(note)
				row.note:SetTextColor(unpack(color))
				row.wipes:SetText(run.raid and boss.wipes > 0 and boss.wipes or "")
				row.wipes:SetTextColor(unpack(R.BAD))
				row.name:SetText(boss.name .. (boss.rare and " (rare)" or ""))
				row.name:SetWidth(run.raid and 140 or 158)
				row.name:SetTextColor(unpack(boss.killedAt and R.MUTED or R.TEXT))
				row.box:Show()
				if boss.killedAt then row.tick:Show() else row.tick:Hide() end
				if fighting then row.glow:Show() else row.glow:Hide() end
			end
		end

		y = y - 8
		local costs = R.Costs(run)
		local function line(left, right, color, tip)
			local row = self.lines:Get()
			place(row, 15)
			row.link, row.tip = nil, tip
			row.left:SetText(left)
			row.left:SetTextColor(unpack(R.MUTED))
			row.right:SetText(right)
			row.right:SetTextColor(unpack(color or R.TEXT))
			return row
		end
		line("Wipes / deaths", run.wipes .. " / " .. run.deaths, (run.wipes > 0 or run.deaths > 0) and R.BAD, R.DeathsTip)
		if run.xp > 0 or next(run.reputation) then
			line("Experience", R.Number(run.xp), nil, R.GainsTip)
		end
		line("Coin", R.Money(costs.coin), nil, R.CoinTip)
		line("Loot", R.Money(costs.loot), nil, R.LootTip)
		line("Consumables used (" .. costs.count .. ")", R.Money(-costs.consumables), costs.consumables > 0 and R.BAD, R.ConsumablesTip)
		line("Repairs so far", R.Money(-costs.repairs), costs.repairs > 0 and R.BAD, R.RepairsTip)

		if #run.drops > 0 then
			y = y - 7
			line("Latest drops", "")
			for i = #run.drops, max(1, #run.drops - DROPS + 1), -1 do
				local drop = run.drops[i]
				local row = line(drop.link:gsub("[%[%]]", "") .. (drop.count and (" x" .. drop.count) or ""),
					drop.name == run.who and "You" or drop.name)
				row.link = drop.link
			end
		end
		self:SetHeight(-y + PAD)
	end
end

function R.ShowPanel()
	if not panel then create() end
	panel:SetScale(R.db.scale)
	panel:Show()
end

function R.TogglePanel()
	if panel and panel:IsShown() then panel:Hide() else R.ShowPanel() end
end

function R.PanelShown()
	return panel and panel:IsShown()
end

-- From the options.
function R.ApplyPanel(reset)
	if not panel then return end
	panel:SetScale(R.db.scale)
	if reset then panel:Place() end
end
