# 1 vs All Respawn

A second life for Team Fortress 2 modes where everyone fights one boss, such as Deathrun, VS Saxton Hale and Freak Fortress, from [titan.tf](https://titan.tf). Who dies comes back after a while, as often as you allow. The more players there are, the longer the wait.

It works on servers with players and bots, and also when it is loaded in the middle of a round.

## How it works

- The plugin works in rounds of TF2's Arena mode, which these boss modes use. In other modes it does nothing.
- When the fight begins, it counts the living players on the RED team. Everybody on that team who dies in this round waits 20 seconds, plus 15 seconds for each of those players. The chat says how long that is.
- A dead player sees the countdown in the middle of the screen. Everyone sees a list of who comes back next, in the top left corner.
- At the end of the wait the player must be dead and on the team. Somebody who went to the spectators or to the other team does not come back.
- With only one player on the team at the start, nobody comes back in that round. The round also ends as always when the whole team is dead at the same time.
- A Spy's Dead Ringer does not count as a death.

## Install

You need a TF2 dedicated server with [SourceMod](https://www.sourcemod.net/) 1.12 or newer. Nothing else is needed.

1. Download `1-vs-all-respawn.zip` from the [latest release](../../releases/latest).
2. Unzip it into the server's `tf/` folder. It adds `addons/sourcemod/plugins/respawn.smx` and `addons/sourcemod/translations/1vsall-respawn.phrases.txt`.
3. Change the map, restart the server or type `sm plugins load respawn` in the server console.

To update, replace both files. Your settings stay.

## Settings

The first start writes these to `cfg/sourcemod/1vsall-respawn.cfg`.

| Setting | Default | What it does |
| --- | --- | --- |
| `sm_1vA_enabled` | `1` | 1: dead players come back. 0: the plugin does nothing. |
| `sm_1vA_team` | `2` | The team that comes back. 2: RED, 3: BLU. |
| `sm_1vA_minplayers` | `2` | Players that team needs at the start of a round. With fewer, nobody comes back in that round. |
| `sm_1vA_bots` | `0` | 1: bots come back too. 0: only real players. Bots on the team make the wait longer either way. |
| `sm_1vA_respawntime` | `20` | Seconds every dead player waits. |
| `sm_1vA_respawnperplayertime` | `15` | Extra seconds for each player the team had at the start of the round. |
| `sm_1vA_respawns` | `0` | How often a player can come back in one round. 0: no limit. |
| `sm_1vA_introtime` | `10` | For this many seconds a dead player sees the whole wait, before the countdown shows. |
| `sm_1vA_preparetime` | `10` | For the last seconds of the wait the text says to prepare. |
| `sm_1vA_announce` | `1` | 1: the chat says how long the wait is and who came back. 0: it does not. |
| `sm_1vA_tag` | `{grey}[VSH]{white}` | Text in front of every chat line. See [below](#colors-of-the-tag). |
| `sm_1vA_leaderboards` | `1` | 1: everyone sees the list of who comes back next. 0: no list. |
| `sm_1vA_leaderboards_size` | `3` | Names in that list, from 1 to 5. |
| `sm_1vA_leaderboards_hud_x` | `0.01` | Where the list is, from 0.0 (left) to 1.0 (right). -1.0: in the middle. |
| `sm_1vA_leaderboards_hud_y` | `0.01` | Where the list is, from 0.0 (top) to 1.0 (bottom). -1.0: in the middle. |
| `sm_1vA_respawn_hud_x` | `-1.0` | Where the text for a dead player is, from left to right. |
| `sm_1vA_respawn_hud_y` | `-1.0` | Where the text for a dead player is, from top to bottom. |
| `sm_1vA_hud_color` | `255 255 255` | Color of both: red, green and blue, from 0 to 255. |

A change in the server console works at once. Who waits already keeps the wait he has.

With the default settings and 10 players on the team, the wait is 20 + 10 × 15 = 170 seconds.

### Colors of the tag

`{#FF8000}` is any color, as red, green and blue in hexadecimal. `{default}` is the color of the chat. These names work too: `white`, `grey`, `gray`, `silver`, `black`, `red`, `blue`, `green`, `lime`, `yellow`, `gold`, `orange`, `pink`, `purple`, `violet`, `thistle`, `cyan`, and those of item qualities: `normal`, `unique`, `vintage`, `genuine`, `strange`, `unusual`, `haunted` and `collectors`.

The last color is the color of the line itself.

## Commands

There are none.

## Other languages

All texts for players are in `1vsall-respawn.phrases.txt`, in English. To add a language, add a line with its code next to each `"en"` line.

## Build it yourself

Compile `scripting/respawn.sp` with `spcomp` from SourceMod 1.12. Every push to `master` is built by GitHub Actions and published as a release. The workflow `Live test` runs the plugin on a real TF2 server with bots, see [`tools/live-test.sh`](tools/live-test.sh).

## Credits

- **1 vs All Respawn** by myst for [titan.tf](https://titan.tf).
- The names of the colors and their values come from More Colors by Dr. McKay.
- Team Fortress 2 belongs to Valve.
