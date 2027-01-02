# Dungeon Recap 1.0.9

<div align="center">

![Interface Version](https://img.shields.io/badge/Interface-30300-blue)
![WoW Version](https://img.shields.io/badge/WoW-3.3.5a-orange)
[![Version](https://img.shields.io/badge/Version-1.0.9-green)](https://github.com/EvilTactician/JournalDungeonRecap)
[![License](https://img.shields.io/badge/License-MIT-yellow)](LICENSE)

**A World of Warcraft 3.3.5a addon that keeps track of your dungeon and raid runs, and ends a dungeon with a
results screen: everyone's numbers, drops and accolades.**

</div>

## Screenshots

*These are temporary screenshots, taken during user acceptance testing (UAT) of earlier versions. Proper ones will replace them down the line.*

<img alt="The results screen" src="Screenshots/Results.png" />
<details>
<summary>Click for more screenshots</summary>
  <img alt="The panel in a dungeon with wings" src="Screenshots/Wings.png" /> <img alt="The panel in a raid" src="Screenshots/Raid.png" />
  <img alt="Earlier runs" src="Screenshots/EarlierRuns.png" />

</details>

## During a run

A run starts by itself when you enter a dungeon or raid. A notice at the top of the screen says so, and a button
on the minimap's edge shows how many bosses are down. Click either for the panel:

- **Bosses**, ticked off as they die, with the time of each kill. Join a run halfway and the ones that are
  already dead are ticked too. See [wings](#wings) for Scarlet Monastery, Dire Maul and Stratholme.
- **Time**, and how far ahead of or behind your best run you are. It pauses while you're outside, but not on a corpse run.
- **Wipes** per boss: a boss fight in which someone died and the boss didn't.
- **Deaths**, with what killed whom in the tooltip.
- **What it earns and costs you**: your share of the coin, what your loot is worth, the consumables you used and the
  wear on your gear, repaired or not.
- **Drops**, rare and better, and who got them.
- **Experience and reputation**.

Outside a run, click the minimap button for your earlier runs, or right-click it for the latest results and the
options. It can be set to show only during a run, or not at all.

### Wings

Scarlet Monastery, Dire Maul and Stratholme have wings with their own entrances. The panel lists them all; from the
first boss you fight, only that boss's wing counts.

- Click a wing to count it too, or to leave it out again. Fighting one of its bosses also adds it.
- Tick **Full clear** to count every wing. The results then open once they're all done.
- The group leader's clicks set it for everyone in the group who has the addon, also for those who come in later.
  Anyone else's only change their own panel.
- Cleared a wing? The results open when you leave, and going into another wing within half an hour carries on
  the same run. To keep them apart, end the run first.

Through the **Dungeon Finder** each of those wings is a dungeon of its own, as it sends you to one at a time. The panel
only lists the wing you queued for, leaving once it's done ends the run, and queueing again starts a new one. In a
random dungeon the addon learns the wing from the first boss you fight.

Blackrock Depths and Maraudon are one list, as you walk through them in one go.

## The results

Not every group stops at the final boss, so a run ends in one of these ways:

- **Every boss is dead**: the clock stops, a notice says so after the last roll, and the results open when you leave.
- **You leave with the final boss dead and others alive**: the results open, timed to the last boss you killed. Come back
  within half an hour and the run carries on.
- **You end it yourself**: right-click the minimap button, or `/recap end`. When the group leader does, it ends for
  everyone in the group who has the addon.

Each of the five players has a column with their class, level (gold if they levelled up on the way), role, numbers, drops
and up to three accolades:

- **In gold, silver or bronze**, such as **Big Numbers** for 40%, 35% or 30% of the damage. In a group of two or
  three it takes more.
- **For the best at something**, such as **Last One Standing**. The rarest come first.
- **In grey, for what went wrong**, such as **Leeroy Jenkins**: one at most, and everyone has a positive one too.

Point at a player's column for everything they earned.

Raids get the panel and a place in your earlier runs, but no results screen.

Your last 100 runs are kept, along with your best times. Those are kept by how many bosses died, so skipping
some isn't faster than a full clear.

## Requirements

| | |
|---|---|
| [mod-forever-journal](https://github.com/EvilTactician/wow-mod-forever-journal) | **Required**, the server module and its Journal addon: the boss lists, and which bosses are dead. |
| [mod-retail-ah](https://github.com/EvilTactician/wow-mod-retail-ah) with [mod-ah-bot-plus](https://github.com/EvilTactician/wow-mod-ah-bot-plus) | Optional. Loot and consumables are counted at what the auction house bot pays for them, after the auction house's cut, or a vendor where that's more. It needs the bot's `AuctionHouseBot.Seller.StablePrices`. Without it everything is counted at its vendor price. |
| [DragonUI](https://github.com/EvilTactician/wow-addon-DragonUI) 3.3.4 or later | Optional. Role icons like the ones on its party frames, and the minimap button hides in farm mode. |

There's no server module of its own.

## Installation

Copy the `JournalDungeonRecap` folder into `Interface/AddOns`.

## Commands

| Command | |
|---|---|
| `/recap` | Shows or hides the panel. |
| `/recap results` | The results so far, or of your latest dungeon. |
| `/recap history` | Your earlier runs. |
| `/recap end` | Ends the run you're in, for when you stop before the final boss. |
| `/recap options` | The options, also under Interface > AddOns. |
| `/recap example` | The results screen with made-up numbers. |

## Good to know

- Heroic dungeons and the sizes of a raid are runs of their own, each with its best times. The panel and your earlier
  runs say which one it is.
- Bosses only a heroic dungeon has, such as Yor in Mana-Tombs, need Journal 2.16.13 or later.
- The run you're in is at the top of your earlier runs, as in progress or paused. An unfinished one of under three
  minutes, without a kill or a wipe, isn't kept.
- An unfinished run carries on if you're back within half an hour. After that, or once the dungeon is reset, it goes to
  your earlier runs as unfinished. The party breaking up doesn't end a run by itself.
- Loot counts when you receive it, so it doesn't matter if it goes to a reagent bank. Things that don't stack, such as gear,
  recipes and lockboxes, only count while they're in your bags and not soulbound when the run ends. Sold on the way, they
  count for what the vendor paid; disenchanted, the materials count instead.
- The numbers come from the combat log, which reaches about 170 yards in a dungeon.
- Damage absorbed by a shield, such as Power Word: Shield, isn't in the 3.3.5a combat log as healing, so it isn't counted.
- Bags and gear are only looked at outside combat. A potion looted and drunk in the same fight isn't counted.
- Ammunition and spell reagents aren't counted as consumables.
- **Traffic:** one or two small requests when you enter, one after a boss fight that ends without a kill in sight, one when
  you leave with bosses alive, one when the leader picks wings or ends the run, and one now and then for the prices of new kinds of items, many at a time. Outside dungeons and raids it does nothing.

## Development

`lua5.1 tools/tests/run_test.lua <Journal addon folder> <GlobalStrings.lua>` plays runs through the addon with a faked game and server.
`tools/potions.py` makes `Potions.lua` from AzerothCore's `item_template`.

## Credits

- **EvilTactician** - author
