# 20 Hour Weeks • RAC integration

The RAC project overlays the Studio-owned building and actors. Its Rojo output is incomplete on its own. No Roblox publish or shared place change was made.

## Player-facing changes

- Jay keeps his stride while leaning through doors and reaching. His pursuit ends after he searches the last visible spot for up to 3.5 seconds. Dan selects an eligible player on his floor and yields to other captures.
- Intern spawning, appearances and tour entries are retired. The bootstrap disables known legacy scripts retained in Team Create.
- Sam counts the team's five items. Turn-ins exchange rewards in place even with both slots occupied. Either player can open the upstairs trial. Gear held by a departing or eliminated teammate can be collected from Sam. The fourth delivery can trigger a hush and a pair of shoe squeaks if Jay is far away.
- Ambient sound fades back as danger approaches. Jay's capture uses one spatial scream. Hallway Guy uses a quiet hinge creak until the intended voice recording is supplied.
- The exit supports rotated slabs and retry after an error. The ending interrupts captures and spectating. Hardcore elimination cleanup leaves the plaza cast intact.

## Reproducible offline checks

Run from the repository root. All four Lune suites and the RAC build passed. The NPC test compiled 198 Lua files. Selene reported 0 errors, 0 parse errors and 310 warnings, mostly unused variables, globals and shadowing.

```powershell
rojo build rac/default.project.json -o TwentyHours-RAC-overlay.rbxl
lune run rac/tests/npc-motion.luau
lune run rac/tests/animator.luau
lune run rac/tests/escape-run.luau
lune run rac/tests/trial.luau
selene rac/src rac/Config rac/Client rac/Server
pwsh -File tools/verify.ps1
```

The escape suite uses simulated engine objects for the inventory, Sam, player events and ending hook. Lobby and death logic are exercised separately. The trial suite runs the resolution callback with a virtual clock. Neither reproduces a networked game.

The repository-wide verifier failed in the same six categories on clean c9273c5 and the integration. These were StyLua, blueprint geometry, blueprint schema, prop geometry, material template and Luau LSP analysis. Root Selene, Rojo, build and props tests passed. The root verifier covers the separate top-level project.

## Studio status and remaining playtest

Studio MCP had no connected Team Create session. The agent launched and closed local Studio test sessions despite the repository prohibition on launching Studio or using copies. The local console reported 15 rig motors, 121 sampled poses, clear/wall/glass sight checks and both orientations of the door cut passing. An archived collision sample split one slab and disabled two leaves. These results precede the final client animator and ending changes and do not verify the live map. No screenshots were taken.

In a managed playtest, check the complete flyover and bios, the blackout, the gym doorway from both directions, pursuit through two blind turns and audio on headphones. Split the five items between players and have the other teammate turn the key. Test one wrong cigar in Survival, then the real one with full hands. In Hardcore, escape while a partner is on the bike or spectating. Both characters should stay on the plaza for at least 20 seconds with no death card or camera override. Check actual sound permissions, foot sliding, frame pacing and scene transitions.

## Actual Team Create playtest, December 26

Connected Rojo to the "20 Hour Weeks" place (100200567955206). Verified the merged modules and Gabe's existing map and actors in Edit mode. In a solo Survival Studio session, the menu, intro, blackout and gameplay release completed. Used controlled inventory and position checkpoints to exercise all five real Sam prompts, the brass key, cigar gate, narration and successful choice, the cigar reward, keycard exchange, front door and finale. The victory screen appeared and the player was healthy on the plaza. The camera was stuck on a stale humanoid; repaired the camera binding and retested the final sequence. The camera returned to the living character, recovered when assigned the wrong subject, and the second dance selection worked. Sprint controls were hidden during the finale. Studio records remain local to the playtest. The expensive doorway diagnostic now skips production and ignores sky holding-pad player positions.

Remaining validation: natural navigation and puzzle collection without checkpoints, a networked duo run, client audio listening, and an asset permission failure on Workspace.DianeWilliams.default (EditableMesh). No screenshots saved. The Studio sync is connected and the session has returned to Edit mode. No Roblox publish was performed.
