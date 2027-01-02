-- The run: when it starts, pauses and ends, its bosses, and attempts and wipes on them.
--
-- A run starts on entering a dungeon or raid. Leaving pauses it, unless you leave as a ghost;
-- coming back within RESUME seconds carries on.
--
-- The clock stops when every boss is dead. With the final boss dead and others alive it runs on, as
-- not every group stops there; leaving then shows the results, timed to the last kill, and the run
-- is over once you don't come back. One left for good before the final boss is unfinished.
--
-- In a dungeon with wings those you've fought in or picked count (run.tracked), or all before that.
-- Going into another one within RESUME carries on the same run. The Dungeon Finder sends you to one
-- wing at a time: there each is a dungeon of its own, and every time you queue a run of its own.
--
-- R.run is the run being tracked. It lives in the character's saved variables, so a /reload keeps it.

local R = JournalDungeonRecap
local J = Journal

local RESUME = 30 * 60        -- seconds outside after which an unfinished run is over
local MIN_LENGTH = 3 * 60     -- an unfinished run shorter than this, without a boss fight, isn't kept
local QUIET = 4               -- seconds the whole group is out of combat before a boss fight is over
local LONG_FIGHT = 20         -- a fight worth asking the server about, where a boss can't be seen dying
local ASK_GAP = 10
local LATE = 20               -- seconds after a fight by which every win is credited

local attempts = {}           -- boss key -> { boss, deaths }
local lastAsked = 0
local inside = false

-----------------------------------------
-- time

function R.Elapsed(run)
	return run.elapsed + (run.since and max(0, time() - run.since) or 0)
end

-- When the latest boss died.
local function lastKill(run)
	local latest
	for _, kill in ipairs(run.kills) do latest = max(latest or 0, kill[2]) end
	return latest
end

-- Whether the final boss is dead: with several wings that count, that of each.
function R.FinalDead(run)
	if #run.kills == 0 then return false end
	local any = false
	for _, boss in ipairs(run.bosses) do
		if boss.final and R.InScope(run, boss) then
			if not boss.killedAt then return false end
			any = true
		end
	end
	return any
end

-- Cleared: every boss dead, or left with the final one dead.
function R.IsCleared(run)
	return run.completedAt ~= nil or (not run.since and not run.unfinished and R.FinalDead(run))
end

-- What the clock shows.
function R.RunTime(run)
	return run.completedAt or (R.IsCleared(run) and lastKill(run)) or R.Elapsed(run)
end

local function pause(run)
	R.NoteLevels(run)
	run.elapsed = R.Elapsed(run)
	run.since = nil
	run.leftAt = time()
end

-----------------------------------------
-- bosses

-- Whether a boss counts for this run: in a dungeon with wings, those of the wings that count.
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

-- Whether there are wings to go on into: bosses alive in those that don't count yet.
function R.MoreWings(run)
	if not run.wings or run.finder then return false end
	for _, boss in ipairs(run.bosses) do
		if not boss.rare and not boss.killedAt and not R.InScope(run, boss) then return true end
	end
	return false
end

local byEntry, byName = {}, {}

local function indexBosses(run)
	wipe(byEntry)
	wipe(byName)
	for _, boss in ipairs(run.bosses) do
		byName[boss.name] = boss
		if boss.entry > 0 and not R.PRISONERS[boss.entry] then
			for _, entry in ipairs(R.groupOf[boss.entry] or R.ONE_OF[boss.entry] or { boss.entry }) do byEntry[entry] = boss end
		end
	end
	R.ForgetCreatures()
end

-- The first to come out is the first prisoner, and stays it: after a wipe the same one comes again.
local function findPrisoner(entry)
	local free
	for _, boss in ipairs(R.run.bosses) do
		if R.PRISONERS[boss.entry] then
			if boss.prisoner == entry then return boss end
			if not free and not boss.prisoner and not boss.killedAt then free = boss end
		end
	end
	if free then free.prisoner = entry end
	return free
end

