# PRAGMATA Auto Actions

Experimental single-player REFramework Lua script for PRAGMATA.

## Features

- **Auto RT finisher**: watches the game's `canFinishTargetFromInput()` readiness check and injects one `FinishBlow` command. If the game still reports the finisher as ready five frames later, it makes one fallback attempt through `requestWideFinishBlow()`, passing the damage value returned by the game.
- **Auto-Hack**: starts the game's Auto-Hack ability against the currently locked target when the game reports the target and ability are eligible. This does **not** solve the hacking-grid minigame.

Both features are **off by default** and can be enabled separately in REFramework's **Script Generated UI**. Hooks are installed only after the corresponding feature is enabled. The script does not invoke Overdrive.

## Install

1. Install REFramework for PRAGMATA and launch the game once.
2. Copy [`pragmata_auto_actions.lua`](reframework/autorun/pragmata_auto_actions.lua) into the game's `reframework/autorun/` directory.
3. Remove older copies of this script from `autorun` to avoid loading both versions.
4. Open REFramework's **Script Generated UI** menu and enable only the feature you want to test.

## Safety and compatibility

This script is experimental and has **not been tested in a live PRAGMATA session**. The direct wide-finisher fallback uses a private game method; it is called at most once per finisher-ready window, and is attempted only if the normal RT input leaves the game reporting that a finisher is still available.

If the game crashes or an action behaves unexpectedly, disable both checkboxes or remove the script from `autorun`. An REFramework `NullReferenceException` in `app.PlayerHandle.get_Updater` alone does not establish whether the game, REFramework, another mod, or this script caused the crash.

See [API notes and evidence](docs/API-NOTES.md) for the reflected game APIs and their caveats.
