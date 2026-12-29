-- The page under Interface > AddOns.

local R = JournalDungeonRecap

local panel
local checks = {}

local function addCheck(key, label, tip, after)
	local name = "JournalDungeonRecapOption" .. key
	local check = CreateFrame("CheckButton", name, panel, "InterfaceOptionsCheckButtonTemplate")
	_G[name .. "Text"]:SetText(label)
	check.tooltipText = tip
	check:SetPoint("TOPLEFT", checks[#checks] or panel.about, "BOTTOMLEFT", 0, #checks == 0 and -12 or -4)
	check:SetScript("OnClick", function (self)
		R.db[key] = self:GetChecked() and true or false
		if after then after() end
	end)
	check.key = key
	checks[#checks + 1] = check
end

function R.CreateOptions()
	panel = CreateFrame("Frame", "JournalDungeonRecapOptions", UIParent)
	panel.name = R.title
	panel:Hide()

	local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", panel, "TOPLEFT", 16, -16)
	title:SetText(R.title .. " " .. R.version)
	panel.about = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	panel.about:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
	panel.about:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
	panel.about:SetJustifyH("LEFT")
	panel.about:SetText("A run is tracked from the moment you enter a dungeon or raid. /recap shows or hides the panel.")

	addCheck("notice", "Show a notice when a run starts", "A bar at the top of the screen for ten seconds, with a button that opens the panel.")
	addCheck("autoPanel", "Open the panel when a run starts", "Instead of the notice.")
	addCheck("autoResults", "Open the results when you leave a finished dungeon",
		"Five player dungeons only, with the final boss dead. /recap results opens them any time.")
	addCheck("minimap", "Show the minimap button", "Left-click it for the panel, right-click it for more, drag it to move it.",
		R.UpdateMinimapButton)
	addCheck("minimapIdle", "Show it outside dungeons and raids too", "Left-click it there for your earlier runs. Only with the minimap button on.",
		R.UpdateMinimapButton)

	local slider = CreateFrame("Slider", "JournalDungeonRecapOptionScale", panel, "OptionsSliderTemplate")
	slider:SetPoint("TOPLEFT", checks[#checks], "BOTTOMLEFT", 4, -24)
	slider:SetWidth(200)
	slider:SetMinMaxValues(0.6, 1.6)
	slider:SetValueStep(0.05)
	_G["JournalDungeonRecapOptionScaleLow"]:SetText("60%")
	_G["JournalDungeonRecapOptionScaleHigh"]:SetText("160%")
	slider:SetScript("OnValueChanged", function (_, value)
		value = math.floor(value * 20 + 0.5) / 20
		_G["JournalDungeonRecapOptionScaleText"]:SetText("Panel size: " .. math.floor(value * 100 + 0.5) .. "%")
		if R.db.scale ~= value then
			R.db.scale = value
			R.ApplyPanel()
		end
	end)

	local reset = CreateFrame("Button", "JournalDungeonRecapOptionReset", panel, "UIPanelButtonTemplate")
	reset:SetSize(150, 22)
	reset:SetText("Reset positions")
	reset:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", -4, -28)
	reset:SetScript("OnClick", function ()
		wipe(R.db.positions)
		R.ApplyPanel(true)
		R.ResetMinimapButton()
	end)

	panel:SetScript("OnShow", function ()
		for _, check in ipairs(checks) do check:SetChecked(R.db[check.key]) end
		slider:SetValue(R.db.scale)
	end)
	InterfaceOptions_AddCategory(panel)
end

function R.OpenOptions()
	-- Twice: the first call only opens the window when it hasn't been open yet.
	InterfaceOptionsFrame_OpenToCategory(panel)
	InterfaceOptionsFrame_OpenToCategory(panel)
end
