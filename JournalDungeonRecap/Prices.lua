-- What an item is worth: what the auction house bot pays you for it, after the auction house's cut,
-- or a vendor where that's more. mod-retail-ah answers that anywhere ("KC", see its RetailAHCraftPrices.cpp)
-- from mod-ah-bot-plus's price list.
--
-- Each kind of item is asked about once, together with any others that came up around then, and the
-- answer is kept for a day.

local R = JournalDungeonRecap
local J = Journal

local PREFIX, REQUEST = "RAH", "recap"
local KEEP = 24 * 3600
local MAX_ITEMS = 40
local TIMEOUT = 10

local serial = 0
local open                -- the request on its way: { id, items, cut, tries }
local wanted = {}         -- items to ask about next
local unsupported = false

local ask

function R.VendorPrice(item)
	return (select(11, GetItemInfo(item))) or 0
end

-- Copper for one, and whether the bot said so.
function R.Price(item)
	local saved = R.db.prices[item]
	local vendor = R.VendorPrice(item)
	if saved and saved[1] and saved[1] > vendor then return saved[1], true end
	return vendor, false
end

local function fresh(item)
	local saved = R.db.prices[item]
	return saved and time() - saved[2] < KEEP
end

local function finish()
	open = nil
	if next(wanted) then J.After(0.5, ask) end
end

ask = function ()
	if open or unsupported or not next(wanted) then return end
	local items = {}
	for item in pairs(wanted) do
		if #items == MAX_ITEMS then break end
		items[#items + 1] = item
		wanted[item] = nil
	end
	serial = serial + 1
	local request = { id = REQUEST .. serial, items = items, cut = 0, tries = 1 }
	open = request
	request.message = "KC:" .. request.id .. ":" .. table.concat(items, ",")
	SendAddonMessage(PREFIX, request.message, "WHISPER", UnitName("player"))
	J.After(TIMEOUT, function ()
		if open == request then finish() end
	end)
end

-- within: seconds the question can wait for others to go with it.
function R.WantPrice(item, within)
	if unsupported or wanted[item] or fresh(item) then return end
	wanted[item] = true
	J.After(within or 1, ask)
end

function R.AskPrices()
	ask()
end

local function readRows(text, cut)
	for row in text:gmatch("[^;]+") do
		-- entry, lowest, units, bot pays, vendor price, vendor pays, traded units, traded copper,
		-- flags, bot's asking price, bot pays after the cut
		local values = {}
		for value in row:gmatch("[^,]+") do values[#values + 1] = tonumber(value) or 0 end
		local item, pays, net = values[1], values[4] or 0, values[11] or 0
		if item then
			if net <= 0 and pays > 0 then net = math.floor(pays * (1 - cut / 100)) end
			-- false: no offer. Kept too, so it isn't asked again today.
			R.db.prices[item] = { net > 0 and net or false, time() }
		end
	end
end

R.On("CHAT_MSG_ADDON", function (prefix, message, _, sender)
	if prefix ~= PREFIX or not open or sender ~= UnitName("player") then return end
	-- On a server without the module our own whisper comes back.
	if message == open.message then
		unsupported = true
		open = nil
		return
	end
	local code, id, rest = message:match("^([^:]+):([^:]*):?(.*)$")
	if id ~= open.id then return end
	if code == "KR" then
		open.cut = tonumber(rest:match("^([^:]*)")) or 0
	elseif code == "KD" then
		readRows(rest, open.cut)
	elseif code == "KE" then
		finish()
		R.Changed()
	elseif code == "ERR" then
		local request = open
		if rest == "busy" and request.tries < 4 then
			request.tries = request.tries + 1
			J.After(request.tries, function ()
				if open == request then SendAddonMessage(PREFIX, request.message, "WHISPER", UnitName("player")) end
			end)
		else
			if rest == "unknown" then unsupported = true end
			finish()
		end
	end
end)
