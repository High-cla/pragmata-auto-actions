# API notes and evidence

The script uses REFramework reflection and a lifecycle hook. This note distinguishes reflected API names from behavior that still requires in-game verification.

## Auto-Hack

- Captures the live `app.PlayerPuzzleControlDriver` through its update lifecycle.
- Reads the current target from `app.HackingManager.get_LastHackingTarget()`, falling back to `get_DefaultHackingTarget()`.
- Checks the manager's jamming state, the target's `get_CanAutoHacking()` where available, the work unit's `_CanAutoHack` and `get_IsAutoHacking()`, and whether the hacking gauge is empty.
- Starts the game's ability with `app.PlayerPuzzleControlDriver.AutoHackWorkUnit.startAutoHack()`. The engine chooses the currently locked target.

After observing an Auto-Hack in progress, the script can re-arm the same target when `get_CanAutoHacking()` is observed false and later true. This is used as a **best-effort proxy** for defense opening then closing, not as a verified defense-state API. The public research bindings identify `get_CanAutoHacking()` as per-puzzle eligibility, not specifically the enemy's defense phase. If it does not change with that phase, the script cannot reliably pause/restart on defense state; the game needs live inspection to identify a dedicated field or method.

This feature activates Auto-Hack only. It does not navigate or solve an enemy hacking board.

## References

- [REFramework scripting documentation](https://github.com/praydog/reframework-book), including [callbacks](https://github.com/praydog/reframework-book/blob/master/src/api/re.md), [SDK](https://github.com/praydog/reframework-book/blob/master/src/api/sdk.md), and [REManagedObject](https://github.com/praydog/reframework-book/blob/master/src/api/types/REManagedObject.md).
- [PRAGMATA REFramework research: hacking and player status](https://github.com/vaultic13/neuro-pragmata).

The game API references above are research pointers, not a guarantee that every method remains available in every game build. The script requires live-game testing.
