# Dungeon Farm Stats

Real gold per hour for dungeon farms in World of Warcraft: Forever. Every run is timed, every drop is
counted, and each dungeon keeps its own history: **Blackrock Depths**, **Zul'Farrak** and **Maraudon**.

![The Runs page: averages, gold per hour run by run, and how an average run earns its gold](docs/images/runs.png)

## In the game

`/farm` opens the window. The tabs on its right side are the dungeons, the ones below are the pages. Every
page opens on what a run usually comes to; the card on top of the list goes back there. Cards, bars, bosses
and items all lead somewhere when clicked, and the charts read out under the mouse.

- **Runs**: your averages and bests, run by run, and how an average run earns its gold. A day's heading
  does the same for that day. A run shows its gold over time against your best one, boss times against
  your usual, where the gold and the time went and everything looted. Shift + right-click deletes it.
- **Bosses**: every boss, chest, herb and ore node, how often, when, and the loot table with your own drop rates.
- **Mobs**: what each mob's corpse is worth, or its pocket if you are a rogue who goes there to pick them.
- **Loot**: every item, from whom, in which runs.

Inside one of the dungeons the panel on screen offers **Start run N**. Nothing is recorded before that, and
the panel warns you if you loot without a run. While recording, **Finish** saves the run, **Restart** puts it
back to zero and **Discard** throws it away. Logging out, a reset, or walking into another of the dungeons
saves it too. A run that just ended can go on for half an hour with **Continue**.

| Command | Does |
| --- | --- |
| `/farm` | opens or closes the window (`/dfs` does the same) |
| `/farm start`, `finish`, `restart`, `discard`, `continue` | the same as the buttons, without asking |
| `/farm hud` | shows or hides the panel |
| `/farm key 40s` | what a Relic Coffer Key costs you; used keys then come off gold per hour |

## How it counts

- **The clock** runs while you are in the dungeon, or dead and running back. It pauses anywhere else.
- **Gold** is coin plus every item at its vendor price, greys included. Auction prices are not used.
- **Boxes** count for the run they were found in, even when opened in town. Sacks out of coffers count as part of the coffer.
- **With breaks** adds the time between runs, up to 45 minutes each and not across another dungeon.
- **Usual** is the average of your last 20 finished runs there (5 minutes or longer).
- **Pockets or kills**: a rogue sees pockets where the recent runs picked more than they looted, and in
  Blackrock Depths before there are any runs. Everyone else sees kills.
- **World buffs** are noted with how long each was on you.
- **The hourly cap** counts any dungeon or raid for an hour from when you leave it, so a slot may open sooner than shown, never later.

## Adding a dungeon

Copy a file in `Dungeons`, fill it in as described at the top of `Data.lua`, and list it in the TOC. Encounter
ids, portraits and pictures come from the client's DungeonEncounter, JournalEncounterCreature and
JournalInstance tables. `beta = true` says in the window that the lists have not been checked against real runs.

## Development

- `tools/art.py` draws the textures in `Art`, which the charts are made of.
- `install.ps1` links this folder into the game.
- `node tools/test/run.js test` runs the tests, `... shots <folder>` draws the window. Needs Playwright from `opulenceguild.com`.
- `node tools/check.js` checks the Lua and the TOC, as CI does on every push.
- `package.ps1` builds `dist\DungeonFarmStats-<version>.zip` for CurseForge.
- `Import.lua` takes over the runs of Dark Iron Ledger, the Blackrock Depths logger this grew out of, if that is enabled too. It stays out of the released zip.
- To release: raise `## Version` in the TOC, describe it in `CHANGELOG.md`, commit, then push a tag such as
  `v1.0.1`. The Release workflow puts the zip on GitHub and on CurseForge (project 1889898).
- Saved per character in `WTF\Account\...\SavedVariables\DungeonFarmStats.lua`; the fields are described at the top of `Record.lua`.
