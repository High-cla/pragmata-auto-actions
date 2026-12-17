# PRAGMATA Auto Actions

Experimental single-player REFramework Lua script for PRAGMATA.

## Features

- **Auto-Hack**: starts the game's Auto-Hack ability against the currently locked target when the game reports the target and ability are eligible. This does **not** solve the hacking-grid minigame.

Auto-Hack is **off by default** and can be enabled in REFramework's **Script Generated UI**. After a successful activation, the script waits for the target's `get_CanAutoHacking()` eligibility to become false and then true before trying that same target again. This is only a proxy for the enemy's defense opening/closing; the game API's defense-state meaning has not been confirmed. It only activates the game's Auto-Hack ability; it does not automate the hacking minigame or invoke Overdrive.

## Install

1. Install REFramework for PRAGMATA and launch the game once.
2. Copy [`pragmata_auto_actions.lua`](reframework/autorun/pragmata_auto_actions.lua) into the game's `reframework/autorun/` directory.
3. Remove older copies of this script from `autorun` to avoid loading both versions.
4. Open REFramework's **Script Generated UI** menu and enable **Auto-Hack locked target**.

## Safety and compatibility

This script is experimental and has **not been tested in a live PRAGMATA session**.

If the game crashes or Auto-Hack behaves unexpectedly, disable it or remove the script from `autorun`. An REFramework `NullReferenceException` in `app.PlayerHandle.get_Updater` alone does not establish whether the game, REFramework, another mod, or this script caused the crash.

See [API notes and evidence](docs/API-NOTES.md) for the reflected game APIs and their caveats.
