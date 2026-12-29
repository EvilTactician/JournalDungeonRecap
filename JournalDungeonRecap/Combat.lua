-- What the combat log tells: boss fights and deaths everywhere, and in a five player dungeon each
-- player's numbers. The client gets these events anyway; reading them asks nothing of the server.

local R = JournalDungeonRecap

local tonumber = tonumber
local GetTime = GetTime

local IDLE = 6                -- seconds without a fight before the next hit is a pull

local members = {}            -- guid -> the player's record (true in a raid)
local owners = {}             -- pet, totem or guardian guid -> its owner's record
local bossOf = {}             -- creature guid -> its boss, or false
local lastFight = 0
local stats = false           -- per player numbers

-----------------------------------------
-- who's in the group

local FIELDS = { "damage", "healing", "overheal", "taken", "interrupts", "control", "dispels", "potions", "deaths", "kills",
	"pulls", "biggest" }

local function addMember(run, unit, pet)
	local guid = UnitGUID(unit)
	if not guid then return end
	if run.raid then
		members[guid] = true
		return
	end
	local player = run.players[guid]
	if not player then
		player = {}
		for _, field in ipairs(FIELDS) do player[field] = 0 end
		run.players[guid] = player
	end
	local name = UnitName(unit)
	if name and name ~= UNKNOWN then player.name = name end
	player.class = select(2, UnitClass(unit)) or player.class
	player.role = R.GetRole(unit) or player.role
	members[guid] = player
	local petGuid = UnitGUID(pet)
	if petGuid then owners[petGuid] = player end
end

function R.UpdateMembers()
	local run = R.run
	if not run then return end
	if GetNumRaidMembers() > 0 then run.raid = true end
	stats = not run.raid
	wipe(members)
	if run.raid and GetNumRaidMembers() > 0 then
		for i = 1, GetNumRaidMembers() do addMember(run, "raid" .. i, "raidpet" .. i) end
	else
		addMember(run, "player", "pet")
		for i = 1, GetNumPartyMembers() do addMember(run, "party" .. i, "partypet" .. i) end
	end
end

function R.ResetCombat()
	wipe(members)
	wipe(owners)
	wipe(bossOf)
	lastFight = 0
end

-- Several of these come at once.
local function membersSoon()
	Journal.Debounce("recapmembers", 0.5, R.UpdateMembers)
end
R.OnRun("PARTY_MEMBERS_CHANGED", membersSoon)
R.OnRun("RAID_ROSTER_UPDATE", membersSoon)
R.OnRun("UNIT_PET", membersSoon)
-- Roles come with the talents, some time after the player.
R.OnRun("PLAYER_REGEN_ENABLED", membersSoon)

-----------------------------------------
-- bosses

-- 0xF130 or 0xF150 (vehicles), six digits of creature entry, six of the spawn.
local function findBoss(guid, name)
	local kind = guid:sub(1, 5)
	local boss = (kind == "0xF13" or kind == "0xF15") and R.FindBoss(tonumber(guid:sub(7, 12), 16), name) or false
	bossOf[guid] = boss
	return boss
end

-- The boss list has come or changed.
function R.ForgetCreatures()
	wipe(bossOf)
end

-- A hit between the group and a creature.
local function fight(guid, name)
	local boss = bossOf[guid]
	if boss == nil then boss = findBoss(guid, name) end
	if boss then R.Engage(boss) end
end

