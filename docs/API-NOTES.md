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

## References

- [REFramework scripting documentation](https://github.com/praydog/reframework-book), including [callbacks](https://github.com/praydog/reframework-book/blob/master/src/api/re.md), [SDK](https://github.com/praydog/reframework-book/blob/master/src/api/sdk.md), and [REManagedObject](https://github.com/praydog/reframework-book/blob/master/src/api/types/REManagedObject.md).
- [PRAGMATA REFramework research: player status flags](https://github.com/vaultic13/neuro-pragmata/blob/main/autorun/pragmata/bindings/player_status.lua).
- [PRAGMATA REFramework research: command input hooks](https://github.com/vaultic13/neuro-pragmata/blob/main/autorun/pragmata/bindings/command_input.lua).
- [PRAGMATA REFramework research: Overdrive and finisher-related methods](https://github.com/vaultic13/neuro-pragmata/blob/main/autorun/pragmata/bindings/overdrive.lua).

The game API references above are research pointers, not a guarantee that every method remains available in every game build. The private fallback and the complete script require live-game testing.
