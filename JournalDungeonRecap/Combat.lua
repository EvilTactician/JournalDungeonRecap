-- What the combat log tells: boss fights and deaths everywhere, and in a five player dungeon each
-- player's numbers. The client gets these events anyway; reading them asks nothing of the server.

local R = JournalDungeonRecap

local tonumber = tonumber
local GetTime = GetTime

local IDLE = 6                -- seconds without a fight before the next hit is a pull

local members = {}            -- guid -> the player's record (true in a raid)
local units = {}              -- guid -> the unit
local owners = {}             -- pet, totem or guardian guid -> its owner's record
local bossOf = {}             -- creature guid -> its boss, or false
local lastFight = 0
local stats = false           -- per player numbers

-----------------------------------------
-- who's in the group

local FIELDS = { "damage", "healing", "overheal", "taken", "interrupts", "control", "dispels", "potions", "deaths", "kills",
	"pulls", "biggest",
	"bossDamage", "petDamage", "bossKills", "bossPulls",
	"hits", "crits",             -- hits and heals of their own, without what ticks
	"strikes", "misses",         -- abilities and shots: a dual wielder's white hits miss all the time
	"melee", "fire", "fell",     -- taken: white hits, spells and lava, falls
	"rescues", "resurrects", "lastStands", "prepared", "buffs", "dry", "fought", "sat", "health" }

local LOW = 0.20              -- healing someone below this is a rescue
local RESCUE_GAP = 10         -- seconds before the same one can be rescued again
local DRY, WET = 0.10, 0.30   -- out of mana below the one, until above the other
local LONG = 6                -- a fight that counts for who sat out

-- The level they came with and the one they have now.
local function noteLevel(player, unit)
	local level = UnitLevel(unit) or 0
	if level <= 0 then return end
	player.level = player.level or level
	player.level2 = max(player.level2 or level, level)
end

-- On leaving or ending the run, for what the last kill gave.
function R.NoteLevels(run)
	for guid, unit in pairs(units) do
		if run.players[guid] and UnitGUID(unit) == guid then noteLevel(run.players[guid], unit) end
	end
end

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
		run.players[guid] = player
	end
	-- Each time: a run started with an older version goes on too.
	for _, field in ipairs(FIELDS) do player[field] = player[field] or 0 end
	player.health = max(player.health, UnitHealthMax(unit) or 0)
	noteLevel(player, unit)
	units[guid] = unit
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
	wipe(units)
	if run.raid and GetNumRaidMembers() > 0 then
		for i = 1, GetNumRaidMembers() do addMember(run, "raid" .. i, "raidpet" .. i) end
	else
		addMember(run, "player", "pet")
		for i = 1, GetNumPartyMembers() do addMember(run, "party" .. i, "partypet" .. i) end
	end
end

function R.ResetCombat()
	wipe(members)
	wipe(units)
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
	local entry = (kind == "0xF13" or kind == "0xF15") and tonumber(guid:sub(7, 12), 16)
	local boss = entry and R.FindBoss(entry, name) or false
	bossOf[guid] = boss
	if entry and not boss and R.WING_OF[entry] then R.SawCreature(R.WING_OF[entry]) end
	return boss
end

-- The boss list has come or changed.
function R.ForgetCreatures()
	wipe(bossOf)
end

-- A hit between a player in the group, or their pet, and a creature. Returns its boss, or false.
local function fight(guid, name, player)
	local boss = bossOf[guid]
	if boss == nil then boss = findBoss(guid, name) end
	if boss and R.Engage(boss) and stats then player.bossPulls = player.bossPulls + 1 end
	return boss
end

