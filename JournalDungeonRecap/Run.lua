-- The run: when it starts, pauses and ends, its bosses, and attempts and wipes on them.
--
-- A run starts on entering a dungeon or raid. Leaving pauses it, unless you leave as a ghost;
-- coming back within RESUME seconds carries on. It's complete once the final boss is dead, and
-- goes to the history on leaving. One left for good before that goes there as unfinished.
--
-- R.run is the run being tracked. It lives in the character's saved variables, so a /reload keeps it.

local R = JournalDungeonRecap
local J = Journal

local RESUME = 30 * 60        -- seconds outside after which an unfinished run is over
local MIN_LENGTH = 3 * 60     -- an unfinished run shorter than this, without a boss fight, isn't kept
local QUIET = 4               -- seconds the whole group is out of combat before a boss fight is over
local LONG_FIGHT = 20         -- a fight worth asking the server about, where a boss can't be seen dying
local ASK_GAP = 10

local attempts = {}           -- boss key -> { boss, deaths }
local lastAsked = 0
local inside = false

-----------------------------------------
-- time

function R.Elapsed(run)
	return run.elapsed + (run.since and max(0, time() - run.since) or 0)
end

-- What the clock shows: it stops with the final boss.
function R.RunTime(run)
	return run.completedAt or R.Elapsed(run)
end

local function pause(run)
	run.elapsed = R.Elapsed(run)
	run.since = nil
	run.leftAt = time()
end

-----------------------------------------
-- bosses

-- Whether a boss counts for this run: in a dungeon with wings, those of the wings you've fought in.
function R.InScope(run, boss)
	return not boss.rare and (not run.wings or not next(run.tracked) or run.tracked[boss.wing] or false)
end

function R.CountBosses(run)
	local dead, total = 0, 0
	for _, boss in ipairs(run.bosses) do
		if R.InScope(run, boss) then
			total = total + 1
			if boss.killedAt then dead = dead + 1 end
		end
	end
	return dead, total
end

local byEntry, byName = {}, {}

local function indexBosses(run)
	wipe(byEntry)
	wipe(byName)
	for _, boss in ipairs(run.bosses) do
		byName[boss.name] = boss
		if boss.entry > 0 then
			for _, entry in ipairs(R.groupOf[boss.entry] or { boss.entry }) do byEntry[entry] = boss end
		end
	end
	R.ForgetCreatures()
end

function R.FindBoss(entry, name)
	return byEntry[entry] or byName[name]
end

-- The final boss of each wing, or of the instance.
local function markFinals(run)
	local last, known = {}, {}
	for _, boss in ipairs(run.bosses) do
		boss.final = nil
		if not boss.rare then
			local wing = run.wings and boss.wing or 0
			if R.finals[boss.entry] then known[wing] = boss end
			if not last[wing] or boss.key > last[wing].key then last[wing] = boss end
		end
	end
	for wing, boss in pairs(last) do (known[wing] or boss).final = true end
end

local function complete(run, boss, at)
	run.completedAt = at
	run.finalBoss = boss.key
	R.Notices.WatchLoot(run)
end

-- On into another wing after the final boss: the run isn't over after all.
local function carryOn(run, boss)
	local ended = run.completedAt and run.wings and R.BossByKey(run, run.finalBoss)
	if ended and ended.wing ~= boss.wing then run.completedAt = nil end
end