function R.FindBoss(entry, name)
	if R.PRISONERS[entry] then return findPrisoner(entry) end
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
			last[wing] = boss
		end
	end
	for wing, boss in pairs(last) do (known[wing] or boss).final = true end
end

-- Every boss dead stops the clock; fighting on into another wing starts it again.
local function checkComplete(run)
	local dead, total = R.CountBosses(run)
	if total > 0 and dead == total and #run.kills > 0 then
		if not run.completedAt then
			run.completedAt = lastKill(run)
			R.Notices.WatchLoot(run)
		end
	else
		run.completedAt, run.announced = nil, nil
	end
end

-- at: seconds into the run, or nil when it was dead before you came.
local function markKilled(run, boss, at)
	if boss.killedAt then return end
	boss.killedAt = at or -1
	attempts[boss.key] = nil
	if at and not boss.rare then
		run.kills[#run.kills + 1] = { boss.key, at }
		run.tracked[boss.wing] = true
		checkComplete(run)
	end
	R.BossesChanged()
end

-- Whether every wing was picked.
function R.IsFullClear(run)
	if not run.wings then return false end
	for _, boss in ipairs(run.bosses) do
		if not boss.rare and not run.tracked[boss.wing] then return false end
	end
	return true
end

-- A wing you've killed or are fighting a boss in, or queued for, can't be left out.
function R.WingFought(run, wing)
	if run.queued == wing then return true end
	for _, kill in ipairs(run.kills) do
		local boss = R.BossByKey(run, kill[1])
		if boss and boss.wing == wing then return true end
	end
	for _, attempt in pairs(attempts) do
		if attempt.boss.wing == wing then return true end
	end
	return false
end

-- The wings that count, for the leader's group: "0,2".
local function wingList(run)
	local list = {}
	for wing in pairs(run.tracked) do list[#list + 1] = wing end
	table.sort(list)
	return table.concat(list, ",")
end

-- The leader picks for everyone with the addon; anyone else only for themselves.
local function picked(run)
	run.picked = true
	if R.IsLeading() then R.Send("W:" .. run.key .. ":" .. wingList(run)) end
	checkComplete(run)
	R.BossesChanged()
end

function R.ToggleWing(run, wing)
	if not run.tracked[wing] then
		run.tracked[wing] = true
	elseif not R.WingFought(run, wing) then
		run.tracked[wing] = nil
	end
	picked(run)
end

-- The leader's wings, and those you've fought in yourself.
local function setWings(run, list)
	local wings = {}
	for wing in pairs(run.tracked) do
		if R.WingFought(run, wing) then wings[wing] = true end
	end
	for wing in list:gmatch("%d+") do wings[tonumber(wing)] = true end
	run.tracked = wings
	checkComplete(run)
	R.BossesChanged()
end

function R.ToggleFullClear(run)
	local full = R.IsFullClear(run)
	for _, boss in ipairs(run.bosses) do
		if not boss.rare then
			run.tracked[boss.wing] = (not full or R.WingFought(run, boss.wing)) or nil
		end
	end
	picked(run)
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
			local prisoners = 0
			for _, boss in ipairs(run.bosses) do
				if not boss.rare and J.Killed(status, variant, boss) then
					boss.confirmed = true
					if R.PRISONERS[boss.entry] then
						prisoners = prisoners + 1
					else
						markKilled(run, boss, at)
					end
				end
			end
			-- How many it knows of, not which.
			for _, boss in ipairs(run.bosses) do
				if prisoners > 0 and R.PRISONERS[boss.entry] then
					prisoners = prisoners - 1
					markKilled(run, boss, at)
				end
			end
		end
		if done then done(status, variant) end
	end, true)
end

-- In the Journal's order: a heroic mode's extra boss comes where it's fought, whatever its key.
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
	run.wings = nil
	if #inst.wings > 1 and not R.WHOLE[inst.map] then
		run.wings = {}
		for _, wing in ipairs(inst.wings) do
			run.wings[wing.index] = wing.name
			if run.finder and wing.lfgId == run.finderId then
				run.queued = wing.index
				run.tracked[wing.index] = true
			end
		end
	end
	markFinals(run)
	indexBosses(run)
end

-----------------------------------------
-- the group's other players with the addon

local PREFIX = "JDRECAP"

function R.InGroup()
	return GetNumPartyMembers() + GetNumRaidMembers() > 0
end

function R.IsLeading()
	return R.InGroup() and UnitIsPartyLeader("player") and true or false
end

function R.Send(message)
	SendAddonMessage(PREFIX, message, GetNumRaidMembers() > 0 and "RAID" or "PARTY")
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
				run.instance, run.variant, run.version = id, variantId, R.Version(inst, variant)
				run.short = R.ShortName(run.name, inst)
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
					-- What the leader picked before you came in.
					if run.wings and R.InGroup() and not R.IsLeading() then R.Send("Q:" .. run.key) end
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

function R.GroupInCombat()
	if UnitAffectingCombat("player") then return true end
	local raid = GetNumRaidMembers()
	local prefix, count = "party", GetNumPartyMembers()
	if raid > 0 then prefix, count = "raid", raid end
	for i = 1, count do
		if UnitAffectingCombat(prefix .. i) then return true end
	end
	return false
end

-- Asks again once the late ones are in too, while there's such a boss alive. at: when the fight was over.
local late = false
local function askLate(run, at)
	if late then return end
	for _, boss in ipairs(run.bosses) do
		if R.UNSEEN[boss.entry] and not boss.killedAt then
			late = true
			J.After(LATE, function ()
				late = false
				if R.run == run and not boss.killedAt then askKills(run, at) end
			end)
			return
		end
	end
end

-- The fight is over: a kill nobody saw is asked for, and what's still alive after someone died to it is a wipe.
local function judge(run)
	local over = attempts
	attempts = {}
	askLate(run, R.Elapsed(run) - QUIET)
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
	elseif R.GroupInCombat() then
		quiet = 0
	else
		quiet = quiet + 1
		if quiet >= QUIET then
			self:Hide()
			judge(R.run)
		end
	end
end)

