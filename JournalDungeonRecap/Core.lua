-- Dungeon Recap core: saved settings, events, formatting and the look the windows share.
-- The boss lists, and which bosses are dead, come from the Journal and its server module.

JournalDungeonRecap = {}
local R = JournalDungeonRecap
local J = Journal

R.title = "Dungeon Recap"
R.version = GetAddOnMetadata("JournalDungeonRecap", "Version") or ""
R.ICON = "Interface\\AddOns\\JournalDungeonRecap\\Textures\\Icon"
R.HISTORY_LIMIT = 100

R.GOLD = { 0.96, 0.81, 0.45 }
R.MUTED = { 0.74, 0.69, 0.60 }
R.TEXT = { 0.94, 0.90, 0.83 }
R.BAD = { 1, 0.62, 0.48 }
R.GOOD = { 0.62, 0.86, 0.49 }

local floor, format = math.floor, string.format

local DEFAULTS = {
	notice = true,       -- the bar at the top of the screen when a run starts
	autoPanel = false,   -- open the panel by itself when a run starts
	autoResults = true,  -- open the results on leaving a finished dungeon
	minimap = true,
	minimapIdle = true,  -- the minimap button outside dungeons and raids too
	scale = 1,
}

-----------------------------------------
-- events: On() for good, OnRun() only while a run is being tracked

local always = CreateFrame("Frame")
local tracking = CreateFrame("Frame")
local handlers = { [always] = {}, [tracking] = {} }

local function listen(frame, event, fn)
	local list = handlers[frame][event]
	if not list then
		list = {}
		handlers[frame][event] = list
	end
	list[#list + 1] = fn
end

local function dispatch(frame, event, ...)
	local list = handlers[frame][event]
	for i = 1, #list do list[i](...) end
end

always:SetScript("OnEvent", dispatch)
tracking:SetScript("OnEvent", dispatch)

function R.On(event, fn)
	listen(always, event, fn)
	always:RegisterEvent(event)
end

function R.OnRun(event, fn)
	listen(tracking, event, fn)
end

function R.SetTracking(on)
	if on then
		for event in pairs(handlers[tracking]) do tracking:RegisterEvent(event) end
	else
		tracking:UnregisterAllEvents()
	end
end

-- Something the open windows show has changed; they redraw at most once a second.
function R.Changed()
	R.serial = (R.serial or 0) + 1
end

-----------------------------------------
-- formatting

-- Which version of it: "Heroic", "40", "10 Heroic". nil when there's only one, or it's the normal one.
function R.Version(inst, variant)
	local label = variant.label or ""
	if not inst.raid then return label == "Heroic" and label or nil end
	if #inst.variants < 2 then return nil end
	local size = label:match("^%d+")
	-- mod-individual-progression plays the 40 player raids on a heroic difficulty.
	return size and (size .. (label:find("Heroic", 1, true) and size ~= "40" and " Heroic" or "")) or nil
end

-- The game says "Hellfire Citadel: The Shattered Halls", the Journal "The Shattered Halls"; but
-- "Ahn'kahet: The Old Kingdom" is one name to both.
function R.ShortName(name, inst)
	-- Lower and Upper Blackrock Spire are one map.
	if inst.map == 229 then return inst.name end
	return name:find(": ", 1, true) and inst.name ~= "" and not inst.name:find(": ", 1, true) and inst.name or nil
end

-- " - East" in a dungeon with wings. Runs from before 1.0.10 can have several wings, and no name for them.
function R.WingName(run)
	local wing = run.wings and next(run.tracked)
	return wing and not next(run.tracked, wing) and run.wings[wing] and (" - " .. run.wings[wing]) or ""
end

function R.Name(run)
	return (run.short or run.name) .. R.WingName(run)
end

function R.FullName(run)
	return R.Name(run) .. (run.version and (" (" .. run.version .. ")") or "")
end

-- On its own, where "40" alone wouldn't say much: "40-man".
function R.VersionText(run)
	return run.version and run.version:gsub("^%d+", "%0-man") or nil
end

function R.Clock(seconds)
	seconds = max(0, floor(seconds or 0))
	local h, m, s = floor(seconds / 3600), floor(seconds / 60) % 60, seconds % 60
	if h > 0 then return format("%d:%02d:%02d", h, m, s) end
	return format("%d:%02d", m, s)
end

R.Number = J.Number

function R.Money(copper)
	copper = floor((copper or 0) + 0.5)
	if copper < 0 then return "-" .. J.Money(-copper) end
	return J.Money(copper)
end

function R.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cfff6cf73" .. R.title .. ":|r " .. msg)
end

function R.ClassColor(class)
	local c = (CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS)[class or ""]
	if c then return c.r, c.g, c.b end
	return unpack(R.TEXT)
end

function R.Plural(n, one, many)
	return n .. " " .. (n == 1 and one or many)
end

-----------------------------------------
-- the look

local BACKDROP = {
	bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = false, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

function R.Box(frame, kind)
	frame:SetBackdrop(BACKDROP)
	if kind == "card" then
		frame:SetBackdropColor(0.13, 0.11, 0.09, 0.95)
		frame:SetBackdropBorderColor(0.36, 0.28, 0.18)
	else
		frame:SetBackdropColor(0.08, 0.07, 0.06, 0.95)
		frame:SetBackdropBorderColor(0.62, 0.46, 0.25)
	end
end

-- The accolades': background, border and name.
R.AWARD_LOOK = {
	gold = { { 0.25, 0.18, 0.07 }, { 0.85, 0.65, 0.25 }, { 0.96, 0.81, 0.45 } },
	silver = { { 0.165, 0.176, 0.192 }, { 0.62, 0.66, 0.70 }, { 0.89, 0.91, 0.94 } },
	bronze = { { 0.24, 0.12, 0.05 }, { 0.78, 0.43, 0.16 }, { 0.96, 0.67, 0.40 } },
	plain = { { 0.165, 0.137, 0.106 }, { 0.38, 0.32, 0.23 }, { 0.94, 0.90, 0.83 } },
	bad = { { 0.11, 0.106, 0.098 }, { 0.36, 0.345, 0.32 }, { 0.74, 0.72, 0.69 } },
}

function R.Label(parent, font, color, justify)
	local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	text:SetTextColor(unpack(color or R.TEXT))
	text:SetJustifyH(justify or "LEFT")
	return text
end

function R.CloseButton(frame)
	local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	close:SetScript("OnClick", function () frame:Hide() end)
	return close
end

-- A window that can be dragged by any empty part of it and remembers where it was left.
function R.Movable(frame, key, point, x, y)
	frame:SetClampedToScreen(true)
	frame:SetMovable(true)
	frame:EnableMouse(true)
	frame:RegisterForDrag("LeftButton")
	frame:SetScript("OnDragStart", frame.StartMoving)
	frame:SetScript("OnDragStop", function (self)
		self:StopMovingOrSizing()
		local from, _, to, dx, dy = self:GetPoint()
		R.db.positions[key] = { from, to, dx, dy }
	end)
	frame.Place = function (self)
		local saved = R.db.positions[key]
		self:ClearAllPoints()
		if saved then
			self:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
		else
			self:SetPoint(point, UIParent, point, x, y)
		end
	end
	frame:Place()
end

-- The class icon, round as the unit frames show it.
function R.SetClassIcon(texture, class)
	local coords = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class or ""]
	if coords then
		texture:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
		texture:SetTexCoord(unpack(coords))
	else
		texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
		texture:SetTexCoord(0, 1, 0, 1)
	end
end

local ROLE_COORDS = { TANK = { 0, 19 / 64, 22 / 64, 41 / 64 }, HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
	DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 } }

