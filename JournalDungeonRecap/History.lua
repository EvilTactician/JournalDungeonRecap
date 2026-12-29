-- Earlier runs: the last hundred, newest first, across your characters. Click a dungeon for its results.

local R = JournalDungeonRecap
local J = Journal

local WIDTH, HEIGHT, ROW = 560, 420, 20
local COLUMNS = { { 0, 190, "Dungeon or raid" }, { 192, 56, "Time" }, { 250, 60, "Bosses" }, { 312, 46, "Wipes" }, { 360, 82, "Character" },
	{ 444, 80, "Date" } }

local window

local function createRow()
	local row = CreateFrame("Button", nil, window.scroll.content)
	row:SetHeight(ROW)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.cells = {}
	for i, column in ipairs(COLUMNS) do
		local cell = R.Label(row)
		cell:SetPoint("LEFT", row, "LEFT", column[1] + 4, 0)
		cell:SetWidth(column[2])
		cell:SetHeight(12)
		row.cells[i] = cell
	end
	row:SetScript("OnClick", function (self)
		if not self.run.raid then R.ShowResults(self.run) end
	end)
	row:SetScript("OnEnter", function (self)
		local run = self.run
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(run.name .. (run.unfinished and " (unfinished)" or ""))
		GameTooltip:AddDoubleLine("Profit", R.Money(R.Costs(run).profit), 1, 1, 1, 1, 1, 1)
		GameTooltip:AddDoubleLine("Deaths", run.deaths, 1, 1, 1, 1, 1, 1)
		if run.raid then
			for _, boss in ipairs(run.bosses) do
				if not boss.rare then
					local state = boss.killedAt and (boss.killedAt < 0 and "earlier" or R.Clock(boss.killedAt)) or "alive"
					if boss.wipes > 0 then state = R.Plural(boss.wipes, "wipe", "wipes") .. ", " .. state end
					GameTooltip:AddDoubleLine(boss.name, state, R.TEXT[1], R.TEXT[2], R.TEXT[3], unpack(boss.killedAt and R.GOOD or R.MUTED))
				end
			end
		else
			GameTooltip:AddLine("Click for the results.", unpack(R.MUTED))
		end
		for i = 1, min(#run.drops, 12) do
			local drop = run.drops[i]
			GameTooltip:AddDoubleLine(drop.link, drop.name, 1, 1, 1, 1, 1, 1)
		end
		if #run.drops > 12 then GameTooltip:AddLine((#run.drops - 12) .. " more drops", unpack(R.MUTED)) end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function () GameTooltip:Hide() end)
	return row
end

local function create()
	window = CreateFrame("Frame", "JournalDungeonRecapHistory", UIParent)
	window:SetSize(WIDTH, HEIGHT)
	window:SetFrameStrata("HIGH")
	window:SetToplevel(true)
	window:Hide()
	table.insert(UISpecialFrames, "JournalDungeonRecapHistory")
	R.Box(window)
	R.Movable(window, "history", "CENTER", 0, 0)
	R.CloseButton(window)
	local title = R.Label(window, "GameFontNormalLarge", R.GOLD)
	title:SetPoint("TOPLEFT", window, "TOPLEFT", 14, -13)
	title:SetText("Earlier runs")
	for _, column in ipairs(COLUMNS) do
		local heading = R.Label(window, nil, R.MUTED)
		heading:SetPoint("TOPLEFT", window, "TOPLEFT", 18 + column[1], -38)
		heading:SetText(column[3])
	end
	window.scroll = J.CreateScrollArea(window)
	window.scroll:SetPoint("TOPLEFT", window, "TOPLEFT", 14, -54)
	window.scroll:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -30, 12)
	window.empty = R.Label(window, nil, R.MUTED)
	window.empty:SetPoint("CENTER", window, "CENTER")
	window.empty:SetText("Nothing yet. Runs are kept here once you leave the dungeon or raid.")
	window.rows = J.CreatePool(createRow)

	function window:Refresh()
		self.rows:Reset()
		-- One left with the final boss dead can still go on, but belongs here.
		local list = {}
		if R.run and R.IsCleared(R.run) then list[1] = R.run end
		for _, run in ipairs(R.db.history) do list[#list + 1] = run end
		for i, run in ipairs(list) do
			local row = self.rows:Get()
			row.run = run
			row:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -(i - 1) * ROW)
			row:SetPoint("RIGHT", self.scroll.content, "RIGHT")
			local dead, total = R.CountBosses(run)
			local values = { run.name, R.Clock(R.RunTime(run)), dead .. " of " .. total, run.wipes, run.who, (run.date or ""):sub(1, 11) }
			local color = run.unfinished and R.MUTED or R.TEXT
			for n, cell in ipairs(row.cells) do
				cell:SetText(values[n])
				cell:SetTextColor(unpack(color))
			end
		end
		if #list == 0 then self.empty:Show() else self.empty:Hide() end
		self.scroll:SetContentHeight(#list * ROW)
	end
end

function R.ShowHistory()
	if not window then create() end
	window:Refresh()
	window:Show()
	window:Raise()
end

function R.ToggleHistory()
	if window and window:IsShown() then window:Hide() else R.ShowHistory() end
end