-- Someone in the group and this boss are fighting. True when that starts the fight.
function R.Engage(boss)
	local run = R.run
	if not run or boss.killedAt or attempts[boss.key] then return end
	attempts[boss.key] = { boss = boss, deaths = 0 }
	if not boss.rare then
		run.tracked[boss.wing] = true
		checkComplete(run)
	end
	wait, quiet = 1, 0
	ticker:Show()
	R.BossesChanged()
	return true
end

function R.IsFighting(boss)
	return attempts[boss.key] ~= nil
end

function R.BossDied(boss)
	local run = R.run
	if not run then return end
	-- One of several creatures: only the server knows when the fight is won.
	if R.groupOf[boss.entry] then
		-- A king of the Chess Event: no fight of yours that ends.
		if R.UNSEEN[boss.entry] and not attempts[boss.key] and not boss.killedAt then askLate(run, R.Elapsed(run)) end
		return
	end
	markKilled(run, boss, R.Elapsed(run))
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
		if not boss.rare and not boss.killedAt and (boss.entry == 0 or R.groupOf[boss.entry] or R.UNSEEN[boss.entry]) then
			J.After(2, function () if R.run == run then askKills(run, R.Elapsed(run) - 2) end end)
			askLate(run, R.Elapsed(run))
			return
		end
	end
end)

-----------------------------------------
-- best times

