#!/usr/bin/env python3
"""Writes JournalDungeonRecap/Wings.lua: the creatures of Scarlet Monastery, Dire Maul and Stratholme that only live in
one of its wings, with that wing's Dungeon Finder id, from AzerothCore's creature.sql and creature_template.sql.

    python3 tools/wings.py <azerothcore>/data/sql/base/db_world
"""
import collections
import os
import re
import sys

# Animals, which are anywhere.
ANIMALS = {"Rat", "Roach", "Snake", "Squirrel", "Rabbit", "Frog", "Deer"}


def wing(instance, x, y):
    if instance == 189:
        if y > 1250 and x < 1300:
            return 164                          # Cathedral
        if x > 1500:
            return 18 if y > 900 else 163       # Graveyard, Armory
        return 165                              # Library
    if instance == 429:
        if y < -100:
            return 34                           # East
        return 38 if x > 200 else 36            # North, West
    return 274 if x > 3780 or y < -3560 else 40  # Stratholme: Service Entrance, Main Gate


def main():
    folder = sys.argv[1]
    names = {}
    for line in open(os.path.join(folder, "creature_template.sql"), encoding="utf-8"):
        match = re.match(r"\((\d+),(?:[^,]*,){5}'((?:[^'\\]|\\.)*)'", line)
        if match:
            names[int(match.group(1))] = match.group(2).replace("\\'", "'")
    found = collections.defaultdict(set)
    spawn = re.compile(r"\(\d+,(\d+),(\d+),(\d+),(189|329|429),(?:\d+,){5}([-\d.]+),([-\d.]+),")
    for line in open(os.path.join(folder, "creature.sql"), encoding="utf-8"):
        match = spawn.match(line)
        if match:
            for entry in {int(match.group(i)) for i in (1, 2, 3)} - {0}:
                found[entry].add(wing(int(match.group(4)), float(match.group(5)), float(match.group(6))))
    wings = collections.defaultdict(list)
    for entry, where in found.items():
        name = names.get(entry, "")
        if len(where) == 1 and name not in ANIMALS and not name.endswith("Trigger"):
            wings[min(where)].append(entry)
    out = ["-- Written by tools/wings.py. The creatures that only live in one wing of Scarlet Monastery, Dire Maul or",
           "-- Stratholme, by that wing's Dungeon Finder id: on foot, the first one you fight tells which wing it is.",
           "", "local R = JournalDungeonRecap", "", "R.WING_OF = {}", "for id, entries in pairs({"]
    for lfg in sorted(wings):
        entries, line = sorted(wings[lfg]), "\t[%d] = {" % lfg
        for entry in entries:
            if len(line) > 110:
                out.append(line)
                line = "\t\t"
            line += " %d," % entry if not line.endswith("\t") else "%d," % entry
        out.append(line.rstrip(",") + " },")
    out += ["}) do", "\tfor _, entry in ipairs(entries) do R.WING_OF[entry] = id end", "end", ""]
    target = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "JournalDungeonRecap", "Wings.lua")
    open(target, "w", newline="\n").write("\n".join(out))
    print({lfg: len(entries) for lfg, entries in wings.items()})


main()
