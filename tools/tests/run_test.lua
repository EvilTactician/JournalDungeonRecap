-- Plays runs through the addon with the real Journal client and a faked game and server.
--
--     lua5.1 tools/tests/run_test.lua <wow-mod-forever-journal>/addon/Journal <FrameXML GlobalStrings.lua>

local JOURNAL, STRINGS = arg[1], arg[2]
local ADDON = "JournalDungeonRecap/"

-----------------------------------------
-- the game

math.randomseed(1)
max, min, floor, format = math.max, math.min, math.floor, string.format
tinsert = table.insert
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
bit = { band = function (a, b)
	local out, place = 0, 1
	while a > 0 and b > 0 do
		if a % 2 == 1 and b % 2 == 1 then out = out + place end
		a, b, place = math.floor(a / 2), math.floor(b / 2), place * 2
	end
	return out
end }
dofile(STRINGS)

local clock, epoch = 1000, 1800000000
function GetTime() return clock end
function time() return epoch + math.floor(clock) end
date = os.date

local frames = {}
local methods = {}
local function newFrame(kind, name, parent)
	local f = setmetatable({ kind = kind, events = {}, scripts = {}, shown = true, w = 100, h = 20, regions = {} }, { __index = function (_, key)
		return methods[key] or (type(key) == "string" and key:match("^%u") and function () end) or nil
	end })
	f.parent = parent
	if name then _G[name] = f end
	frames[#frames + 1] = f
	return f
end
function methods:GetObjectType() return self.kind end
function methods:RegisterEvent(e) self.events[e] = true end
function methods:UnregisterEvent(e) self.events[e] = nil end
function methods:UnregisterAllEvents() self.events = {} end
function methods:SetScript(n, fn) self.scripts[n] = fn end
function methods:GetScript(n) return self.scripts[n] end
function methods:HookScript(n, fn) self.scripts[n] = self.scripts[n] or fn end
function methods:Show() local was = self.shown self.shown = true if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
function methods:Hide() self.shown = false end
function methods:IsShown() return self.shown end
function methods:IsVisible() return self.shown end
function methods:CreateTexture() return newFrame("Texture") end
function methods:CreateFontString() local f = newFrame("FontString") f.text = "" return f end
function methods:SetText(t) assert(t ~= nil and type(t) ~= "table" and type(t) ~= "boolean", "SetText " .. tostring(t)) self.text = tostring(t) end
function methods:GetText() return self.text end
function methods:SetTextColor(r, g, b) assert(type(r) == "number" and type(g) == "number" and type(b) == "number", "colour") end
function methods:GetFontString() self.fs = self.fs or newFrame("FontString") return self.fs end
function methods:GetStringWidth() return 50 end
function methods:SetWidth(w) assert(type(w) == "number") self.w = w end
function methods:SetHeight(h) assert(type(h) == "number") self.h = h end
function methods:SetSize(w, h) self.w, self.h = w, h end
function methods:GetWidth() return self.w end
function methods:GetHeight() return self.h end
function methods:GetEffectiveScale() return 1 end
function methods:GetFrameLevel() return 1 end
function methods:GetCenter() return 500, 500 end
function methods:GetRegions() end
function methods:GetVerticalScroll() return 0 end
function methods:SetPoint(...) self.point = { ... } end
function methods:GetPoint() return "CENTER", UIParent, "CENTER", 0, 0 end
function methods:GetChecked() return true end
function methods:SetTexture(...) self.texture = { ... } end
function CreateFrame(kind, name, parent, template)
	local f = newFrame(kind, name, parent)
	if name and template then
		for _, part in ipairs({ "Text", "Low", "High", "ScrollBar" }) do _G[name .. part] = newFrame("FontString") end
	end
	return f
end
function CreateFont(name) return newFrame("Font", name) end
function methods:GetFont() return "font", 10, "" end
GameFontHighlightSmall = newFrame("Font")
UIParent, WorldFrame, Minimap, MinimapCluster = newFrame("Frame"), newFrame("Frame"), newFrame("Frame"), newFrame("Frame")
GameTooltip = newFrame("GameTooltip")
local tip = {}
function GameTooltip:SetOwner() tip = {} end
function GameTooltip:AddLine(t) assert(t) tip[#tip + 1] = t end
function GameTooltip:AddDoubleLine(a, b) assert(a and b) tip[#tip + 1] = a .. " = " .. b end
function GameTooltip:IsOwned() return false end
UISpecialFrames, SlashCmdList = {}, {}
DEFAULT_CHAT_FRAME = { AddMessage = function (_, m) print("   chat: " .. m) end }
ITEM_QUALITY_COLORS = {}
for i, hex in pairs({ [0] = "9d9d9d", "ffffff", "1eff00", "0070dd", "a335ee", "ff8000", "e6cc80", "e6cc80" }) do
	ITEM_QUALITY_COLORS[i] = { r = 1, g = 1, b = 1, hex = "|cff" .. hex }
end
RAID_CLASS_COLORS, LOCALIZED_CLASS_NAMES_MALE = {}, {}
CLASS_ICON_TCOORDS = { ROGUE = { 0, 1, 0, 1 }, WARRIOR = { 0, 1, 0, 1 } }
NUM_BAG_SLOTS, UNKNOWN = 4, "Unknown"
function PlaySound() end function GetLocale() return "enUS" end function MouseIsOver() return false end
function InterfaceOptions_AddCategory() end function InterfaceOptionsFrame_OpenToCategory() end
function GetBindingAction() return "X" end function GetAddOnMetadata() return "test" end
function GetAddOnInfo() end
local menuShown
function EasyMenu(items)
	menuShown = {}
	for _, item in ipairs(items) do menuShown[#menuShown + 1] = item.text end
	menuShown = table.concat(menuShown, ", ")
end
ModelViewLib = { Bind = function () end }
local SPELLS = { [118] = "Polymorph", [6770] = "Sap", [1243] = "Power Word: Fortitude", [19705] = "Well Fed" }
function GetSpellInfo(id) return SPELLS[id] end

-- the group
local units, inRaid = {}, 0
local ghost, fighting = false, false
function UnitGUID(u) return u and units[u] and units[u].guid end
function UnitName(u) return units[u] and units[u].name end
function UnitClass(u) if units[u] then return units[u].class, units[u].class end end
function UnitLevel(u) return units[u] and (units[u].level or 46) or 0 end
function UnitGroupRolesAssigned(u) local r = units[u] and units[u].role return r == "TANK", r == "HEALER", r == "DAMAGER" end
function UnitIsDeadOrGhost(u) return u == "player" and ghost or units[u] and units[u].dead or false end
function UnitIsFeignDeath() return false end
function UnitHealthMax(u) return units[u] and 1000 or 0 end
function UnitHealth(u) return units[u] and (units[u].health or 1000) or 0 end
function UnitPowerType(u) return units[u].class == "MAGE" and 0 or 1 end
function UnitMana(u) return units[u].mana or 100 end function UnitManaMax() return 100 end
function UnitAffectingCombat() return fighting end
function InCombatLockdown() return fighting end
local leader = "Vex"
function UnitIsPartyLeader(u) return (units[u] and units[u].name or u) == leader end
function GetNumPartyMembers() return units.party1 and 4 or 0 end
function GetNumRaidMembers() return inRaid end
units.player = { guid = "0x01", name = "Vex", class = "ROGUE" }
units.party1 = { guid = "0x02", name = "Tank", class = "WARRIOR", role = "TANK" }
units.party2 = { guid = "0x03", name = "Heals", class = "SHAMAN", role = "HEALER" }
units.party3 = { guid = "0x04", name = "Mage", class = "MAGE", role = "DAMAGER" }
units.party4 = { guid = "0x05", name = "Hunt", class = "HUNTER", role = "DAMAGER" }
units.partypet4 = { guid = "0xF140000001000009", name = "Cat", class = "WARRIOR" }

local xp, xpMax = 100, 1000
function UnitXP() return xp end function UnitXPMax() return xpMax end

-- items: name, quality, vendor price, spell
-- (fifth: how many stack)
local ITEMS = { [100] = { "Blade", 3, 5000, nil, 1 }, [102] = { "Robe", 2, 40, nil, 1 }, [103] = { "Dust", 1, 0 }, [101] = { "Rag", 1, 7 }, [200] = { "Superior Healing Potion", 1, 50, "Healing Potion" },
	[201] = { "Major Healing Potion", 1, 90, "Healing Potion" }, [202] = { "Conjured Bread", 1, 0, "Food" } }
local bags = { [200] = 5, [201] = 2, [202] = 10 }
local function id(x) return tonumber(x) or tonumber(tostring(x):match("item:(%d+)")) end
function GetItemInfo(x)
	local i = ITEMS[id(x)]
	if i then return i[1], "|cff0070dd|Hitem:" .. id(x) .. ":0:0:0:0:0:0:0:0|h[" .. i[1] .. "]|h|r", i[2], 1, 1, "", "", i[5] or 20, "", "tex", i[3] end
end
local function link(x) return (select(2, GetItemInfo(x))) end
function GetItemSpell(x) local i = ITEMS[id(x)] return i and i[4] end
function GetItemCount(x) return bags[x] or 0 end
function GetContainerNumSlots(b) return b == 0 and 16 or 0 end
local looks = 0
function GetContainerItemID(_, s) looks = looks + 1 return ({ 200, 201, 202, bags[100] and 100, bags[102] and 102 })[s] end
-- the tooltip: only the binding line matters
local bound = {}
JournalDungeonRecapTooltipTextLeft2 = newFrame("FontString")
function methods:SetBagItem(b, s) local i = GetContainerItemID(b, s) JournalDungeonRecapTooltipTextLeft2.text = bound[i] and ITEM_SOULBOUND or "Head" end
function methods:NumLines() return 2 end
local helmet = "helmet"
function GetInventoryItemLink(_, slot) return slot == 1 and helmet or nil end
local repair = 0
function methods:SetInventoryItem(_, slot) looks = looks + 1 return true, false, slot == 1 and repair or 0 end

-- where
local place = { "Orgrimmar", "none", 1, "", 0 }
function GetInstanceInfo() return unpack(place) end
function IsInInstance() return place[2] ~= "none", place[2] end
function RequestRaidInfo() end
local lfgParty, lfgProposal = nil, nil
function IsPartyLFG() return lfgParty end
function GetLFGProposal() if lfgProposal then return true, 1, lfgProposal end end

-----------------------------------------
-- the server

local server = { sent = 0, log = {}, killed = 0, instances = "", bosses = {}, here = nil, saved = 1, auction = true }
local queue = {}
local function whisper(prefix, message) queue[#queue + 1] = { prefix, message } end
function SendAddonMessage(prefix, message)
	server.sent = server.sent + 1
	server.log[#server.log + 1] = message
	local f = {}
	for part in (message .. ":"):gmatch("([^:]*):") do f[#f + 1] = part end
	local cmd, req = f[1], f[2]
	if prefix == "RAH" then
		if not server.auction then return whisper(prefix, message) end
		whisper("RAH", "KR:" .. req .. ":5:14")
		local rows = {}
		for item in f[3]:gmatch("%d+") do
			rows[#rows + 1] = item .. ",0,0," .. ((item == "200" and "1000,0,50,0,0,8,1200,950") or (item == "103" and "500,0,0,0,0,8,600,475")
				or (item == "102" and "300,0,40,0,0,8,400,285") or "0,0,90,0,0,0,0,0")
		end
		whisper("RAH", "KD:" .. req .. ":" .. table.concat(rows, ";"))
		whisper("RAH", "KE:" .. req)
		return
	end
	if prefix == "JDRECAP" then return end
	if cmd == "HELLO" then whisper(prefix, "HELLO:" .. req .. ":2:1:stamp:18")
	elseif cmd == "H" then whisper(prefix, server.here and ("H:" .. req .. ":" .. server.here .. ":" .. (server.variant or 0)) or ("ERR:" .. req .. ":none"))
	elseif cmd == "D" then
		whisper(prefix, "DR:" .. req)
		whisper(prefix, "DD:" .. req .. ":" .. server.instances)
		whisper(prefix, "DE:" .. req)
	elseif cmd == "B" then
		whisper(prefix, "BR:" .. req)
		whisper(prefix, "BD:" .. req .. ":" .. server.bosses[f[3]])
		whisper(prefix, "BE:" .. req)
	elseif cmd == "S" then
		whisper(prefix, "SR:" .. req .. ":" .. f[3] .. ":18")
		whisper(prefix, "SD:" .. req .. ":V," .. (server.variant or 0) .. ",0,0," .. server.saved .. ",0," .. server.killed)
		whisper(prefix, "SE:" .. req)
	end
end
local said = {}
local function lastSent() return server.log[#server.log] end
function SendChatMessage(m, c) said[#said + 1] = c .. " " .. m end

server.instances = "I,1,209,0,0,44,54,46,24,Zul'Farrak,Tanaris;V,1,0,0,0,5,0,0,Normal"
	.. ";I,2,189,0,0,30,45,38,18,Scarlet Monastery,Tirisfal;W,2,0,18,30,40,Graveyard,34;W,2,1,165,33,43,Library,37;V,2,0,0,0,5,0,0,Normal"
	.. ";I,3,409,1,0,60,60,60,48,Molten Core,Blackrock;V,3,0,0,0,40,0,0,40 Player"
	.. ";I,7,608,0,2,75,77,77,75,The Violet Hold,Dalaran;V,7,0,0,2,5,0,0,Normal;I,8,532,1,1,70,70,70,70,Karazhan,Deadwind Pass;V,8,0,0,1,10,0,0,10 Player"
	.. ";I,5,557,0,1,64,66,66,64,Mana-Tombs,Terokkar;V,5,0,0,1,5,0,0,Normal;V,5,1,1,1,5,0,0,Heroic"
	.. ";I,6,533,1,2,80,80,80,80,Naxxramas,Dragonblight;V,6,0,0,2,10,0,0,10 Player;V,6,1,1,2,25,0,0,25 Player;V,6,101,2,0,40,0,0,40 Player"
	.. ";I,4,230,0,0,48,60,54,30,Blackrock Depths,Blackrock;W,4,0,30,48,56,Prison,54;W,4,1,276,52,60,Upper City,58;V,4,0,0,0,5,0,0,Normal"
server.bosses["1"] = "0,0,7795,0,1,Velratha;1,0,7273,0,1,Gahz'rilla;2,0,7267,0,1,Chief Ukorz Sandscalp;3,0,7271,0,1,Zum'rah;100,255,10080,1,1,Sandarr"
server.bosses["2"] = "0,0,3983,0,1,Vishas;1,0,4543,0,1,Bloodmage Thalnos;2,1,3974,0,1,Loksey;3,1,6487,0,1,Arcanist Doan"
server.bosses["3"] = "0,0,12118,0,1,Lucifron;1,0,11502,0,1,Ragnaros"
server.bosses["5"] = "0,0,18341,0,3,Pandemonius;1,0,18343,0,3,Tavarok;30,0,22930,0,2,Yor;2,0,18344,0,3,Nexus-Prince Shaffar"
server.bosses["6"] = "6,0,16061,0,7,Instructor Razuvious;12,0,15928,0,7,Thaddius;14,0,15990,0,7,Kel'Thuzad"
server.bosses["7"] = "0,0,29315,0,1,First Prisoner;1,0,29316,0,1,Second Prisoner;2,0,31134,0,1,Cyanigosa"
server.bosses["8"] = "0,0,22520,0,1,Chess Event;1,0,15690,0,1,Prince Malchezaar"
server.bosses["4"] = "0,0,9018,0,1,High Interrogator Gerstahn;1,1,9035,0,1,The Seven;5,1,10096,0,1,Ring of Law;2,1,9019,0,1,Emperor Dagran Thaurissan"

-----------------------------------------

local function fire(event, ...)
	for i = 1, #frames do
		local f = frames[i]
		if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
	end
end
local function run(seconds)
	local until_ = clock + seconds
	while clock < until_ do
		clock = clock + 0.25
		local now = queue
		queue = {}
		for _, m in ipairs(now) do fire("CHAT_MSG_ADDON", m[1], m[2], "WHISPER", UnitName("player")) end
		for i = 1, #frames do
			local f = frames[i]
			if f.shown and f.scripts.OnUpdate then f.scripts.OnUpdate(f, 0.25) end
		end
	end
end
local checks = 0
local function is(got, want, what)
	checks = checks + 1
	if got ~= want then error(("%s: got %s, wanted %s"):format(what, tostring(got), tostring(want)), 2) end
end

for _, file in ipairs({ "Core.lua", "Widgets.lua", "Data.lua" }) do assert(loadfile(JOURNAL .. "/" .. file))() end
for line in io.lines(ADDON .. "JournalDungeonRecap.toc") do
	if line:match("%.lua") then assert(loadfile(ADDON .. line:gsub("%s+$", "")))() end
end
local R = JournalDungeonRecap
fire("ADDON_LOADED", "Journal")
fire("ADDON_LOADED", "JournalDungeonRecap")
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD")
run(6)

local function npc(entry, n) return ("0xF130%06X%06X"):format(entry, n or 1) end
local function log(event, from, fromName, to, toName, ...) fire("COMBAT_LOG_EVENT_UNFILTERED", 0, event, from, fromName, 0, to, toName, 0, ...) end
local function enter(name, kind, here) place = { name, kind or "party", 1, "", 5 } server.here = here fire("PLAYER_ENTERING_WORLD") run(3) end
local function leave() place = { "Tanaris", "none", 1, "", 0 } server.here = nil fire("PLAYER_ENTERING_WORLD") run(4) end
local function boss(name) for _, b in ipairs(R.run.bosses) do if b.name == name then return b end end end
local function startFight() fighting = true fire("PLAYER_REGEN_DISABLED") end
local function stopFight() fighting = false fire("PLAYER_REGEN_ENABLED") run(8) end
local latest = function () return R.db.history[1] end

-----------------------------------------
print("a dungeon from start to finish")
is(R.run, nil, "no run outside")
enter("Zul'Farrak", "party", 1)
is(R.run.name, "Zul'Farrak", "run started")
is(R.run.difficulty, "Normal", "difficulty without a name from the game")
is(#R.run.bosses, 5, "bosses and rare")
is(boss("Chief Ukorz Sandscalp").final, true, "final by the list, not the last bit")
is(boss("Zum'rah").final, nil, "last bit is not final here")
is(select(2, R.CountBosses(R.run)), 4, "rare not counted")
is(JournalDungeonRecapNotice.shown, true, "notice")
local asked = server.sent
R.ShowPanel()
run(300)
is(server.sent, asked, "nothing is asked while nothing happens")

-- numbers
startFight()
log("SWING_DAMAGE", "0x02", "Tank", npc(5645), "Troll", 100, 0)
log("SPELL_DAMAGE", "0x01", "Vex", npc(5645), "Troll", 1, "Eviscerate", 1, 900, 300)
log("SWING_DAMAGE", units.partypet4.guid, "Cat", npc(5645), "Troll", 50, -1)
log("SPELL_SUMMON", "0x03", "Heals", "0xF130000A00000077", "Totem", 1, "Searing Totem", 1)
log("SPELL_DAMAGE", "0xF130000A00000077", "Totem", npc(5645), "Troll", 1, "Attack", 1, 25, 0)
log("SWING_DAMAGE", npc(5645), "Troll", "0x02", "Tank", 400, 0)
log("SWING_DAMAGE", npc(5645), "Troll", "0x04", "Mage", 70, 0)
log("SPELL_HEAL", "0x03", "Heals", "0x02", "Tank", 1, "Wave", 1, 500, 200)
log("SPELL_INTERRUPT", "0x01", "Vex", npc(5645), "Troll", 1, "Kick", 1, 2, "Bolt", 1)
log("SPELL_AURA_APPLIED", "0x04", "Mage", npc(5645), "Troll", 118, "Polymorph", 1, "DEBUFF")
log("SPELL_AURA_APPLIED", "0x04", "Mage", npc(5645), "Troll", 1, "Chilled", 1, "DEBUFF")
log("SPELL_CAST_SUCCESS", "0x02", "Tank", "0x02", "Tank", 441, "Healing Potion", 1)
log("SWING_DAMAGE", "0x01", "Vex", "0x04", "Mage", 999, 0) -- mind control: not damage done
local vex, tank = R.run.players["0x01"], R.run.players["0x02"]
is(vex.damage, 600, "overkill left out")
is(vex.biggestSpell, "Eviscerate", "biggest hit")
is(R.run.players["0x05"].damage, 50, "pet's damage")
is(R.run.players["0x03"].damage, 25, "totem's damage")
is(R.run.players["0x03"].healing, 300, "overhealing left out")
is(tank.taken, 400, "damage taken")
is(tank.pulls, 1, "the tank pulled")
is(vex.pulls, 0, "one pull per fight")
is(tank.potions, 1, "potion")
is(vex.interrupts, 1, "interrupt")
is(R.run.players["0x04"].control, 1, "crowd control only")
stopFight()

-- a consumable: two kinds share the spell's name; only the one used counts
bags[201] = 1
log("SPELL_CAST_SUCCESS", "0x01", "Vex", "0x01", "Vex", 17534, "Healing Potion", 1)
fire("BAG_UPDATE", 0)
run(4)
is(R.run.used[201], 1, "major potion used")
is(R.run.used[200], nil, "superior potion not used")
is(R.Costs(R.run).consumables, 90, "no offer: vendor price")
bags[200] = 4
log("SPELL_CAST_SUCCESS", "0x01", "Vex", "0x01", "Vex", 4042, "Healing Potion", 1)
run(4)
is(R.Costs(R.run).consumables, 90 + 950, "what the bot pays after the cut")
asked = server.sent
bags[200] = 3
log("SPELL_CAST_SUCCESS", "0x01", "Vex", "0x01", "Vex", 4042, "Healing Potion", 1)
run(4)
is(server.sent, asked, "a known price isn't asked again")
is(R.Costs(R.run).consumables, 90 + 1900, "two of them")
bags[200] = 1 -- traded away, not used
fire("BAG_UPDATE", 0)
run(3)
is(R.run.used[200], 2, "trading isn't using")

-- in a fight: nothing is looked through, and what you had is still counted
startFight()
looks = 0
fire("BAG_UPDATE", 0) fire("UPDATE_INVENTORY_DURABILITY") run(5)
bags[201] = 0
log("SPELL_CAST_SUCCESS", "0x01", "Vex", "0x01", "Vex", 17534, "Healing Potion", 1)
fire("BAG_UPDATE", 0) run(5)
is(looks, 0, "no scan in combat")
is(R.run.used[201], 2, "used in the fight")
stopFight()
is(looks > 0, true, "scanned after it")

-- money, experience, repairs
fire("CHAT_MSG_MONEY", LOOT_MONEY_SPLIT:format("1 Gold, 2 Silver, 3 Copper"))
fire("CHAT_MSG_MONEY", YOU_LOOT_MONEY:format("5 Copper"))
is(R.run.coin, 10208, "coin")
xp = 900 fire("PLAYER_XP_UPDATE", "player")
xp, xpMax = 50, 1200 fire("PLAYER_XP_UPDATE", "player")
is(R.run.xp, 950, "experience over a level")
repair = 300 fire("UPDATE_INVENTORY_DURABILITY") run(3)
repair = 0 fire("UPDATE_INVENTORY_DURABILITY") run(3)
repair = 40 fire("UPDATE_INVENTORY_DURABILITY") run(3)
is(R.run.repairs, 340, "repaired on the way")
helmet = "worn helmet" repair = 700 fire("UPDATE_INVENTORY_DURABILITY") run(3)
is(R.run.repairs, 340, "another item's old wear isn't this run's")
repair = 750 fire("UPDATE_INVENTORY_DURABILITY") run(3)
helmet = "helmet" repair = 40 fire("UPDATE_INVENTORY_DURABILITY") run(3)
is(R.run.repairs, 390, "its new wear is")
fire("CHAT_MSG_COMBAT_FACTION_CHANGE", FACTION_STANDING_INCREASED:format("Gadgetzan", 25))
is(R.run.reputation.Gadgetzan, 25, "reputation")

-- drops
fire("CHAT_MSG_LOOT", LOOT_ITEM_SELF:format(link(101)))
fire("CHAT_MSG_LOOT", LOOT_ITEM_SELF_MULTIPLE:format(link(101), 3))
is(R.Costs(R.run).loot, 28, "loot a vendor buys")
is(#R.run.drops, 0, "common items aren't drops")
fire("CHAT_MSG_LOOT", ("%s won: %s |cff818181(Need - %d)|r"):format("Mage", link(100), 77))
fire("CHAT_MSG_LOOT", LOOT_ITEM:format("Mage", link(100)))
is(#R.run.drops, 1, "won, then received: once")
is(R.run.drops[1].name, "Mage", "whose")
fire("CHAT_MSG_LOOT", ("%s won: %s |cff818181(Disenchant - %d)|r"):format("Mage", link(100), 77))
is(#R.run.drops, 1, "disenchanted: not a drop")
fire("CHAT_MSG_LOOT", LOOT_ROLL_ROLLED_DE:format(50, link(100), "Hunt"))
fire("CHAT_MSG_LOOT", LOOT_ROLL_WON:format("Hunt", link(100)))
is(#R.run.drops, 1, "disenchanted, with detailed roll messages")
fire("CHAT_MSG_LOOT", LOOT_ROLL_YOU_WON:format(link(100)))
is(R.run.drops[2].name, "Vex", "yours")
is(R.Costs(R.run).loot, 5028, "yours counts")
bags[100] = 1
fire("BAG_UPDATE", 0) run(3)
is(R.Costs(R.run).loot, 5028, "still in your bags")
bound[100] = true
fire("BAG_UPDATE", 0) run(3)
is(R.Costs(R.run).loot, 28, "put on: soulbound counts nothing")
bags[100], bound[100] = nil, nil
fire("CHAT_MSG_LOOT", LOOT_ITEM_SELF:format(link(103)))
fire("CHAT_MSG_LOOT", LOOT_ITEM_SELF:format(link(102)))
bags[102] = 1
asked = server.sent
fire("BAG_UPDATE", 0) run(12)
is(server.sent, asked + 1, "new kinds are asked about together")
is(R.Costs(R.run).loot, 28 + 475 + 285, "the bot's prices")
is(R.TopLoot(R.run)[1][1], 103, "the most valuable first")
-- a vendor's window: DragonUI sells the moment it opens
fire("MERCHANT_SHOW") bags[102] = nil fire("BAG_UPDATE", 0) run(3) fire("MERCHANT_CLOSED") fire("MERCHANT_CLOSED") run(2)
is(R.Costs(R.run).loot, 28 + 475 + 40, "sold: what the vendor paid")
fire("BAG_UPDATE", 0) run(3)
is(R.Costs(R.run).loot, 28 + 475 + 40, "and it stays so")
fire("CHAT_MSG_LOOT", LOOT_ITEM:format("Hunt", link(100)))

-- a wipe, then the kill
startFight()
log("SWING_DAMAGE", npc(7273), "Gahz'rilla", "0x02", "Tank", 900, 0)
is(R.IsFighting(boss("Gahz'rilla")), true, "attempt")
log("UNIT_DIED", "0x0", nil, "0x02", "Tank")
log("UNIT_DIED", "0x0", nil, "0x04", "Mage")
stopFight()
is(boss("Gahz'rilla").wipes, 1, "wipe")
is(R.run.wipes, 1, "wipes")
is(R.run.deaths, 2, "deaths")
is(R.run.fallen[1][3], "Gahz'rilla", "what killed the tank")
startFight()
log("SWING_DAMAGE", npc(7273, 2), "Gahz'rilla", "0x02", "Tank", 900, 0)
stopFight()
is(boss("Gahz'rilla").wipes, 1, "a pull nobody died in isn't a wipe")
startFight()
log("SWING_DAMAGE", npc(7273, 3), "Gahz'rilla", "0x02", "Tank", 900, 0)
log("UNIT_DIED", "0x0", nil, npc(7273, 3), "Gahz'rilla")
server.killed = 2
is(boss("Gahz'rilla").killedAt ~= nil, true, "killed")
stopFight()
is(R.run.completedAt, nil, "not over yet")

-- a corpse run keeps the clock going; walking out pauses it
ghost = true
local before = R.Elapsed(R.run)
place = { "Tanaris", "none" } fire("PLAYER_ENTERING_WORLD") run(60)
is(R.Elapsed(R.run) >= before + 59, true, "corpse run counts")
ghost = false
enter("Zul'Farrak", "party", 1)
is(boss("Gahz'rilla").wipes, 1, "same run after the corpse run")
leave()
before = R.Elapsed(R.run)
run(600)
is(R.Elapsed(R.run), before, "paused outside")
is(#R.db.history, 0, "not over")
enter("Zul'Farrak", "party", 1)
is(boss("Gahz'rilla").killedAt > 0, true, "carried on")

-- /reload: a fresh Lua state sees what was saved; here only the pause and the resume
fire("PLAYER_LOGOUT")
is(R.char.current.since, nil, "saved paused")
R.run = nil
fire("PLAYER_ENTERING_WORLD") run(3)
is(boss("Gahz'rilla").wipes, 1, "still there after a reload")

-- the end, with a roll still open
startFight()
GetLootRollItemLink = function () return link(100) end
log("UNIT_DIED", "0x0", nil, npc(7267), "Chief Ukorz Sandscalp")
server.killed = 6
is(R.run.completedAt, nil, "bosses left: the clock runs on")
is(R.FinalDead(R.run), true, "final boss down")
JournalDungeonRecapNotice:Hide()
stopFight() run(30)
is(JournalDungeonRecapNotice.shown, false, "no notice while bosses are left")
leave()
is(JournalDungeonRecapResults.shown, true, "results on leaving")
is(R.run ~= nil, true, "but it can still go on")
is(#R.db.history, 0, "not in the history yet")
is(R.Record(R.run), "first", "a time already")
enter("Zul'Farrak", "party", 1)
JournalDungeonRecapResults:Hide()
is(R.IsCleared(R.run), false, "carried on")
log("UNIT_DIED", "0x0", nil, npc(7795), "Velratha")
fire("START_LOOT_ROLL", 8, 60000)
log("UNIT_DIED", "0x0", nil, npc(7271), "Zum'rah")
server.killed = 15
local at = R.run.completedAt
is(at ~= nil, true, "every boss dead stops it")
run(12)
is(JournalDungeonRecapNotice.shown, false, "waits for the roll")
fire("CHAT_MSG_LOOT", LOOT_ROLL_YOU_WON:format(link(100)))
run(10)
is(JournalDungeonRecapNotice.shown, true, "cleared notice")
is(R.RunTime(R.run), at, "the clock has stopped")
is(R.CountBosses(R.run), 4, "all of them")
leave()
is(R.run, nil, "over on leaving")
is(#R.db.history, 1, "in the history")
is(latest().completedAt, at, "cleared")
is(JournalDungeonRecapResults.shown, true, "results opened")
is(latest().record, "first", "first clear")
is(R.Record(latest()), "first", "still the first afterwards")
run(16)
is(latest().costs ~= nil and latest().loot == nil, true, "settled")
local list, party = R.Party(latest())
for _, p in pairs(latest().players) do is(p.loot or p.awards or p.work, nil, "nothing extra is saved") end
is(#list, 5, "five players")
is(list[1].name .. list[2].name, "TankHeals", "tank and healer first")
for _, p in ipairs(list) do assert(#p.awards >= 1 and #p.awards <= 3, p.name .. " awards " .. #p.awards) end
print("   " .. (function () local out = {} for _, p in ipairs(list) do for _, a in ipairs(p.awards) do out[#out + 1] = p.name .. ": " .. a[1] end end return table.concat(out, ", ") end)())
JournalDungeonRecapResults.post.scripts.OnClick()
is(#said, 2, "two lines to the party")
print("   " .. said[1]) print("   " .. said[2])

-----------------------------------------
print("the same dungeon again, faster, with a new copy")
server.killed = 0
enter("Zul'Farrak", "party", 1)
is(#R.run.kills, 0, "new run")
startFight()
log("UNIT_DIED", "0x0", nil, npc(7795), "Velratha")
server.killed = 1
stopFight()
is(R.AgainstBest(R.run) < 0, true, "ahead of the best")
leave()
server.killed = 0 -- reset
enter("Zul'Farrak", "party", 1)
is(#R.run.kills, 0, "a new copy is a new run")
is(#R.db.history, 2, "the old one is kept")
is(latest().unfinished, true, "as unfinished")
run(20)
log("UNIT_DIED", "0x0", nil, npc(7267), "Chief Ukorz Sandscalp")
server.killed = 4
run(12) leave() run(1900)
is(latest().completedAt ~= nil, true, "over once you don't come back")
is(latest().record, "first", "one boss isn't compared with four")
server.killed = 0
enter("Zul'Farrak", "party", 1)
log("UNIT_DIED", "0x0", nil, npc(7267), "Chief Ukorz Sandscalp")
server.killed = 4
leave() run(1900)
is(latest().record, "best", "but with one boss")
is(latest().best ~= nil, true, "the time to beat")

-----------------------------------------
print("reset, expiry, ending by hand")
server.killed = 0
enter("Zul'Farrak", "party", 1) run(200)
fighting = true repair = 90 fire("UPDATE_INVENTORY_DURABILITY") run(1) fighting = false repair = 90
local worn = R.run
leave()
is(worn.repairs, 50, "wear of the last fight, when you leave straight after")
fire("CHAT_MSG_SYSTEM", INSTANCE_RESET_SUCCESS:format("Zul'Farrak"))
is(R.run, nil, "reset ends it")
is(#R.db.history, 5, "kept: over three minutes")
enter("Zul'Farrak", "party", 1) leave()
JournalDungeonRecapResults:Hide()
run(1900)
is(R.run, nil, "over after half an hour outside")
is(#R.db.history, 5, "too short to keep")
is(JournalDungeonRecapResults.shown, false, "no results for an unfinished run")
enter("Zul'Farrak", "party", 1)
R.EndRun()
is(JournalDungeonRecapResults.shown, true, "ended by hand: results")
fire("PLAYER_ENTERING_WORLD") run(3)
is(R.run, nil, "doesn't start again inside")
leave()
enter("Zul'Farrak", "party", 1)
is(R.run ~= nil, true, "starts again next time")
leave()

-----------------------------------------
print("wings")
enter("Scarlet Monastery", "party", 2)
is(select(2, R.CountBosses(R.run)), 4, "all wings before a fight")
log("SWING_DAMAGE", "0x02", "Tank", npc(3974), "Loksey", 5, 0)
is(select(2, R.CountBosses(R.run)), 2, "only the Library")
log("UNIT_DIED", "0x0", nil, npc(3974), "Loksey")
log("UNIT_DIED", "0x0", nil, npc(6487), "Arcanist Doan")
is(R.run.completedAt ~= nil, true, "the Library is done")
log("SWING_DAMAGE", "0x02", "Tank", npc(3983), "Vishas", 5, 0)
is(R.run.completedAt, nil, "on into the Graveyard")
is(R.FinalDead(R.run), false, "both have to be done")
log("UNIT_DIED", "0x0", nil, npc(3983), "Vishas")
log("UNIT_DIED", "0x0", nil, npc(4543), "Bloodmage Thalnos")
is(R.run.completedAt ~= nil, true, "both done")
server.killed = 15
local saved = #R.db.history
run(12) leave()
is(R.run, nil, "no wing left to go into: over")
is(#R.db.history, saved + 1, "one run")

-- wing by wing, going outside in between
server.killed = 0
JournalDungeonRecapResults:Hide()
enter("Scarlet Monastery", "party", 2)
log("UNIT_DIED", "0x0", nil, npc(3974), "Loksey")
log("UNIT_DIED", "0x0", nil, npc(6487), "Arcanist Doan")
server.killed = 12
local library = R.run.completedAt
fire("PLAYER_LOGOUT") R.run = nil fire("PLAYER_ENTERING_WORLD") run(3)
is(R.run.completedAt, library, "a reload doesn't start the clock again")
run(12) leave()
is(JournalDungeonRecapResults.shown, true, "results of the wing")
is(R.run ~= nil and R.IsCleared(R.run), true, "cleared, and can go on")
is(R.RunTime(R.run), library, "timed to the last kill")
R.ShowHistory()
is(#R.db.history, saved + 1, "not saved yet")
local merged = R.run
enter("Scarlet Monastery", "party", 2)
is(R.run, merged, "another wing: the same run")
run(30)
is(R.RunTime(R.run) > library, true, "the clock runs again")
leave()
is(R.RunTime(R.run), library, "nothing killed there: as it was")
enter("Scarlet Monastery", "party", 2)
log("UNIT_DIED", "0x0", nil, npc(3983), "Vishas")
is(R.IsCleared(R.run), false, "halfway the next")
log("UNIT_DIED", "0x0", nil, npc(4543), "Bloodmage Thalnos")
server.killed = 15
run(12) leave()
is(#R.db.history, saved + 2, "one entry")
is(R.CountBosses(latest()), 4, "with both wings")

-- a wing only, never coming back
server.killed = 0
enter("Scarlet Monastery", "party", 2)
log("UNIT_DIED", "0x0", nil, npc(3974), "Loksey")
log("UNIT_DIED", "0x0", nil, npc(6487), "Arcanist Doan")
server.killed = 12
run(12) leave() run(1900)
is(R.run, nil, "over after half an hour")
is(latest().unfinished, nil, "cleared")
is(select(2, R.CountBosses(latest())), 2, "one wing")

-- picking wings
server.killed = 0
JournalDungeonRecapResults:Hide()
enter("Scarlet Monastery", "party", 2)
R.ToggleWing(R.run, 1)
is(select(2, R.CountBosses(R.run)), 2, "picked")
R.ToggleWing(R.run, 1)
is(select(2, R.CountBosses(R.run)), 4, "and left out: all again")
R.ToggleFullClear(R.run)
is(R.IsFullClear(R.run), true, "full clear")
log("UNIT_DIED", "0x0", nil, npc(3974), "Loksey")
log("UNIT_DIED", "0x0", nil, npc(6487), "Arcanist Doan")
server.killed = 12
is(R.run.completedAt, nil, "one wing isn't all")
run(12) leave()
is(JournalDungeonRecapResults.shown, false, "no results halfway a full clear")
R.ToggleFullClear(R.run)
is(R.run.tracked[1], true, "a wing fought in stays")
is(R.run.tracked[0], nil, "the other goes")
is(R.IsCleared(R.run), true, "and then it's cleared")
R.EndRun()
is(R.run, nil, "ended outside")
is(latest().unfinished, nil, "as cleared")

-----------------------------------------
print("wings through the Dungeon Finder")
local function queueFor(lfgId)
	lfgProposal = lfgId
	fire("LFG_PROPOSAL_SHOW") fire("LFG_PROPOSAL_UPDATE")
	lfgProposal = nil
	fire("LFG_PROPOSAL_SUCCEEDED")
	lfgParty = 1
end
local function onPanel()
	R.ShowPanel() run(2)
	local shows = {}
	for _, f in ipairs(frames) do if f.text and f.shown then shows[f.text] = true end end
	return shows
end
server.killed = 0
JournalDungeonRecapResults:Hide()
saved = #R.db.history
queueFor(165)
enter("Scarlet Monastery", "party", 2)
is(select(2, R.CountBosses(R.run)), 2, "only the wing queued for")
is(R.run.tracked[1] and not R.run.tracked[0], true, "the Library")
R.ToggleWing(R.run, 1)
is(R.run.tracked[1], true, "and it can't be left out")
log("UNIT_DIED", "0x0", nil, npc(6487), "Arcanist Doan")
server.killed = 8
local east = R.run
fire("PLAYER_LOGOUT") R.run = nil lfgParty = nil
fire("PLAYER_ENTERING_WORLD") run(3)
is(R.run, east, "a reload, before the group is known")
lfgParty = 1
leave()
is(#R.db.history, saved, "one alive: out and in again is allowed")
enter("Scarlet Monastery", "party", 2)
is(R.run, east, "the same run")
log("UNIT_DIED", "0x0", nil, npc(3974), "Loksey")
server.killed = 12
run(12) leave()
is(R.run, nil, "over on leaving, no waiting for another wing")
is(#R.db.history, saved + 1, "and saved")
is(JournalDungeonRecapResults.shown, true, "with its results")
-- the same group again, in the same copy
queueFor(18)
enter("Scarlet Monastery", "party", 2)
is(#R.run.kills, 0, "a run of its own")
is(R.CountBosses(R.run), 0, "without the other wing's kills")
is(select(2, R.CountBosses(R.run)), 2, "only the Graveyard")
-- the last boss dead, then straight on from inside, without having been outside
log("UNIT_DIED", "0x0", nil, npc(4543), "Bloodmage Thalnos")
local graveyard = R.run
server.killed = 0
queueFor(165)
enter("Scarlet Monastery", "party", 2)
is(latest(), graveyard, "from inside too: the last one is saved")
is(R.run.tracked[1] and not R.run.tracked[0], true, "and the Library is on")
-- someone filling a place
log("UNIT_DIED", "0x0", nil, npc(3974), "Loksey")
server.killed = 4
local filled = R.run
queueFor(165)
leave() enter("Scarlet Monastery", "party", 2)
is(R.run, filled, "a new member isn't a new run")
-- an unfinished one, the group dropped, and another queue
leave()
lfgParty = nil
queueFor(18)
server.killed = 0
enter("Scarlet Monastery", "party", 2)
is(latest(), filled, "dropped: saved")
is(latest().unfinished, true, "as unfinished")
is(R.run.tracked[0] and not R.run.tracked[1], true, "the Graveyard")
R.EndRun() leave()
-- a random dungeon: the first boss tells
queueFor(258)
enter("Scarlet Monastery", "party", 2)
is(select(2, R.CountBosses(R.run)), 4, "not known yet")
log("SWING_DAMAGE", "0x02", "Tank", npc(3974), "Loksey", 5, 0)
is(select(2, R.CountBosses(R.run)), 2, "the Library")
local shows = onPanel()
is(shows["Library"], true, "its wing in the panel")
is(shows["Graveyard"] or shows["Full clear"], nil, "the others aren't")
log("SWING_DAMAGE", "0x02", "Tank", npc(3983), "Vishas", 5, 0)
is(select(2, R.CountBosses(R.run)), 4, "walked on into the next: both")
R.EndRun() leave()
-- on foot after that
queueFor(165)
enter("Scarlet Monastery", "party", 2)
log("UNIT_DIED", "0x0", nil, npc(3974), "Loksey")
leave()
lfgParty = nil
enter("Scarlet Monastery", "party", 2)
is(select(2, R.CountBosses(R.run)), 4, "on foot: every wing")
is(onPanel()["Full clear"], true, "and the full clear")
R.EndRun() leave()
-- one dungeon stays one run
queueFor(30)
server.killed = 0
enter("Blackrock Depths", "party", 4)
local depths = R.run
is(R.run.wings, nil, "Blackrock Depths has no wings here either")
leave()
queueFor(276)
enter("Blackrock Depths", "party", 4)
is(R.run, depths, "and carries on")
R.EndRun() leave()
lfgParty = nil

-----------------------------------------
print("levels")
server.killed = 0
enter("Zul'Farrak", "party", 1)
local tank, mage = R.run.players["0x02"], R.run.players["0x04"]
is(tank.level, 46, "the one they came with")
units.party1.level = 47
startFight() stopFight() run(1)
is(tank.level2, 47, "levelled up")
units.party1.level, units.player.level = 48, 47
local hunter = R.run.players["0x05"]
hunter.level, hunter.level2 = nil, nil -- as an older version left it
leave()
is(tank.level2, 48, "read once more on leaving")
is(tank.level, 46, "still from where they started")
is(mage.level2, 46, "the same as before")
units.party1.level, units.player.level = 49, 49
R.EndRun()
is(latest().level2, 47, "a level gained outside isn't the run's")
is(tank.level2, 48, "for anyone")
local function shownLevel(name)
	for _, column in ipairs(JournalDungeonRecapResults.columns) do
		if column.shown and column.player.name == name then return column.badge.shown and column.badge.text.text or nil, column end
	end
end
is(shownLevel("Tank"), "48", "on the badge")
local _, column = shownLevel("Tank")
column.scripts.OnEnter(column)
is(tip[2], "Level 46 to 48 in this run", "and in the tooltip")
_, column = shownLevel("Mage")
column.scripts.OnEnter(column)
is(tip[2] ~= nil and tip[2]:find("in this run") or nil, nil, "not without a new level")
mage.level, mage.level2 = nil, nil
JournalDungeonRecapResults:Refresh()
is(shownLevel("Mage"), nil, "an earlier run without levels has no badge")
units.party1.level, units.player.level = nil, nil

-----------------------------------------
print("the leader picks the wings")
server.killed = 0
enter("Scarlet Monastery", "party", 2)
local SM = "Scarlet Monastery:party:1"
R.ToggleFullClear(R.run)
is(lastSent(), "W:" .. SM .. ":0,1", "told the party")
R.ToggleWing(R.run, 0)
is(lastSent(), "W:" .. SM .. ":1", "and a wing")
asked = server.sent
fire("CHAT_MSG_ADDON", "JDRECAP", "Q:" .. SM, "PARTY", "Mage")
is(server.sent, asked + 1, "someone who comes in later is told")
is(lastSent(), "W:" .. SM .. ":1", "what counts")
R.EndRun() leave()
leader = "Mage"
enter("Scarlet Monastery", "party", 2)
local wanted = false
for _, m in ipairs(server.log) do if m == "Q:" .. SM then wanted = true end end
is(wanted, true, "a member asks on coming in")
fire("CHAT_MSG_ADDON", "JDRECAP", "W:" .. SM .. ":0,1", "PARTY", "Hunt")
is(R.IsFullClear(R.run), false, "not from just anyone")
fire("CHAT_MSG_ADDON", "JDRECAP", "W:" .. SM .. ":0,1", "PARTY", "Mage")
is(R.IsFullClear(R.run), true, "from the leader")
asked = server.sent
R.ToggleWing(R.run, 0)
is(server.sent, asked, "a member's click is only theirs")
is(R.run.tracked[0], nil, "and works")
fire("CHAT_MSG_ADDON", "JDRECAP", "Q:" .. SM, "PARTY", "Hunt")
is(server.sent, asked, "a member doesn't answer")
log("UNIT_DIED", "0x0", nil, npc(3974), "Loksey")
fire("CHAT_MSG_ADDON", "JDRECAP", "W:" .. SM .. ":0", "PARTY", "Mage")
is(R.run.tracked[0] and R.run.tracked[1], true, "a wing fought in stays")
fire("CHAT_MSG_ADDON", "JDRECAP", "W:" .. SM .. ":", "PARTY", "Mage")
is(R.run.tracked[0], nil, "taken out again")
R.EndRun() leave()
leader = "Vex"

-----------------------------------------
print("the leader ends it for everyone")
server.killed = 0
enter("Zul'Farrak", "party", 1)
R.EndRun()
is(server.log[#server.log], "E:Zul'Farrak:party:1", "told the party")
leave()
enter("Zul'Farrak", "party", 1)
fire("CHAT_MSG_ADDON", "JDRECAP", "E:Zul'Farrak:party:1", "PARTY", "Mage")
is(R.run ~= nil, true, "not from just anyone")
leader = "Mage"
fire("CHAT_MSG_ADDON", "JDRECAP", "E:Molten Core:raid:1", "PARTY", "Mage")
is(R.run ~= nil, true, "not for another place")
fire("CHAT_MSG_ADDON", "JDRECAP", "E:Zul'Farrak:party:1", "PARTY", "Mage")
is(R.run, nil, "ended by the leader")
leave()
enter("Zul'Farrak", "party", 1)
asked = server.sent
R.EndRun()
for i = asked + 1, #server.log do is(server.log[i]:sub(1, 2) == "E:", false, "a member ends only their own") end
leave()
leader = "Vex"

-----------------------------------------
print("a fight with several creatures")
server.killed = 0
enter("Blackrock Depths", "party", 4)
is(R.run.wings, nil, "one dungeon, no wings")
is(boss("Emperor Dagran Thaurissan").final, true, "one final boss")
is(boss("High Interrogator Gerstahn").final, nil, "not the Prison's")
log("UNIT_DIED", "0x0", nil, npc(9018), "High Interrogator Gerstahn")
is(R.run.completedAt, nil, "the first boss doesn't clear it")
startFight()
log("SWING_DAMAGE", "0x02", "Tank", npc(9034), "Hate'rel", 5, 0)
is(R.IsFighting(boss("The Seven")), true, "any of the seven")
log("UNIT_DIED", "0x0", nil, npc(9035), "Anger'rel")
is(boss("The Seven").killedAt, nil, "one of them isn't all")
server.killed = 3
stopFight()
is(boss("The Seven").killedAt ~= nil, true, "the server says so")
leave()

-----------------------------------------
print("a raid, joined late")
server.killed = 1
inRaid = 2
units.raid1, units.raid2 = units.player, units.party1
enter("Molten Core", "raid", 3)
is(R.run.raid, true, "raid")
is(boss("Lucifron").killedAt, -1, "dead before you came")
startFight()
log("SWING_DAMAGE", "0x02", "Tank", npc(11502), "Ragnaros", 5, 0)
log("UNIT_DIED", "0x0", nil, "0x02", "Tank")
stopFight()
is(boss("Ragnaros").wipes, 1, "raid wipe")
is(next(R.run.players), nil, "no player numbers in a raid")
log("UNIT_DIED", "0x0", nil, npc(11502, 9), "Ragnaros")
JournalDungeonRecapResults:Hide()
run(12) leave()
is(JournalDungeonRecapResults.shown, false, "no results for a raid")
is(latest().record, nil, "a run joined late sets no record")

-----------------------------------------
print("a level 60 raid, and a heroic dungeon with a boss more")
local function row(name)
	R.ShowHistory()
	for _, f in ipairs(frames) do if f.text == name then return true end end
	return false
end
server.killed, server.variant = 0, 101
enter("Naxxramas", "raid", 6)
is(R.run.version, "40", "the size")
startFight()
log("SWING_DAMAGE", npc(351001), "Stalagg", "0x02", "Tank", 5, 0)
is(R.IsFighting(boss("Thaddius")), true, "Stalagg is part of Thaddius")
log("UNIT_DIED", "0x0", nil, "0x02", "Tank")
stopFight()
is(boss("Thaddius").wipes, 1, "and a wipe on him counts")
log("UNIT_DIED", "0x0", nil, npc(351019), "Kel'Thuzad")
is(boss("Kel'Thuzad").killedAt ~= nil, true, "the level 60 one by name")
server.killed = 2 ^ 14
leave()
is(row("Naxxramas (40)"), true, "in the list")
is(R.VersionText(R.run), "40-man", "in the panel")
is(R.VersionText({ version = "10 Heroic" }), "10-man Heroic", "a heroic raid")
inRaid = 0
server.killed, server.variant = 0, 1
enter("Auchindoun: Mana-Tombs", "party", 5)
is(R.run.version, "Heroic", "heroic")
is(R.FullName(R.run), "Mana-Tombs (Heroic)", "without the place it's in")
is(R.ShortName("Ahn'kahet: The Old Kingdom", { name = "Ahn'kahet: The Old Kingdom" }), nil, "one name")
is(R.run.bosses[3].name .. "," .. R.run.bosses[4].name, "Yor,Nexus-Prince Shaffar", "the extra boss in its place")
is(boss("Nexus-Prince Shaffar").final, true, "still the final one")
is(boss("Yor").final, nil, "not the extra one")
R.ShowPanel() run(2)
is(row("Heroic, 0 of 4 bosses down"), true, "in the panel")
log("UNIT_DIED", "0x0", nil, npc(22930), "Yor")
is(boss("Yor").killedAt ~= nil and not boss("Nexus-Prince Shaffar").killedAt, true, "Yor and nobody else")
server.killed = 2 ^ 30
leave()
server.killed, server.variant = 0, 0
enter("Mana-Tombs", "party", 5)
is(#R.run.bosses, 3, "no Yor on normal")
is(R.run.version, nil, "nothing to say about normal")
R.EndRun() leave()
server.variant = nil
inRaid = 2

-----------------------------------------
print("bosses nobody sees dying")
inRaid = 0
server.killed = 0
enter("Blackrock Depths", "party", 4)
startFight()
log("SWING_DAMAGE", npc(9029), "Eviscerator", "0x02", "Tank", 5, 0)
is(R.IsFighting(boss("Ring of Law")), true, "the arena's boss is the Ring of Law")
log("UNIT_DIED", "0x0", nil, "0x02", "Tank")
stopFight()
is(boss("Ring of Law").wipes, 1, "a wipe on it")
startFight()
log("SWING_DAMAGE", npc(9032), "Hedrum the Creeper", "0x02", "Tank", 5, 0)
log("UNIT_DIED", "0x0", nil, npc(9032), "Hedrum the Creeper")
is(boss("Ring of Law").killedAt, R.Elapsed(R.run), "killed at once")
stopFight()
R.EndRun() leave()
-- Theldren instead: the server says so, after the 20 seconds
enter("Blackrock Depths", "party", 4)
startFight() run(25)
local over = R.Elapsed(R.run)
stopFight()
is(boss("Ring of Law").killedAt, nil, "not credited yet")
server.killed = 32
run(20)
is(boss("Ring of Law").killedAt, over, "credited late, timed to the fight")
asked = server.sent
startFight() run(5) stopFight() run(30)
is(server.sent, asked, "nothing more to ask after a short fight")
R.EndRun() leave()

server.killed = 0
enter("Karazhan", "raid", 8)
log("UNIT_DIED", "0x0", nil, npc(21752), "Warchief Blackhand")
server.killed = 1
run(25)
is(boss("Chess Event").killedAt ~= nil, true, "chess, without a fight")
R.EndRun() leave()

server.killed = 0
enter("The Violet Hold", "party", 7)
startFight()
log("SWING_DAMAGE", npc(29316), "Moragg", "0x02", "Tank", 5, 0)
log("UNIT_DIED", "0x0", nil, "0x02", "Tank")
stopFight()
is(boss("First Prisoner").wipes, 1, "a wipe on the first")
startFight()
log("SWING_DAMAGE", npc(29316, 2), "Moragg", "0x02", "Tank", 5, 0)
log("UNIT_DIED", "0x0", nil, npc(29316, 2), "Moragg")
stopFight()
is(boss("First Prisoner").killedAt ~= nil and not boss("Second Prisoner").killedAt, true, "Moragg came first")
server.killed = 2
startFight()
log("SWING_DAMAGE", npc(29316, 3), "Moragg", "0x02", "Tank", 5, 0)
log("UNIT_DIED", "0x0", nil, npc(29316, 3), "Moragg")
stopFight()
is(boss("Second Prisoner").killedAt, nil, "he comes again after a wipe, and is still the first")
startFight()
log("SWING_DAMAGE", npc(29313), "Ichoron", "0x02", "Tank", 5, 0)
stopFight()
is(boss("Second Prisoner").killedAt, nil, "the server calls Moragg the second: not taken for Ichoron")
log("UNIT_DIED", "0x0", nil, npc(29313), "Ichoron")
is(boss("Second Prisoner").killedAt ~= nil, true, "Ichoron is the second")
log("UNIT_DIED", "0x0", nil, npc(31134), "Cyanigosa")
is(R.run.completedAt ~= nil, true, "cleared")
R.EndRun() leave()
server.killed = 0
inRaid = 2

-----------------------------------------
print("accolades")
local function shown(p) local out = {} for _, a in ipairs(p.awards) do out[#out + 1] = a[1] .. "/" .. a[3] end return table.concat(out, ", ") end
local function earned(p, name) for _, a in ipairs(p.earned) do if a[1] == name then return a[3] end end end
local function party(players, fields)
	local test = { players = {}, drops = {}, wipes = 0 }
	for i, p in ipairs(players) do
		local record = { damage = 0, healing = 0, overheal = 0, taken = 0, interrupts = 0, control = 0, dispels = 0, potions = 1, deaths = 0,
			kills = 0, pulls = 0, biggest = 0, name = "P" .. i, class = "MAGE" }
		for k, v in pairs(p) do record[k] = v end
		test.players[i] = record
	end
	for k, v in pairs(fields or {}) do test[k] = v end
	local by = {}
	for _, p in ipairs((R.Party(test))) do by[p.name] = p end
	return by
end
-- Blackrock Depths, 31 December
local brd = {
	{ role = "TANK", damage = 819820, healing = 5735, taken = 298592, interrupts = 74, biggest = 1362 },
	{ role = "HEALER", damage = 37140, healing = 436787, taken = 27141 },
	{ role = "DAMAGER", damage = 1041454, taken = 27773, interrupts = 6, potions = 13 },
	{ role = "DAMAGER", damage = 945384, healing = 2118, taken = 59805, interrupts = 20, deaths = 2 },
	{ role = "DAMAGER", damage = 480914, taken = 60476, interrupts = 19, potions = 0 },
}
local by = party(brd)
is(earned(by.P3, "Big Numbers"), "bronze", "31% of the damage")
is(earned(by.P4, "Big Numbers"), nil, "28%")
is(earned(by.P1, "Guardian"), "bronze", "63% taken")
is(earned(by.P1, "Shush!"), "silver", "62% of the interrupts")
is(earned(by.P2, "Pocket Medic"), "bronze", "no wipes, but deaths")
is(earned(by.P5, "Undergeared"), "bad", "14% of the damage")
is(earned(by.P4, "Undergeared"), nil, "only the lowest")
for name, p in pairs(by) do print("   " .. name .. ": " .. shown(p)) end
-- Ragefire Chasm: four players, one sheep each for two of them
by = party({ { role = "TANK", damage = 32494, taken = 7297 }, { role = "HEALER", damage = 69, healing = 5333, taken = 279, control = 1 },
	{ role = "DAMAGER", damage = 27161, healing = 2254, taken = 1278, interrupts = 7, potions = 4 }, { role = "DAMAGER", damage = 24928, taken = 221, control = 1 } })
is(earned(by.P1, "Big Numbers"), "silver", "38%, in a group of four")
is(earned(by.P3, "Big Numbers"), "bronze", "32%")
is(earned(by.P4, "Big Numbers"), nil, "29%")
is(earned(by.P1, "Guardian"), "silver", "80% taken")
is(earned(by.P3, "Shush!"), "silver", "all of them, but few")
is(earned(by.P2, "Pocket Medic"), "silver", "no deaths, no rescues")
is(earned(by.P3, "Spare Bandages"), "plain", "30% of the healing")
is(earned(by.P4, "Undergeared"), nil, "a bit behind isn't undergeared")
for name, p in pairs(by) do print("   " .. name .. ": " .. shown(p)) end
-- the rest
by = party({ { role = "TANK", taken = 9000, melee = 4000, damage = 10 }, { role = "HEALER", healing = 40, overheal = 60, rescues = 3 },
	{ role = "DAMAGER", taken = 5000, melee = 3000, fire = 1200, health = 1000, damage = 90, hits = 100, crits = 30, deaths = 0, bossPulls = 2, control = 3, strikes = 100, misses = 11 },
	{ role = "DAMAGER", taken = 3000, melee = 2000, fire = 800, health = 1000, damage = 80, hits = 50, crits = 20, control = 3, fell = 300, sat = 3, fought = 6, petDamage = 40 } })
is(earned(by.P1, "Unimposing"), "bad", "the others took most")
is(earned(by.P2, "Overachiever"), "bad", "60% wasted")
is(earned(by.P2, "Pocket Medic"), "gold", "three rescues")
is(earned(by.P2, "Clutch"), nil, "not for the healer")
is(earned(by.P3, "Accidental Tank"), "plain", "a third of the melee")
is(earned(by.P3, "Stood in the Fire"), "bad", "the tank left out")
is(earned(by.P3, "Leeroy Jenkins"), "bad", "pulled a boss")
is(earned(by.P3, "Swing and a Miss"), "bad", "11%")
is(earned(by.P3, "Critical Roll"), "plain", "most crits")
is(earned(by.P4, "Loaded Dice"), "plain", "best chance")
is(earned(by.P3, "Sheepdog") == "plain" and earned(by.P4, "Sheepdog"), "plain", "tied: both")
is(earned(by.P4, "Mind the Gap"), "bad", "fell")
is(earned(by.P4, "AFK"), "bad", "a third")
is(earned(by.P4, "Pet Project"), "plain", "half by the pet")
for _, p in pairs(by) do
	local bad = 0
	for i, a in ipairs(p.awards) do
		if a[3] == "bad" then bad = bad + 1 is(i, #p.awards, "a negative one comes last") end
	end
	assert(bad <= 1 and #p.awards <= 3 and p.awards[1][3] ~= "bad")
end
by = party({ { role = "TANK", damage = 45 }, { role = "HEALER", healing = 5 }, { role = "DAMAGER", damage = 55 } })
is(earned(by.P3, "Big Numbers"), nil, "55% of two isn't much")
-- Blackfathom Deeps, 1 January: borderline ones aren't given
by = party({ { role = "TANK", damage = 91103, healing = 314, taken = 38108, interrupts = 2, dry = 2, buffs = 5 },
	{ role = "HEALER", damage = 533, healing = 42154, overheal = 37382, taken = 3407, control = 1 },
	{ role = "DAMAGER", damage = 118106, healing = 526, taken = 8833, interrupts = 38, deaths = 1, hits = 1000, crits = 200 },
	{ role = "DAMAGER", damage = 103025, healing = 10127, taken = 8314, interrupts = 40, potions = 14, resurrects = 1, bossPulls = 1 },
	{ role = "DAMAGER", damage = 49675, taken = 1829, control = 2, strikes = 100, misses = 9 } })
is(shown(by.P3), "Shush!/silver, Big Numbers/bronze, Loaded Dice/plain", "a second in bronze before an uncommon one")
is(#by.P1.bad + #by.P2.bad, 0, "47% wasted, or twice without mana, is fine")
is(shown(by.P5):match("([^,]+)$"), " Undergeared/bad", "9% missed is fine, 14% of the damage isn't")
is(by.P4.awards[3][1], "Leeroy Jenkins", "pulled a boss")
-- what goes first
local four = { { role = "TANK", damage = 10, taken = 90 }, { role = "HEALER", healing = 9, deaths = 3, taken = 5 }, { role = "DAMAGER", damage = 62, bossDamage = 45, interrupts = 5, biggest = 9, taken = 3 },
	{ role = "DAMAGER", damage = 28, control = 2, potions = 9, kills = 9, taken = 2, deaths = 1 } }
by = party(four)
is(shown(by.P3), "I'm the Boss Now/gold, Big Numbers/gold, Teacher's Pet/plain", "the best level, a rare one and a second in gold")
four[3].bossPulls = 1
by = party(four)
is(shown(by.P3):match(", (.*)"), "Teacher's Pet/plain, Leeroy Jenkins/bad", "a rare one before a second level")
is(shown(by.P4), "Sheepdog/plain, Walking Apothecary/plain, Kill Stealer/plain", "uncommon, then common")
by = party({ { role = "TANK", damage = 5, taken = 5 }, { deaths = 3, potions = 0, name = "Poor" } })
is(by.Poor.awards[1][1], "Moral Support", "always a positive one")
is(by.Poor.awards[2][1], "Forgot the Potion", "and its negative one")

-- what they go by, from the log
inRaid = 0
server.killed = 0
enter("Zul'Farrak", "party", 1)
run(10)
local p = R.run.players
startFight()
log("SWING_DAMAGE", npc(7273), "Gahz'rilla", "0x04", "Mage", 30, 0, 1)
is(p["0x04"].bossPulls, 1, "the mage was hit by the boss first")
log("SPELL_DAMAGE", "0x04", "Mage", npc(7273), "Gahz'rilla", 1, "Fireball", 4, 200, 50, 4, 0, 0, 0, 1)
log("SPELL_PERIODIC_DAMAGE", "0x04", "Mage", npc(7273), "Gahz'rilla", 1, "Fireball", 4, 20, 0, 4, 0, 0, 0, 1)
log("SPELL_MISSED", "0x04", "Mage", npc(7273), "Gahz'rilla", 1, "Fireball", 4, "RESIST")
log("SPELL_MISSED", "0x04", "Mage", npc(7273), "Gahz'rilla", 1, "Fireball", 4, "IMMUNE")
log("SWING_DAMAGE", units.partypet4.guid, "Cat", npc(7273), "Gahz'rilla", 50, 0)
is(p["0x04"].bossDamage, 170, "damage to a boss")
is(p["0x04"].hits .. p["0x04"].crits .. p["0x04"].strikes .. p["0x04"].misses, "1121", "hits, crits, attacks, misses")
is(p["0x05"].petDamage, 50, "the pet's")
log("SPELL_DAMAGE", npc(7273), "Gahz'rilla", "0x04", "Mage", 1, "Icicle", 16, 70, 0)
log("SPELL_DAMAGE", npc(7273), "Gahz'rilla", "0x04", "Mage", 1, "Strike", 1, 7, 0)
log("ENVIRONMENTAL_DAMAGE", "0x0", nil, "0x04", "Mage", "FALLING", 9)
log("ENVIRONMENTAL_DAMAGE", "0x0", nil, "0x04", "Mage", "LAVA", 5)
is(p["0x04"].melee .. "," .. p["0x04"].fire .. "," .. p["0x04"].fell, "30,75,9", "kinds of damage taken")
units.party1.health = 150
log("SPELL_HEAL", "0x03", "Heals", "0x02", "Tank", 1, "Wave", 8, 300, 0, 0, 1)
log("SPELL_HEAL", "0x03", "Heals", "0x02", "Tank", 1, "Wave", 8, 300, 0, 0, nil)
is(p["0x03"].rescues, 1, "one rescue, not one per heal")
units.party1.health = nil
log("SPELL_RESURRECT", "0x03", "Heals", "0x02", "Tank", 1, "Ancestral Spirit", 8)
is(p["0x03"].resurrects, 1, "resurrection")
log("SPELL_CAST_SUCCESS", "0x03", "Heals", "0x02", "Tank", 1244, "Power Word: Fortitude", 2)
log("SPELL_CAST_SUCCESS", "0x03", "Heals", "0x03", "Heals", 2374, "Lesser Defense", 1)
log("SPELL_AURA_APPLIED", "0x03", "Heals", "0x03", "Heals", 19705, "Well Fed", 1, "BUFF")
is(p["0x03"].buffs .. p["0x03"].prepared, "12", "a buff cast; an elixir and food")
units.party3.mana = 5 run(5) is(p["0x04"].dry, 1, "out of mana once")
units.party3.mana = 50 run(2) units.party3.mana = 5 run(2) is(p["0x04"].dry, 2, "and again")
units.party3.mana = nil
log("SWING_DAMAGE", npc(7273), "Gahz'rilla", "0x04", "Mage", 1, 0, 1)
for _, u in ipairs({ "party1", "party2", "party4" }) do units[u].dead = true end
ghost = true run(3)
log("PARTY_KILL", "0x04", "Mage", npc(7273), "Gahz'rilla")
is(p["0x04"].bossKills, 1, "the last blow on a boss")
stopFight()
is(p["0x04"].lastStands, 1, "last one standing")
for _, u in ipairs({ "party1", "party2", "party4" }) do units[u].dead = nil end
ghost = false
run(10)
local fought, sat = p["0x04"].fought, p["0x01"].sat
for _ = 1, 4 do log("SWING_DAMAGE", "0x04", "Mage", npc(5645), "Troll", 5, 0) run(3) end
run(10)
log("SWING_DAMAGE", "0x02", "Tank", npc(5645), "Troll", 5, 0)
is(p["0x04"].fought - fought, 1, "who did their bit")
is(p["0x01"].sat - sat, 1, "and who didn't")
run(10)
log("SWING_DAMAGE", "0x02", "Tank", npc(5645), "Troll", 5, 0)
is(p["0x01"].sat - sat, 1, "a single blow isn't a fight to sit out")
R.EndRun() leave()
inRaid = 2

-----------------------------------------
print("the minimap button without a run")
if R.run then R.EndRun() end
leave()
local button = JournalDungeonRecapMinimapButton
is(button.shown, true, "there outside a run")
is(button.count.text, "", "without a count")
button.scripts.OnEnter(button)
is(tip[1], "Dungeon Recap", "its tooltip")
if JournalDungeonRecapHistory.shown then JournalDungeonRecapHistory:Hide() end
button.scripts.OnClick(button, "LeftButton")
is(JournalDungeonRecapHistory.shown, true, "earlier runs at a click")
button.scripts.OnClick(button, "RightButton")
is(menuShown, "Dungeon Recap, Latest results, Earlier runs, Options", "its menu")
R.db.minimapIdle = false R.UpdateMinimapButton()
is(button.shown, false, "only during a run, if set so")
enter("Zul'Farrak", "party", 1)
is(button.shown, true, "back in a run")
button.scripts.OnClick(button, "RightButton")
is(menuShown, "Dungeon Recap, End run for everyone, Earlier runs, Options", "the menu in a run, leading a raid")
R.EndRun() leave()
is(button.shown, false, "and gone after it")
R.db.minimapIdle = true R.UpdateMinimapButton()

-----------------------------------------
print("windows, menu and example")
enter("Scarlet Monastery", "party", 2)
R.ShowHistory() R.ShowPanel() run(2)
local shows = {}
for _, f in ipairs(frames) do if f.text and f.shown then shows[f.text] = true end end
is(shows["In progress"], true, "the run you're in, in the list")
is(shows["Full clear"] and shows["Graveyard"] and shows["Library"], true, "every wing in the panel")
leave() run(2)
shows = {}
for _, f in ipairs(frames) do if f.text and f.shown then shows[f.text] = true end end
is(shows["Paused"], true, "and paused outside")
for _, f in ipairs(frames) do
	if f.shown and f.scripts.OnEnter then pcall(function () end) f.scripts.OnEnter(f) end
end
R.ShowResults(R.ExampleRun()) run(2)
for _, f in ipairs(JournalDungeonRecapResults.columns) do for _, b in ipairs(f.drops) do b.scripts.OnEnter(b) end end
local ex = R.Party(R.ExampleRun())
for _, p in ipairs(ex) do local a = {} for _, x in ipairs(p.awards) do a[#a + 1] = x[1] end print("   " .. p.name .. ": " .. table.concat(a, ", ")) end
for _, word in ipairs({ "", "history", "results", "end", "options", "example", "help" }) do SlashCmdList.JOURNALDUNGEONRECAP(word) end

-----------------------------------------
print("without the auction module")
server.auction = false
inRaid = 0
R.db.prices = {}
server.killed = 0
enter("Zul'Farrak", "party", 1)
run(3)
bags[200] = 0
log("SPELL_CAST_SUCCESS", "0x01", "Vex", "0x01", "Vex", 4042, "Healing Potion", 1)
run(4)
is(R.Costs(R.run).consumables, 50, "vendor price")
leave()

-----------------------------------------
-- What the combat log costs: a second of a very busy fight is a few hundred events.
enter("Zul'Farrak", "party", 1)
local handler
for _, f in ipairs(frames) do if f.events.COMBAT_LOG_EVENT_UNFILTERED then handler = f end end
local troll = npc(5645)
local cpu, count = os.clock(), 300000
for i = 1, count do
	handler.scripts.OnEvent(handler, "COMBAT_LOG_EVENT_UNFILTERED", 0, "SPELL_DAMAGE", "0x01", "Vex", 0, troll, "Troll", 0, 1, "Eviscerate", 1, 100, 0)
end
print(("combat log: %.2f ms per 1000 events"):format((os.clock() - cpu) * 1e6 / count))
leave()

print("ok, " .. checks .. " checks")