-- at: seconds into the run, or nil when it was dead before you came.
local function markKilled(run, boss, at)
	if boss.killedAt then return end
	boss.killedAt = at or -1
	attempts[boss.key] = nil
	if at and not boss.rare then
		run.kills[#run.kills + 1] = { boss.key, at }
		run.tracked[boss.wing] = true
		if boss.final then
			complete(run, boss, at)
		else
			carryOn(run, boss)
		end
	end
	R.BossesChanged()
end

function R.BossByKey(run, key)
	for _, boss in ipairs(run.bosses) do
		if boss.key == key then return boss end
	end
end

-- Asks the server which bosses are dead. at: when those we didn't see die are taken to have.
local function askKills(run, at, done)
	local inst = run.instance and J.Instance(run.instance)
	local variant = inst and J.Variant(inst, run.variant)
	if not variant or not J.serverReady then
		if done then done() end
		return
	end
	lastAsked = GetTime()
	J.LoadStatus(inst, function (status)
		if R.run ~= run then return end
		if status then
			for _, boss in ipairs(run.bosses) do
				if not boss.rare and J.Killed(status, variant, boss) then
					boss.confirmed = true
					markKilled(run, boss, at)
				end
			end
		end
		if done then done(status, variant) end
	end, true)
end

local function buildBosses(run, inst, variant, list)
	local known = {}
	for _, boss in ipairs(run.bosses) do known[boss.key] = boss end
	run.bosses = {}
	for _, b in ipairs(list) do
		if b.rare or J.BossOnVariant(b, variant) then
			local boss = known[b.key] or { key = b.key, wipes = 0 }
			boss.name, boss.wing, boss.rare, boss.entry = b.name, b.wing, b.rare or nil, tonumber(b.display) or 0
			run.bosses[#run.bosses + 1] = boss
		end
	end
	table.sort(run.bosses, function (a, b)
		if a.rare ~= b.rare then return not a.rare end
		return a.key < b.key
	end)
	run.wings = nil
	if #inst.wings > 1 then
		run.wings = {}
		for _, wing in ipairs(inst.wings) do run.wings[wing.index] = wing.name end
	end
	markFinals(run)
	indexBosses(run)
end

local startRun

-- The boss list and what's dead already. resumed: bosses that died are this run's, not an earlier one's.
local function loadBosses(run, resumed, tries)
	if R.run ~= run or not J.serverReady then return end -- READY asks again
	J.Here(function (id, variantId)
		if R.run ~= run then return end
		if not id then
			if (tries or 1) < 4 then J.After(3, function () loadBosses(run, resumed, (tries or 1) + 1) end) end
			return
		end
		J.LoadInstances(function (byId)
			local inst = byId and byId[id]
			local variant = inst and J.Variant(inst, variantId)
			if R.run ~= run or not variant then return end
			J.LoadBosses(inst, function (list)
				if R.run ~= run or not list then return end
				run.instance, run.variant = id, variantId
				buildBosses(run, inst, variant, list)
				askKills(run, resumed and R.Elapsed(run) or nil, function (status)
					-- A boss this run killed that's alive again: this is a new copy of the dungeon.
					if resumed and status then
						for _, boss in ipairs(run.bosses) do
							if boss.confirmed and not J.Killed(status, variant, boss) then
								startRun(true)
								return
							end
						end
					end
					run.loaded = true
					if not resumed then R.Notices.Entered(run) end
					R.BossesChanged()
				end)
			end)
		end)
	end)
end

-----------------------------------------
-- boss fights

local ticker = CreateFrame("Frame")
ticker:Hide()

local function groupInCombat()
	if UnitAffectingCombat("player") then return true end
	local raid = GetNumRaidMembers()
	local prefix, count = "party", GetNumPartyMembers()
	if raid > 0 then prefix, count = "raid", raid end
	for i = 1, count do
		if UnitAffectingCombat(prefix .. i) then return true end
	end
	return false
end

-- The fight is over: a kill nobody saw is asked for, and what's still alive after someone died to it is a wipe.
local function judge(run)
	local over = attempts
	attempts = {}
	askKills(run, R.Elapsed(run) - QUIET, function ()
		local wiped = false
		for _, attempt in pairs(over) do
			if not attempt.boss.killedAt and attempt.deaths > 0 then
				attempt.boss.wipes = attempt.boss.wipes + 1
				wiped = true
			end
		end
		if wiped then run.wipes = run.wipes + 1 end
		R.Changed()
	end)
end

local wait, quiet = 0, 0
ticker:SetScript("OnUpdate", function (self, elapsed)
	wait = wait - elapsed
	if wait > 0 then return end
	wait = 1
	if not R.run or not next(attempts) then
		self:Hide()
	elseif groupInCombat() then
		quiet = 0
	else
		quiet = quiet + 1
		if quiet >= QUIET then
			self:Hide()
			judge(R.run)
		end
	end
end)

-- Someone in the group and this boss are fighting.
function R.Engage(boss)
	local run = R.run
	if not run or boss.killedAt or attempts[boss.key] then return end
	attempts[boss.key] = { boss = boss, deaths = 0 }
	if not boss.rare then
		run.tracked[boss.wing] = true
		carryOn(run, boss)
	end
	wait, quiet = 1, 0
	ticker:Show()
	R.BossesChanged()
end

function R.IsFighting(boss)
	return attempts[boss.key] ~= nil
end

function R.BossDied(boss)
	-- One of several creatures: only the server knows when the fight is won.
	if not R.run or R.groupOf[boss.entry] then return end
	markKilled(R.run, boss, R.Elapsed(R.run))
end

function R.MemberDied()
	R.run.deaths = R.run.deaths + 1
	for _, attempt in pairs(attempts) do attempt.deaths = attempt.deaths + 1 end
	R.Changed()
end

-- Fights won by a script or a spell, with no boss to see: after a long fight the server is asked,
-- and only while the instance still has such a boss alive.
local fightStart
R.OnRun("PLAYER_REGEN_DISABLED", function () fightStart = GetTime() end)
R.OnRun("PLAYER_REGEN_ENABLED", function ()
	local run = R.run
	if not run or not fightStart or next(attempts) then return end
	local now, length = GetTime(), GetTime() - fightStart
	fightStart = nil
	if length < LONG_FIGHT or now - lastAsked < ASK_GAP then return end
	for _, boss in ipairs(run.bosses) do
		if not boss.rare and not boss.killedAt and (boss.entry == 0 or R.groupOf[boss.entry]) then
			J.After(2, function () if R.run == run then askKills(run, R.Elapsed(run) - 2) end end)
			return
		end
	end
end)

-----------------------------------------
-- best times

local function bestKey(run)
	if not run.instance then return nil end
	local wings = {}
	if run.wings then
		for wing in pairs(run.tracked) do wings[#wings + 1] = wing end
		table.sort(wings)
	end
	return run.instance .. ":" .. run.variant .. ":" .. table.concat(wings, ",")
end

function R.Best(run)
	if run.completedAt and run.best then return run.best end
	local key = bestKey(run)
	return key and R.db.best[key]
end

-- Seconds ahead (negative) or behind your best at the latest kill, or nil.
function R.AgainstBest(run)
	local best = R.Best(run)
	local count = #run.kills
	local at = best and best.kills and best.kills[count]
	return at and run.kills[count][2] - at
end

local function isFullRun(run)
	for _, boss in ipairs(run.bosses) do
		if boss.killedAt == -1 and R.InScope(run, boss) then return false end
	end
	return true
end

local function saveBest(run)
	local key = bestKey(run)
	if not key or not isFullRun(run) then return end
	local best = R.db.best[key]
	run.best = best -- the one to beat, for the results
	if not best or run.completedAt < best.time then
		local kills = {}
		for i, kill in ipairs(run.kills) do kills[i] = kill[2] end
		R.db.best[key] = { time = run.completedAt, kills = kills }
		run.record = true
	end
end

-----------------------------------------
-- start, pause, end

local function instanceKey()
	local name, kind, difficulty, difficultyName, players = GetInstanceInfo()
	if kind ~= "party" and kind ~= "raid" then return nil end
	return name .. ":" .. kind .. ":" .. (difficulty or 1), name, kind, difficultyName, players
end

local function track(run)
	R.char.current = run
	R.run = run
	R.ResetCombat(run)
	R.ResetLoot(run)
	R.SetTracking(true)
	R.UpdateMembers()
	R.UpdateMinimapButton()
	R.Changed()
end

local function stopTracking()
	R.SetTracking(false)
	ticker:Hide()
	attempts = {}
	fightStart = nil
end

startRun = function (fresh)
	local key, name, kind, difficulty = instanceKey()
	if not key then return end
	if R.run then R.CloseRun() end
	local run = {
		key = key, name = name, kind = kind, difficulty = difficulty,
		-- Upper Blackrock Spire is a dungeon done as a raid.
		raid = kind == "raid" or GetNumRaidMembers() > 0,
		who = UnitName("player"), level = UnitLevel("player"),
		started = time(), since = time(), elapsed = 0,
		bosses = {}, tracked = {}, kills = {}, players = {}, drops = {}, used = {}, reputation = {}, fallen = {},
		wipes = 0, deaths = 0, coin = 0, vendor = 0, repairs = 0, xp = 0,
	}
	track(run)
	if fresh then loadBosses(run) else J.After(1, function () loadBosses(run) end) end
end

local function resumeRun(run)
	run.since = time()
	run.leftAt, run.loaded = nil, nil
	track(run)
	indexBosses(run)
	J.After(1, function () loadBosses(run, true) end)
end

local function forget()
	stopTracking()
	R.run = nil
	R.char.current = nil
	R.UpdateMinimapButton()
	R.Changed()
end

-- Into the history, with today's prices and without what only tracking needs.
local function store(run)
	run.costs = R.Costs(run)
	run.level2 = UnitLevel("player")
	run.date = date("%d %b %Y %H:%M")
	run.time = R.RunTime(run)
	run.since, run.leftAt, run.loaded = nil, nil, nil
	table.insert(R.db.history, 1, run)
	while #R.db.history > R.HISTORY_LIMIT do table.remove(R.db.history) end
end

-- An unfinished run that's over.
function R.CloseRun()
	local run = R.run
	if not run then return end
	if run.since then pause(run) end
	if run.completedAt then
		saveBest(run)
		store(run)
	else
		run.unfinished = true
		local fought = #run.kills > 0 or run.wipes > 0
		if fought or R.Elapsed(run) >= MIN_LENGTH then store(run) end
	end
	forget()
end

local function finishRun(run)
	saveBest(run)
	store(run)
	forget()
	if not run.raid and R.db.autoResults then
		J.After(2, function () R.ShowResults(run) end)
	end
end

-- Ends the run by hand, also halfway: the results open whatever is still alive.
function R.EndRun()
	local run = R.run
	if not run then
		R.Print("you're not in a run.")
		return
	end
	local wasInside = inside
	if run.since then R.FinishLoot() end
	if run.since then pause(run) end
	if run.completedAt then saveBest(run) else run.unfinished = true end
	store(run)
	forget()
	-- Not started again until you've been outside.
	if wasInside then R.char.ended = run.key end
	if run.raid then
		R.Print(run.name .. " saved to your earlier runs.")
	else
		R.ShowResults(run)
	end
end

local function checkExpired()
	local run = R.run
	if run and not run.since and run.leftAt and time() - run.leftAt >= RESUME then R.CloseRun() end
end

local function isGhost()
	return UnitIsDeadOrGhost("player")
end

local function whereAmI()
	local key = instanceKey()
	local run = R.run or R.char.current
	inside = key ~= nil
	if key then
		if R.char.ended == key then return end
		R.char.ended = nil
		if run and run.key == key and not run.unfinished then
			R.run = run
			if run.since then
				-- Back from a corpse run: nothing stopped.
				R.UpdateMembers()
				R.Changed()
			elseif run.leftAt and time() - run.leftAt < RESUME then
				resumeRun(run)
			else
				startRun()
			end
		else
			R.run = run
			startRun()
		end
		return
	end
	R.char.ended = nil
	if not run then return end
	R.run = run
	if isGhost() then return end
	if run.since then
		R.FinishLoot()
		pause(run)
		stopTracking()
	end
	if run.completedAt then
		finishRun(run)
	else
		-- Which of its kills the server has too: that's how a new copy is told from this one on coming back.
		askKills(run, R.Elapsed(run))
		checkExpired()
		R.UpdateMinimapButton()
		J.After(RESUME + 1, checkExpired)
	end
end

-- The instance's difficulty can arrive a moment after the loading screen.
R.On("PLAYER_ENTERING_WORLD", function () J.Debounce("recapwhere", 1, whereAmI) end)
-- Alive again outside, after a corpse run that ended at the spirit healer.
local function revived()
	if R.run and R.run.since and not inside and not isGhost() then whereAmI() end
end
R.On("PLAYER_ALIVE", revived)
R.On("PLAYER_UNGHOST", revived)

R.On("PLAYER_LOGOUT", function ()
	if R.run and R.run.since then pause(R.run) end
end)

local resetPattern = "^" .. INSTANCE_RESET_SUCCESS:gsub("[%(%)%.%-%+%[%]%?%*]", "%%%0"):gsub("%%s", "(.+)") .. "$"
R.On("CHAT_MSG_SYSTEM", function (message)
	local run = R.run
	if run and not run.since and message:match(resetPattern) == run.name then R.CloseRun() end
end)

J.On("READY", function ()
	local run = R.run
	if run and run.since and not run.loaded then J.After(1, function () loadBosses(run, #run.bosses > 0) end) end
end)
