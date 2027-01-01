-- What the boss list alone doesn't tell: a dungeon's final boss, fights with several creatures,
-- and which spells count as crowd control.

local R = JournalDungeonRecap

-- The encounters that finish a dungeon or raid (AzerothCore's instance_encounters, the rows with a
-- lastEncounterDungeon), by creature. An instance with none of these ends with the last on its list.
local FINAL = { 639, 18373, 18344, 18473, 18708, 29311, 29120, 4829, 9018, 9019, 9568, 10363, 18096, 17881, 26533, 17942,
	17798, 17882, 35451, 11492, 11486, 11501, 26632, 7800, 29306, 17537, 17536, 17377, 16808, 24664, 12258, 12236, 12201,
	11520, 7358, 4421, 4543, 6487, 3975, 3977, 1853, 4275, 10813, 10440, 5709, 20912, 17977, 19220, 26723, 27656, 1716,
	31134, 2748, 28923, 27978, 23954, 26861, 3654, 7267, 22917, 11583, 17968, 21212, 34564, 19044, 17257, 15690, 11502,
	15990, 10184, 15727, 15339, 25315, 19622, 28859, 28860, 32871, 23863, 14834, 36502, 36658, 36954 }

-- One dungeon from end to end, though the Dungeon Finder splits it into wings: Blackrock Depths and
-- Maraudon, by map.
R.WHOLE = { [230] = true, [349] = true }

-- One encounter, several creatures: any of them starts the fight, and no single death ends it, so
-- the server is asked.
local GROUPS = {
	{ 9034, 9035, 9036, 9037, 9038, 9039, 9040 },                   -- The Seven
	{ 22520, 21684, 21752 },                                        -- Chess Event and its two kings
	{ 10813, 10812 },                                               -- Balnazzar: Grand Crusader Dathrohan
	{ 17537, 17307, 17536 },                                        -- Vazruden and Nazan
	{ 34928, 35119 },                                               -- Argent Champion
	{ 34657, 34701, 34702, 34703, 34705, 35569, 35570, 35571, 35572, 35617, 36082, 36083, 36086, 36087, 36088, 36089, 36090, 36091 }, -- Grand Champions
	{ 12435, 12557 },                                               -- Razorgore: Grethok the Controller
	{ 11583, 10162 },                                               -- Nefarian: Lord Victor Nefarius
	{ 14509, 11347, 11348 },                                        -- Thekal and his zealots
	{ 15082, 15083, 15084, 15085 },                                 -- Edge of Madness
	{ 15341, 15391, 15392, 15389, 15390, 15386, 15388, 15385 },     -- Rajaxx and his officers
	{ 15544, 15511, 15543 },                                        -- Silithid Royalty
	{ 15275, 15276 },                                               -- Twin Emperors
	{ 15727, 15589 },                                               -- C'Thun and the Eye
	{ 16063, 16064, 16065, 30549, 351037, 351038, 351039, 351040 }, -- The Four Horsemen
	{ 15928, 15929, 15930, 351000, 351001, 351002 },                -- Thaddius, Stalagg and Feugen, level 80 and 60
	{ 16152, 16151 },                                               -- Attumen and Midnight
	{ 16812, 17521, 17533, 17534, 17535, 17543, 17546, 17547, 18168 }, -- Opera
	{ 18831, 18832, 18834, 18835, 18836 },                          -- High King Maulgar
	{ 17257, 17256 },                                               -- Magtheridon and his channelers
	{ 19622, 20060, 20062, 20063, 20064 },                          -- Kael'thas and his advisors
	{ 23420, 23418, 23419 },                                        -- Reliquary of Souls
	{ 23426, 22949, 22950, 22951, 22952 },                          -- The Illidari Council
	{ 24892, 24850 },                                               -- Kalecgos
	{ 25165, 25166 },                                               -- Eredar Twins
	{ 25840, 25741 },                                               -- M'uru
	{ 25315, 25588 },                                               -- Kil'jaeden
	{ 32857, 32867, 32927 },                                        -- The Iron Council
	{ 33432, 33350, 33651, 33670 },                                 -- Mimiron
	{ 33288, 33134 },                                               -- Yogg-Saron
	{ 34797, 34796, 34799, 35144 },                                 -- Northrend Beasts
	{ 34441, 34444, 34445, 34447, 34448, 34449, 34450, 34451, 34453, 34454, 34455, 34456, 34458, 34459, 34460, 34461, 34463,
		34465, 34466, 34467, 34468, 34469, 34470, 34471, 34472, 34473, 34474, 34475 }, -- Faction Champions
	{ 34496, 34497 },                                               -- Twin Val'kyr
	{ 37970, 37972, 37973 },                                        -- Blood Prince Council
}

-- One encounter, one of several creatures: that one's death is the kill. The Ring of Law is
-- announcer Grimstone's to the server; Theldren's team isn't here, as all of it has to die.
R.ONE_OF = {
	[10096] = { 9027, 9028, 9029, 9030, 9031, 9032 },
}

-- Won without the boss dying, so the server is asked, once more a while later as some are credited late:
-- Ring of Law, Chess Event, Valithria Dreamwalker, the escape from the Lich King.
R.UNSEEN = { [10096] = true, [22520] = true, [36789] = true, [36954] = true }

-- Violet Hold: two of these six come out. The server only knows Erekem as the first prisoner and
-- Moragg as the second, whichever came when.
R.PRISONERS = { [29266] = true, [29312] = true, [29313] = true, [29314] = true, [29315] = true, [29316] = true }

-- Spells that take an enemy out of the fight, any rank: matched by name.
local CONTROL = { 118, 28272, 28271, 61305, 61721, 6770, 2094, 1776, 3355, 60210, 19386, 19503, 5782, 5484, 6358, 710, 1098,
	9484, 8122, 605, 2637, 339, 33786, 20066, 10326, 51514, 49203, 5246, 1513 }

-- Buffs for the group that last, one rank or kind of each: matched by name. Not shouts and the like,
-- which are cast again every fight.
local BUFFS = { 1243, 21562, 14752, 27681, 976, 27683, 6346, 1126, 21849, 467, 1459, 23028, 61024, 61316, 19740, 19742, 20217,
	20911, 25782, 25894, 25898, 25899 }
local WELL_FED = 19705

R.finals = {}
for _, entry in ipairs(FINAL) do R.finals[entry] = true end

R.groupOf = {}
for _, group in ipairs(GROUPS) do
	for _, entry in ipairs(group) do R.groupOf[entry] = group end
end

R.buffs = {}
for _, spell in ipairs(BUFFS) do
	local name = GetSpellInfo(spell)
	if name then R.buffs[name] = true end
end
R.wellFed = GetSpellInfo(WELL_FED)

R.control = {}
for _, spell in ipairs(CONTROL) do
	local name = GetSpellInfo(spell)
	if name then R.control[name] = true end
end
