# Changelog

## Settings file, translations and many fixes

Check this when you update:

- The settings for the two places on the screen had been mixed up: `sm_1vA_leaderboards_hud_x` and `_y` moved the text for the dead player, and `sm_1vA_respawn_hud_x` and `_y` moved the list. Now each does what its name says. Without changes of your own everything stays where it was.
- The chat tag knows fewer color names. The README lists them. For another color write its code, such as `{#FF8000}`.

New:

- The plugin writes its settings to `cfg/sourcemod/1vsall-respawn.cfg`. All old names and defaults are the same.
- `sm_1vA_enabled` turns the plugin on or off.
- `sm_1vA_team` and `sm_1vA_minplayers` say which team comes back and how many players it needs.
- `sm_1vA_bots` lets bots come back too.
- `sm_1vA_respawns` limits how often a player can come back in one round.
- `sm_1vA_announce`, `sm_1vA_leaderboards_size` and `sm_1vA_hud_color` change what players see.
- The texts are in a translations file.

Fixed:

- Loaded in the middle of a round, the plugin starts at once. Who is dead already waits from then on.
- A wait no longer goes on after a map change, when it could bring back somebody else on the next map.
- A round without a winner, or with too few players, no longer counts as the round before.
- Nothing runs between rounds, and the texts go away when the round ends or the plugin is unloaded.
- Who comes back in another way, for example through a different plugin, does not see the countdown any more.
- A `%` in a player's name no longer breaks the list, and a color name in braces in it no longer colors the chat.
- A setting changed during a wait no longer makes the countdown show a wrong time.

Also:

- `morecolors.inc` is not needed any more to compile the plugin.
- The README explains the plugin, how to install it and every setting.
- A live test runs the plugin on a real TF2 server with bots.
- The compiled plugin is in the releases and no longer in the repository.
