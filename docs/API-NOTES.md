# API notes and evidence

The script uses REFramework reflection and input hooks. This note distinguishes documented/reflected API names from behavior that still requires in-game verification.

## RT finisher

- Readiness check: `app.PlayerPuzzleControlDriver.canFinishTargetFromInput()`.
- Input command: `app.hid.PlayerInputCommand.FinishBlowHash`.
- Input phases: `app.PlayerInputDriver.isTrigger(System.UInt32)`, `isDown(System.UInt32)`, and `isRelease(System.UInt32)`. The script injects a one-frame trigger/down followed by release.
- Fallback: after the RT input, if the readiness check remains true for five frames, the script reads `app.PlayerFinishBlowDriver.getWideFinishBlowDamage()` and calls `requestWideFinishBlow(System.Int32)` once with that value. This reflected method is private in the game dump and is not confirmed as equivalent to the standard RT finisher in a live game. The return value is shown in the REFramework UI.

The readiness check and input command are separate concerns: the former gates the action, while the latter simulates the game's RT command. Do not replace these with `app.PlayerDeathblowDriver.tryDeathblow()`, which activates Overdrive instead.

## Auto-Hack

- Captures the live `app.PlayerPuzzleControlDriver` through its update lifecycle.
- Reads the current target from `app.HackingManager.get_LastHackingTarget()`, falling back to `get_DefaultHackingTarget()`.
- Checks the manager's jamming state, the target's `get_CanAutoHacking()` where available, the work unit's `_CanAutoHack` and `get_IsAutoHacking()`, and whether the hacking gauge is empty.
- Starts the game's ability with `app.PlayerPuzzleControlDriver.AutoHackWorkUnit.startAutoHack()`. The engine chooses the currently locked target.

This feature activates Auto-Hack only. It does not navigate or solve an enemy hacking board.

## Automatic landing buffer

- Reads `app.CharacterManager.getPlayerHandle()` and `app.PlayerHandle.get_Position()` while enabled.
- Samples the selected coordinate once per `UpdateBehavior` callback; a sufficiently negative per-frame delta is treated as downward motion.
- Injects `app.hid.PlayerInputCommand.JumpHash` through the same `app.PlayerInputDriver` trigger/down/release input phases used by the game. This corresponds to the player's configured keyboard/controller Jump input (Space / A in the user's setup).
- Holds Jump until the downward position delta slows/stops or the user-configured maximum hold time is reached. It only triggers once per descent until the measured motion slows, to avoid repeatedly tapping Jump while falling.
- The menu exposes a fall-speed threshold in world-units per frame, a maximum hold duration in frames, and the coordinate axis/direction used for the vertical sample. The Jump command is discovered from the game's static input-command fields, preferring the exact `JumpHash` name and refusing ambiguous alternatives.

The script has no verified ground-distance/raycast or landing-contact signal for this game build. The speed threshold is therefore a proxy for descent/approach, not an exact time-to-impact estimate; it can trigger while airborne. The feature is off by default and should be tuned in-game. It uses the game's Jump input rather than changing gravity; a separate community gravity-manipulation script labels its gravity controls "Not Working".

## References

- [REFramework scripting documentation](https://github.com/praydog/reframework-book), including [callbacks](https://github.com/praydog/reframework-book/blob/master/src/api/re.md), [SDK](https://github.com/praydog/reframework-book/blob/master/src/api/sdk.md), and [REManagedObject](https://github.com/praydog/reframework-book/blob/master/src/api/types/REManagedObject.md).
- [PRAGMATA REFramework research: player status flags](https://github.com/vaultic13/neuro-pragmata/blob/main/autorun/pragmata/bindings/player_status.lua).
- [PRAGMATA REFramework research: command input hooks](https://github.com/vaultic13/neuro-pragmata/blob/main/autorun/pragmata/bindings/command_input.lua).
- [PRAGMATA REFramework research: Overdrive and finisher-related methods](https://github.com/vaultic13/neuro-pragmata/blob/main/autorun/pragmata/bindings/overdrive.lua).
- [PRAGMATA gameplay state research: player position](https://github.com/JChan2787/spindl-game-bridge/blob/main/profiles/pragmata/reframework/autorun/spindl_game_bridge/gameplay.lua).
- [PRAGMATA Player Utils: player position and experimental gravity controls](https://github.com/Berdox/Pragmata-Mods/blob/main/player_utils/player_utli.lua).

The game API references above are research pointers, not a guarantee that every method remains available in every game build. The private fallback and the complete script require live-game testing.