-- DragonUI's role icons, the same as on its party frames; the game's own without it.
function R.SetRoleIcon(texture, role)
	local api = DragonUI and DragonUI.API
	if not role then
		texture:Hide()
		return
	end
	if not (api and api.SetRoleIcon and api.SetRoleIcon(texture, role)) then
		texture:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
		texture:SetTexCoord(unpack(ROLE_COORDS[role]))
	end
	texture:Show()
end

function R.GetRole(unit)
	local api = DragonUI and DragonUI.API
	if api and api.GetPartyRole then return api.GetPartyRole(unit) end
	local tank, healer, damage = UnitGroupRolesAssigned(unit)
	return tank and "TANK" or healer and "HEALER" or damage and "DAMAGER" or nil
end

-----------------------------------------

-- Smaller than the game's small font, for explanations in tight places.
local tiny = CreateFont("JournalDungeonRecapFontTiny")
do
	local file, size, flags = GameFontHighlightSmall:GetFont()
	tiny:SetFont(file, size - 1.5, flags)
	tiny:SetShadowColor(0, 0, 0, 1)
	tiny:SetShadowOffset(1, -1)
end

R.On("ADDON_LOADED", function (name)
	if name ~= "JournalDungeonRecap" then return end
	JournalDungeonRecapDB = JournalDungeonRecapDB or {}
	JournalDungeonRecapCharDB = JournalDungeonRecapCharDB or {}
	R.db, R.char = JournalDungeonRecapDB, JournalDungeonRecapCharDB
	for key, value in pairs(DEFAULTS) do
		if R.db[key] == nil then R.db[key] = value end
	end
	for _, key in ipairs({ "positions", "history", "bests", "prices" }) do
		R.db[key] = R.db[key] or {}
	end
	R.CreateMinimapButton()
	R.CreateOptions()
end)

SLASH_JOURNALDUNGEONRECAP1 = "/recap"
SLASH_JOURNALDUNGEONRECAP2 = "/dungeonrecap"
SlashCmdList.JOURNALDUNGEONRECAP = function (msg)
	msg = (msg or ""):lower():match("^%s*(.-)%s*$")
	if msg == "" then
		R.TogglePanel()
	elseif msg == "history" then
		R.ToggleHistory()
	elseif msg == "options" then
		R.OpenOptions()
	elseif msg == "results" then
		R.ShowLatest()
	elseif msg == "end" then
		R.EndRun()
	elseif msg == "example" then
		R.ShowResults(R.ExampleRun())
	else
		R.Print("|cffffd200/recap|r shows or hides the panel. |cffffd200/recap results|r opens the latest results, "
			.. "|cffffd200/recap history|r your earlier runs, |cffffd200/recap options|r the options. "
			.. "|cffffd200/recap end|r ends the run you're in. |cffffd200/recap example|r shows the results screen with made-up numbers.")
	end
end