-- The best times of a dungeon and the wings done in it: by how many bosses died, so skipping some
-- isn't faster than a full clear.
local function bests(run)
	if not run.instance then return {} end
	local wings = {}
	if run.wings then
		for wing in pairs(run.tracked) do wings[#wings + 1] = wing end
		table.sort(wings)
	end
	local key = run.instance .. ":" .. run.variant .. ":" .. table.concat(wings, ",")
	R.db.bests[key] = R.db.bests[key] or {}
	return R.db.bests[key]
end

-- The time to beat. During a run that's the fullest clear there is.
function R.Best(run)
	if run.stored or run.example then return run.best end
	local all = bests(run)
	if R.IsCleared(run) then return all[#run.kills] end
	local most
	for count in pairs(all) do
		if count >= #run.kills and (not most or count > most) then most = count end
	end
	return most and all[most]
end

-- Seconds ahead (negative) or behind your best at the latest kill, or nil.
function R.AgainstBest(run)
	local best = R.Best(run)
	local count = #run.kills
	local at = best and best.kills[count]
	return at and run.kills[count][2] - at
end

-- "first" or "best" for a cleared run that sets the time, unless some of its bosses were dead before you came.
function R.Record(run)
	if run.stored or run.example then return run.record end
	if not run.instance or not R.IsCleared(run) then return nil end
	for _, boss in ipairs(run.bosses) do
		if boss.killedAt == -1 and R.InScope(run, boss) then return nil end
	end
	local best = R.Best(run)
	return not best and "first" or R.RunTime(run) < best.time and "best" or nil
end

local function saveBest(run)
	run.record, run.best = R.Record(run), R.Best(run)
	if run.record then
		local kills = {}
		for i, kill in ipairs(run.kills) do kills[i] = kill[2] end
		bests(run)[#run.kills] = { time = R.RunTime(run), kills = kills }
	end
end

-----------------------------------------
-- start, pause, end

local function instanceKey()
	local name, kind, difficulty, difficultyName, players = GetInstanceInfo()
	if kind ~= "party" and kind ~= "raid" then return nil end
	-- Classic instances come without a name for it.
	if not difficultyName or difficultyName == "" then
		difficultyName = kind == "raid" and players and players > 0 and (players .. " Player") or _G["PLAYER_DIFFICULTY" .. (difficulty or 1)]
	end
	return name .. ":" .. kind .. ":" .. (difficulty or 1), name, kind, difficultyName, players
end

-- The Dungeon Finder's group: what it's for, as the window that says it's ready told. For a random
-- dungeon that's no wing's id, and the first boss you fight tells.
local proposed
local function onProposal()
	local exists, _, id = GetLFGProposal()
	if not exists then return end
	local run = R.run
	-- Someone to fill a place in the group you're in isn't another dungeon.
	local filling = IsPartyLFG() and run and run.finder and not R.FinalDead(run)
	proposed = not filling and id or nil
end
R.On("LFG_PROPOSAL_SHOW", onProposal)
R.On("LFG_PROPOSAL_UPDATE", onProposal)
R.On("LFG_PROPOSAL_FAILED", function () proposed = nil end)
R.On("LFG_PROPOSAL_SUCCEEDED", function ()
	if not proposed then return end
	local last = R.char.finder
	R.char.finder = { id = proposed, count = (last and last.count or 0) + 1 }
	R.char.ended, proposed = nil, nil
end)

local function finderGroup()
	return IsPartyLFG() and (R.char.finder or { count = 0 }) or nil
end

-- Whether you came in for something else than this run: queued again, or on foot after the Dungeon
-- Finder. Only once you've been outside, as after logging in the group isn't known yet.
local function queuedAgain(run)
	if not run.wings then return false end
	local finder = finderGroup()
	if finder then return run.finder ~= finder.count end
	return run.finder ~= nil and run.left == true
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
	local finder = finderGroup()
	local run = {
		finder = finder and finder.count, finderId = finder and finder.id,
		key = key, name = name, kind = kind, difficulty = difficulty,
		-- Upper Blackrock Spire is a dungeon done as a raid.
		raid = kind == "raid" or GetNumRaidMembers() > 0,
		who = UnitName("player"), level = UnitLevel("player"),
		started = time(), since = time(), elapsed = 0,
		bosses = {}, tracked = {}, kills = {}, players = {}, drops = {}, used = {}, loot = {}, reputation = {}, fallen = {},
		wipes = 0, deaths = 0, coin = 0, repairs = 0, xp = 0,
	}
	track(run)
	if fresh then loadBosses(run) else J.After(1, function () loadBosses(run) end) end
end

local function resumeRun(run)
	run.since = time()
	-- Back in after clearing a wing: the clock runs again. A kill stops it, or leaving without one.
	if run.left then run.completedAt, run.announced = nil, nil end
	run.leftAt, run.loaded, run.left = nil, nil, nil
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

-- Into the history. What it was worth is settled a little later, when the last prices are in.
local function store(run)
	saveBest(run)
	run.completedAt = R.IsCleared(run) and R.RunTime(run) or nil
	local you = run.players[UnitGUID("player")]
	run.level2 = you and you.level2 or UnitLevel("player")
	run.date = date("%d %b %Y %H:%M")
	run.since, run.leftAt, run.loaded, run.announced, run.left = nil, nil, nil, nil, nil
	run.stored = true
	table.insert(R.db.history, 1, run)
	while #R.db.history > R.HISTORY_LIMIT do table.remove(R.db.history) end
	R.AskPrices()
	J.After(15, function () R.SettleCosts(run) end)
end

-- A run that's over without you ending it.
function R.CloseRun()
	local run = R.run
	if not run then return end
	if run.since then pause(run) end
	run.unfinished = not R.IsCleared(run) or nil
	if not run.unfinished or #run.kills > 0 or run.wipes > 0 or R.Elapsed(run) >= MIN_LENGTH then store(run) end
	forget()
end

-- Ends the run by hand, also halfway: the results open whatever is still alive.
local function endRun()
	local run = R.run
	if run.since then
		R.FinishLoot()
		pause(run)
	end
	run.unfinished = not R.IsCleared(run) or nil
	store(run)
	forget()
	-- Not started again until you've been outside.
	if inside then R.char.ended = run.key end
	if run.raid then
		R.Print(R.Name(run) .. " saved to your earlier runs.")
	else
		R.ShowResults(run)
	end
end

-- The leader ends it for everyone with the addon; anyone else only for themselves.
function R.EndRun()
	local run = R.run
	if not run then
		R.Print("you're not in a run.")
		return
	end
	if run.since and R.IsLeading() then R.Send("E:" .. run.key) end
	endRun()
end

R.On("CHAT_MSG_ADDON", function (prefix, message, _, sender)
	if prefix ~= PREFIX or sender == UnitName("player") then return end
	local run = R.run
	if not run then return end
	if message == "Q:" .. run.key then
		if run.picked and R.IsLeading() then
			SendAddonMessage(PREFIX, "W:" .. run.key .. ":" .. wingList(run), "WHISPER", sender)
		end
	elseif not UnitIsPartyLeader(sender) then
		return
	elseif message == "E:" .. run.key then
		if not run.since then return end
		R.Print(sender .. " ended the run.")
		endRun()
	else
		local start = "W:" .. run.key .. ":"
		if message:sub(1, #start) == start then setWings(run, message:sub(#start + 1)) end
	end
end)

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
		if run and run.key == key and not run.unfinished and not queuedAgain(run) then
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
	local leaving = run.since ~= nil
	if leaving then
		R.FinishLoot()
		pause(run)
		run.left = true
		stopTracking()
	end
	if run.completedAt and not R.MoreWings(run) then
		R.CloseRun()
	else
		-- Which of its kills the server has too: that's how a new copy is told from this one on coming back.
		askKills(run, R.Elapsed(run))
		checkExpired()
		R.UpdateMinimapButton()
		J.After(RESUME + 1, checkExpired)
	end
	if leaving and R.IsCleared(run) and not run.raid and R.db.autoResults then
		R.AskPrices()
		J.After(2, function () R.ShowResults(run) end)
	end
end

-- The instance's difficulty can arrive a moment after the loading screen.
R.On("PLAYER_ENTERING_WORLD", function () J.Debounce("recapwhere", 1, function () whereAmI() R.UpdateMinimapButton() end) end)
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
