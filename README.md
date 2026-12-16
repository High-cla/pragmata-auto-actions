# PRAGMATA Auto Actions

Experimental single-player REFramework Lua script for PRAGMATA.

## Features

- **Auto RT finisher**: watches the game's `canFinishTargetFromInput()` readiness check and injects one `FinishBlow` command. If the game still reports the finisher as ready five frames later, it makes one fallback attempt through `requestWideFinishBlow()`, passing the damage value returned by the game.
- **Auto-Hack**: starts the game's Auto-Hack ability against the currently locked target when the game reports the target and ability are eligible. This does **not** solve the hacking-grid minigame.
- **Auto landing buffer**: estimates downward motion from consecutive player-position samples. When descent speed crosses a configurable threshold, it briefly holds the game's `Jump` input (Space / controller A) and releases when descent slows or the configured maximum hold duration expires.

All features are **off by default** and can be enabled separately in REFramework's **Script Generated UI**. The landing buffer exposes its fall-speed threshold, maximum hold time, vertical coordinate axis, and downward direction for in-game tuning. Input hooks are installed only after an automation that needs them is enabled. The script does not invoke Overdrive.

## Install

1. Install REFramework for PRAGMATA and launch the game once.
2. Copy [`pragmata_auto_actions.lua`](reframework/autorun/pragmata_auto_actions.lua) into the game's `reframework/autorun/` directory.
3. Remove older copies of this script from `autorun` to avoid loading both versions.
4. Open REFramework's **Script Generated UI** menu and enable only the feature you want to test.

## Safety and compatibility

This script is experimental and has **not been tested in a live PRAGMATA session**. The landing feature uses per-frame vertical displacement as a proxy for descent speed; it does not know the exact ground distance, so tune its threshold and axis in-game. It can activate during a fast airborne descent, not only just above the ground. The direct wide-finisher fallback uses a private game method; it is called at most once per finisher-ready window, and is attempted only if the normal RT input leaves the game reporting that a finisher is still available.

If the game crashes or an action behaves unexpectedly, disable both checkboxes or remove the script from `autorun`. An REFramework `NullReferenceException` in `app.PlayerHandle.get_Updater` alone does not establish whether the game, REFramework, another mod, or this script caused the crash.

See [API notes and evidence](docs/API-NOTES.md) for the reflected game APIs and their caveats.