-----------------------------------------
-- events: (source guid, source name, target guid, target name, then the event's own values)

local joined = {}             -- who did something in this fight
local fightStart = 0
local rescued = {}            -- guid -> when
local dry = {}                -- guid -> out of mana
local alone, aloneWon         -- the last one standing, and whether an enemy died since

-- Who did their bit in the fight that's over.
local function closeFight()
	if lastFight - fightStart >= LONG then
		for guid, player in pairs(members) do
			if joined[player] then
				player.fought = player.fought + 1
			elseif units[guid] and not UnitIsDeadOrGhost(units[guid]) then
				player.sat = player.sat + 1
			end
		end
	end
	wipe(joined)
end

-- Once a second in a fight: who's out of mana, and who's the only one left.
local watch = CreateFrame("Frame")
watch:Hide()
local wait, quiet = 0, 0
watch:SetScript("OnUpdate", function (self, elapsed)
	wait = wait - elapsed
	if wait > 0 then return end
	wait = 1
	if not R.run or not stats then
		self:Hide()
		return
	end
	local count, standing, last = 0, 0
	for guid, unit in pairs(units) do
		local player = members[guid]
		count = count + 1
		if not UnitIsDeadOrGhost(unit) then
			standing, last = standing + 1, player
			local most = UnitPowerType(unit) == 0 and UnitManaMax(unit) or 0
			if most > 0 then
				local mana = UnitMana(unit) / most
				if mana < DRY and not dry[guid] then
					dry[guid] = true
					player.dry = player.dry + 1
				elseif mana > WET then
					dry[guid] = nil
				end
			end
		end
	end
	if R.GroupInCombat() then
		quiet = 0
		if count > 2 and standing == 1 then
			if alone ~= last then alone, aloneWon = last, false end
		else
			alone = nil
		end
		return
	end
	quiet = quiet + 1
	if quiet < 3 then return end
	if alone and aloneWon and standing == 1 and last == alone then alone.lastStands = alone.lastStands + 1 end
	alone = nil
	self:Hide()
end)

-- A player in the group and an enemy are at it.
local function pulled(player)
	local now = GetTime()
	if now - lastFight > IDLE then
		closeFight()
		fightStart = now
		player.pulls = player.pulls + 1
		quiet = 0
		watch:Show()
	end
	lastFight = now
end

-- kind: "swing", "strike" for an ability or a shot, or nil for what ticks by itself.
local function hit(source, sourceName, target, targetName, amount, overkill, spell, kind, critical, school)
	local from = members[source] or owners[source]
	local to = members[target]
	if from then
		if to or owners[target] then
			if not to then return end
		else
			local boss = fight(target, targetName, from)
			if not stats then return end
			pulled(from)
			joined[from] = true
			if overkill and overkill > 0 then amount = amount - overkill end
			from.damage = from.damage + amount
			if boss then from.bossDamage = from.bossDamage + amount end
			if not members[source] then
				from.petDamage = from.petDamage + amount
			elseif kind then
				from.hits = from.hits + 1
				if critical then from.crits = from.crits + 1 end
				if kind == "strike" then from.strikes = from.strikes + 1 end
			end
			if amount > from.biggest then
				from.biggest = amount
				from.biggestSpell = spell
			end
			return
		end
	end
	if not to then
		if owners[target] and not from then fight(source, sourceName, owners[target]) end
		return
	end
	if not from then fight(source, sourceName, to) end
	if not stats then return end
	if not from then pulled(to) end
	to.taken = to.taken + amount
	if kind == "swing" then
		to.melee = to.melee + amount
	elseif school ~= 1 then
		to.fire = to.fire + amount
	end
	to.lastFrom, to.lastSpell = sourceName, spell
end

local function heal(source, _, target, _, _, _, _, amount, overheal)
	local from = stats and (members[source] or owners[source])
	if from and (members[target] or owners[target]) then
		from.healing = from.healing + amount - overheal
		from.overheal = from.overheal + overheal
		joined[from] = true
		return from
	end
end

-- The unit's health is still that from before the heal.
local function rescue(from, target)
	local unit = units[target]
	local health = unit and members[target] ~= from and UnitHealth(unit) or 0
	if health <= 0 or health >= UnitHealthMax(unit) * LOW then return end
	local now = GetTime()
	if now - (rescued[target] or -RESCUE_GAP) < RESCUE_GAP then return end
	rescued[target] = now
	from.rescues = from.rescues + 1
end

local function spellHit(source, sourceName, target, targetName, _, spell, school, amount, overkill, _, _, _, _, critical)
	hit(source, sourceName, target, targetName, amount, overkill, spell, "strike", critical, school)
end

local function spellTick(source, sourceName, target, targetName, _, spell, school, amount, overkill)
	hit(source, sourceName, target, targetName, amount, overkill, spell, nil, nil, school)
end

local function spellMissed(source, _, _, _, _, _, _, how)
	local from = stats and members[source]
	if from and (how == "MISS" or how == "RESIST") then
		from.strikes = from.strikes + 1
		from.misses = from.misses + 1
		joined[from] = true
	end
end

local events = {
	SWING_DAMAGE = function (source, sourceName, target, targetName, amount, overkill, _, _, _, _, critical)
		hit(source, sourceName, target, targetName, amount, overkill, ACTION_SWING, "swing", critical)
	end,
	SPELL_DAMAGE = spellHit,
	RANGE_DAMAGE = spellHit,
	SPELL_PERIODIC_DAMAGE = spellTick,
	DAMAGE_SHIELD = spellTick,
	DAMAGE_SPLIT = spellTick,
	SPELL_MISSED = spellMissed,
	RANGE_MISSED = spellMissed,

	ENVIRONMENTAL_DAMAGE = function (_, _, target, _, kind, amount)
		local to = stats and members[target]
		if to then
			to.taken = to.taken + amount
			local how = kind == "FALLING" and "fell" or "fire"
			to[how] = to[how] + amount
			to.lastFrom, to.lastSpell = nil, _G["ACTION_ENVIRONMENTAL_DAMAGE_" .. tostring(kind)] or kind
		end
	end,

	SPELL_HEAL = function (source, sourceName, target, targetName, id, spell, school, amount, overheal, absorbed, critical)
		local from = heal(source, sourceName, target, targetName, id, spell, school, amount, overheal)
		if not from or not members[source] then return end
		from.hits = from.hits + 1
		if critical then from.crits = from.crits + 1 end
		rescue(from, target)
	end,
	SPELL_PERIODIC_HEAL = heal,

	SPELL_INTERRUPT = function (source)
		local from = stats and (members[source] or owners[source])
		if from then
			from.interrupts = from.interrupts + 1
			joined[from] = true
		end
	end,

	SPELL_RESURRECT = function (source)
		local from = stats and members[source]
		if from then from.resurrects = from.resurrects + 1 end
	end,

	SPELL_AURA_APPLIED = function (source, _, target, _, _, spell)
		if not stats then return end
		if spell == R.wellFed then
			local player = members[target]
			if player then player.prepared = player.prepared + 1 end
			return
		end
		if not R.control[spell] then return end
		local from = members[source] or owners[source]
		if from and not members[target] and not owners[target] then from.control = from.control + 1 end
	end,

	SPELL_CAST_SUCCESS = function (source, _, _, _, id, spell)
		local from = members[source]
		if not from then return end
		if source == R.playerGuid then R.ItemMaybeUsed(spell) end
		if not stats then return end
		if R.POTIONS[id] then
			from.potions = from.potions + 1
		elseif R.ELIXIRS[id] then
			from.prepared = from.prepared + 1
		elseif R.buffs[spell] then
			from.buffs = from.buffs + 1
		end
	end,

	SPELL_SUMMON = function (source, _, target)
		local from = stats and (members[source] or owners[source])
		if from then owners[target] = from end
	end,

	PARTY_KILL = function (source, _, target)
		local from = stats and (members[source] or owners[source])
		if not from then return end
		from.kills = from.kills + 1
		if bossOf[target] then from.bossKills = from.bossKills + 1 end
		if alone == from then aloneWon = true end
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
