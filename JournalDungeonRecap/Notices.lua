-- The bar at the top of the screen: a run has started, or the final boss is dead.

local R = JournalDungeonRecap
local J = Journal

local Notices = {}
R.Notices = Notices

local FADE = 1
local bar

local function create()
	bar = CreateFrame("Frame", "JournalDungeonRecapNotice", UIParent)
	bar:SetSize(470, 58)
	bar:SetPoint("TOP", UIParent, "TOP", 0, -70)
	bar:SetFrameStrata("HIGH")
	bar:EnableMouse(true)
	bar:Hide()
	R.Box(bar)

	local icon = bar:CreateTexture(nil, "ARTWORK")
	icon:SetSize(38, 38)
	icon:SetPoint("LEFT", bar, "LEFT", 11, 0)
	icon:SetTexture(R.ICON)

	bar.title = R.Label(bar, "GameFontNormalLarge", R.GOLD)
	bar.title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 10, 0)
	bar.text = R.Label(bar)
	bar.text:SetPoint("TOPLEFT", bar.title, "BOTTOMLEFT", 0, -4)

	bar.second = J.CreateButton(bar, "Later", 58, 24)
	bar.second:SetPoint("RIGHT", bar, "RIGHT", -11, 0)
	bar.second:SetScript("OnClick", function () bar:Hide() end)
	bar.first = J.CreateButton(bar, "", 92, 24)
	bar.first:SetScript("OnClick", function ()
		bar:Hide()
		bar.action()
	end)

	bar:SetScript("OnUpdate", function (self, elapsed)
		-- Stays while the mouse is on it or its buttons.
		if MouseIsOver(self) then
			self:SetAlpha(1)
			self.left = max(self.left, FADE + 1)
			return
		end
		self.left = self.left - elapsed
		if self.left <= 0 then
			self:Hide()
		elseif self.left < FADE then
			self:SetAlpha(self.left / FADE)
		end
	end)
end

local function show(title, text, button, action, seconds, later)
	if not bar then create() end
	bar.title:SetText(title)
	bar.text:SetText(text)
	bar.first:SetText(button)
	bar.action = action
	bar.first:ClearAllPoints()
	if later then
		bar.second:Show()
		bar.first:SetPoint("RIGHT", bar.second, "LEFT", -6, 0)
	else
		bar.second:Hide()
		bar.first:SetPoint("RIGHT", bar, "RIGHT", -11, 0)
	end
	bar.left = seconds + FADE
	bar:SetAlpha(1)
	bar:Show()
end

function Notices.Entered(run)
	if R.db.autoPanel then
		R.ShowPanel()
	elseif R.db.notice then
		local _, total = R.CountBosses(run)
		show(run.name, R.title .. " is tracking this run." .. (total > 0 and (" " .. R.Plural(total, "boss", "bosses") .. ".") or ""),
			"Open panel", R.ShowPanel, 10)
	end
end

-----------------------------------------
-- the end: the final boss is dead and every roll is over

local rolls = {}              -- roll id -> { item, when it runs out }

local function rollsLeft()
	local now = GetTime()
	for id, roll in pairs(rolls) do
		if roll[2] <= now then rolls[id] = nil end
	end
	return next(rolls) ~= nil
end

R.OnRun("START_LOOT_ROLL", function (id, milliseconds)
	local link = GetLootRollItemLink(id)
	local item = link and tonumber(link:match("item:(%d+)"))
	if item then rolls[id] = { item, GetTime() + (milliseconds or 60000) / 1000 + 2 } end
end)

function Notices.RollOver(item)
	for id, roll in pairs(rolls) do
		if roll[1] == item then
			rolls[id] = nil
			return
		end
	end
end

function Notices.WatchLoot(run)
	J.After(8, function ()
		if R.run ~= run or not run.completedAt or run.announced then return end
		if rollsLeft() then
			Notices.WatchLoot(run)
			return
		end
		run.announced = true
		local title = run.name .. " cleared in " .. R.Clock(run.completedAt)
		if run.raid then
			show(title, "Saved to your earlier runs when you leave.", "Open panel", R.ShowPanel, 15)
		else
			show(title, R.db.autoResults and "The full results open when you leave." or "The full results are ready.", "Show results",
				function () R.ShowResults(run) end, 20, true)
		end
	end)
end