-----------------------------------------
-- events: (source guid, source name, target guid, target name, then the event's own values)

local function pulled(player)
	local now = GetTime()
	if now - lastFight > IDLE then player.pulls = player.pulls + 1 end
	lastFight = now
end

local function hit(source, sourceName, target, targetName, amount, overkill, spell)
	local from = members[source] or owners[source]
	local to = members[target]
	if from then
		if to or owners[target] then
			if not to then return end
		else
			fight(target, targetName)
			if not stats then return end
			pulled(from)
			if overkill and overkill > 0 then amount = amount - overkill end
			from.damage = from.damage + amount
			if amount > from.biggest then
				from.biggest = amount
				from.biggestSpell = spell
			end
			return
		end
	end
	if not to then
		if owners[target] and not from then fight(source, sourceName) end
		return
	end
	if not from then fight(source, sourceName) end
	if not stats then return end
	if not from then pulled(to) end
	to.taken = to.taken + amount
	to.lastFrom, to.lastSpell = sourceName, spell
end

local function heal(source, _, target, _, _, _, _, amount, overheal)
	local from = stats and (members[source] or owners[source])
	if from and (members[target] or owners[target]) then
		from.healing = from.healing + amount - overheal
		from.overheal = from.overheal + overheal
	end
end

local function spellHit(source, sourceName, target, targetName, _, spell, _, amount, overkill)
	hit(source, sourceName, target, targetName, amount, overkill, spell)
end

local events = {
	SWING_DAMAGE = function (source, sourceName, target, targetName, amount, overkill)
		hit(source, sourceName, target, targetName, amount, overkill, ACTION_SWING)
	end,
	SPELL_DAMAGE = spellHit,
	SPELL_PERIODIC_DAMAGE = spellHit,
	RANGE_DAMAGE = spellHit,
	DAMAGE_SHIELD = spellHit,
	DAMAGE_SPLIT = spellHit,

	ENVIRONMENTAL_DAMAGE = function (_, _, target, _, kind, amount)
		local to = stats and members[target]
		if to then
			to.taken = to.taken + amount
			to.lastFrom, to.lastSpell = nil, _G["ACTION_ENVIRONMENTAL_DAMAGE_" .. tostring(kind)] or kind
		end
	end,

	SPELL_HEAL = heal,
	SPELL_PERIODIC_HEAL = heal,

	SPELL_INTERRUPT = function (source)
		local from = stats and (members[source] or owners[source])
		if from then from.interrupts = from.interrupts + 1 end
	end,

	SPELL_AURA_APPLIED = function (source, _, target, _, _, spell)
		if not stats or not R.control[spell] then return end
		local from = members[source] or owners[source]
		if from and not members[target] and not owners[target] then from.control = from.control + 1 end
	end,

	SPELL_CAST_SUCCESS = function (source, _, _, _, id, spell)
		local from = members[source]
		if not from then return end
		if source == R.playerGuid then R.ItemMaybeUsed(spell) end
		if stats and R.POTIONS[id] then from.potions = from.potions + 1 end
	end,

	SPELL_SUMMON = function (source, _, target)
		local from = stats and (members[source] or owners[source])
		if from then owners[target] = from end
	end,

	PARTY_KILL = function (source)
		local from = stats and (members[source] or owners[source])
		if from then from.kills = from.kills + 1 end
	end,

	UNIT_DIED = function (_, _, target, targetName)
		local to = members[target]
		if to then
			-- Feign Death logs a death too.
			if targetName and UnitIsFeignDeath(targetName) then return end
			R.MemberDied()
			if stats then
				to.deaths = to.deaths + 1
				local run = R.run
				run.fallen[#run.fallen + 1] = { R.Elapsed(run), to.name, to.lastFrom or false, to.lastSpell or false }
			end
			return
		end
		local boss = bossOf[target]
		if boss == nil then boss = findBoss(target, targetName) end
		if boss then R.BossDied(boss) end
	end,
}

local function dispel(source)
	local from = stats and (members[source] or owners[source])
	if from then from.dispels = from.dispels + 1 end
end
events.SPELL_DISPEL = dispel
events.SPELL_STOLEN = dispel

R.OnRun("COMBAT_LOG_EVENT_UNFILTERED", function (_, event, source, sourceName, _, target, targetName, _, ...)
	local handle = events[event]
	if handle then handle(source, sourceName, target, targetName, ...) end
end)

R.On("PLAYER_LOGIN", function () R.playerGuid = UnitGUID("player") end)
