-- The button on the minimap's edge. During a run: how many bosses are down, and the panel at a click.
-- Outside one: the earlier runs at a click.
--
-- Its parent is MinimapCluster, not Minimap: DragonUI's icon collector gathers what's on the
-- minimap itself. DragonUI hides it in farm mode, by its name.

local R = JournalDungeonRecap
local J = Journal

-- Bottom right. DragonUI's square minimap has the PvP icon there, so bottom left on that one.
local ROUND, SQUARE = 315, 225

local button

local function isSquare()
	return GetMinimapShape and GetMinimapShape() == "SQUARE"
end

local function place()
	local angle = math.rad(R.db.angle or (isSquare() and SQUARE or ROUND))
	local x, y = math.cos(angle), math.sin(angle)
	-- The minimap's half width, in the button's own scale.
	local reach = Minimap:GetWidth() / 2 * Minimap:GetEffectiveScale() / button:GetEffectiveScale()
	if isSquare() then
		local side = max(math.abs(x), math.abs(y))
		x, y = x / side, y / side
		reach = reach - 4
	else
		reach = reach + 4
	end
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", x * reach, y * reach)
end

-- Only while it's being dragged.
local function followCursor()
	local centerX, centerY = Minimap:GetCenter()
	local cursorX, cursorY = GetCursorPosition()
	local scale = Minimap:GetEffectiveScale()
	R.db.angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX))
	place()
end

local function showTooltip(self)
	local run = R.run
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	if not run then
		GameTooltip:AddLine(R.title)
		GameTooltip:AddLine("Left-click: earlier runs", unpack(R.MUTED))
		GameTooltip:AddLine("Right-click: latest results, earlier runs, options", unpack(R.MUTED))
		GameTooltip:AddLine("Drag: move around the minimap", unpack(R.MUTED))
		GameTooltip:Show()
		return
	end
	GameTooltip:AddDoubleLine(R.FullName(run), R.Clock(R.RunTime(run)), nil, nil, nil, 1, 1, 1)
	local dead, total = R.CountBosses(run)
	if total > 0 then
		GameTooltip:AddLine(dead .. " of " .. total .. " bosses down, " .. R.Plural(run.wipes, "wipe", "wipes"), 1, 1, 1)
		local left = {}
		for _, boss in ipairs(run.bosses) do
			if R.InScope(run, boss) and not boss.killedAt then left[#left + 1] = boss.name end
		end
		if #left > 0 then GameTooltip:AddLine("Left: " .. table.concat(left, ", "), R.BAD[1], R.BAD[2], R.BAD[3], true) end
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Left-click: " .. (R.PanelShown() and "hide" or "show") .. " the panel", unpack(R.MUTED))
	GameTooltip:AddLine("Right-click: results so far, end run, earlier runs, options", unpack(R.MUTED))
	GameTooltip:AddLine("Drag: move around the minimap", unpack(R.MUTED))
	GameTooltip:Show()
end

local function menu()
	local items = { { text = R.title, isTitle = true, notCheckable = true } }
	if R.run and not R.run.raid then
		table.insert(items, { text = "Results so far", notCheckable = true, func = R.ShowLatest })
	end
	if R.run then
		table.insert(items, { text = R.IsLeading() and "End run for everyone" or "End run", notCheckable = true, func = R.EndRun })
	elseif R.HasResults() then
		table.insert(items, { text = "Latest results", notCheckable = true, func = R.ShowLatest })
	end
	table.insert(items, { text = "Earlier runs", notCheckable = true, func = R.ShowHistory })
	table.insert(items, { text = "Options", notCheckable = true, func = R.OpenOptions })
	return items
end

function R.CreateMinimapButton()
	button = CreateFrame("Button", "JournalDungeonRecapMinimapButton", MinimapCluster)
	button:SetSize(36, 36)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(Minimap:GetFrameLevel() + 12)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	button:Hide()

	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(24, 24)
	icon:SetPoint("CENTER", button, "CENTER", 0.3, 1)
	icon:SetTexture(R.ICON)
	local ring = button:CreateTexture(nil, "OVERLAY")
	ring:SetSize(61, 61)
	ring:SetPoint("TOPLEFT", button, "TOPLEFT")
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	button.count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	button.count:SetPoint("TOP", button, "BOTTOM", 0, 5)

	button:SetScript("OnClick", function (self, mouse)
		if mouse == "RightButton" then
			GameTooltip:Hide()
			J.ToggleMenu(self, menu)
		else
			if R.run then R.TogglePanel() else R.ToggleHistory() end
			if GameTooltip:IsOwned(self) then showTooltip(self) end
		end
	end)
	button:SetScript("OnDragStart", function (self) self:SetScript("OnUpdate", followCursor) end)
	button:SetScript("OnDragStop", function (self) self:SetScript("OnUpdate", nil) end)
	button:SetScript("OnEnter", showTooltip)
	button:SetScript("OnLeave", function () GameTooltip:Hide() end)
	button:SetScript("OnShow", place)
end

function R.UpdateMinimapButton()
	if not button then return end
	local run = R.run
	if not R.db.minimap or not (run or R.db.minimapIdle) then
		button:Hide()
		return
	end
	local dead, total = 0, 0
	if run then dead, total = R.CountBosses(run) end
	button.count:SetText(total > 0 and (dead .. "/" .. total) or "")
	place()
	button:Show()
end

function R.ResetMinimapButton()
	R.db.angle = nil
	R.UpdateMinimapButton()
end

-- A boss died, or which bosses count has changed.
function R.BossesChanged()
	R.Changed()
	R.UpdateMinimapButton()
end
