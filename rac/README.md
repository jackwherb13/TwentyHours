# 20 Hours — Dan AI Pack (RAC / GMU)

Drop-in Luau scripts for **Dan** in Gabe’s Roblox game *20 hours*.

Dan patrols the **second floor**, hunts **David Hill** (configurable), spawns **interns** every 25s, and sends caught players to the **Echo Bike** → blackout. Interns chase for 10s, despawn unless they catch and escort the player back to Dan (camera focuses on outstretched hands).

---

## Exact Studio hierarchy

Create / rename these instances to match `Config` (or change Config to match your names).

```
Workspace
├── Dan                          -- Model (R15 preferred): Humanoid, HumanoidRootPart, UpperTorso
│   └── UpperTorso
│       └── OutstretchedHands    -- Attachment (optional but recommended for camera look-at)
├── PatrolWaypoints              -- Folder of Parts on Floor 2 (name WP01, WP02, …)
│   ├── WP01
│   ├── WP02
│   └── …
└── EchoBike                     -- Model with VehicleSeat or Seat (player teleported / sat here)

ReplicatedStorage
├── InternTemplate               -- Model to clone (Humanoid + HumanoidRootPart); can be Anchored in storage
└── 20HoursDan                   -- Folder (RemotesBootstrap also creates this)
    ├── Config                   -- ModuleScript  ← paste Config/Config.lua
    ├── HuntTarget               -- ModuleScript  ← paste Config/HuntTarget.lua
    ├── PathUtil                 -- ModuleScript  ← paste Config/PathUtil.lua
    ├── EscortArriveNearDan      -- BindableEvent (auto-created by RemotesBootstrap)
    ├── EndEscortFocus           -- BindableEvent (auto-created)
    └── Remotes                  -- Folder (auto-created)
        ├── FocusDanHands        -- RemoteEvent
        ├── EndFocusDanHands
        ├── StartBlackout
        └── SetControlsEnabled

ServerScriptService
└── 20HoursDan                   -- Folder
    ├── RemotesBootstrap         -- Script  ← Server/RemotesBootstrap.server.lua  (run first)
    ├── DanAI                    -- Script  ← Server/DanAI.server.lua
    └── InternSystem             -- Script  ← Server/InternSystem.server.lua

StarterPlayer
└── StarterPlayerScripts
    └── 20HoursDan               -- Folder
        └── ClientEffects        -- LocalScript  ← Client/ClientEffects.client.lua
```

---

## Where to paste each file

| Disk path | Studio type | Studio location |
|-----------|-------------|-----------------|
| `Config/Config.lua` | **ModuleScript** named `Config` | `ReplicatedStorage.20HoursDan` |
| `Config/HuntTarget.lua` | **ModuleScript** named `HuntTarget` | `ReplicatedStorage.20HoursDan` |
| `Config/PathUtil.lua` | **ModuleScript** named `PathUtil` | `ReplicatedStorage.20HoursDan` |
| `Server/RemotesBootstrap.server.lua` | **Script** named `RemotesBootstrap` | `ServerScriptService.20HoursDan` |
| `Server/DanAI.server.lua` | **Script** named `DanAI` | `ServerScriptService.20HoursDan` |
| `Server/InternSystem.server.lua` | **Script** named `InternSystem` | `ServerScriptService.20HoursDan` |
| `Client/ClientEffects.client.lua` | **LocalScript** named `ClientEffects` | `StarterPlayer.StarterPlayerScripts.20HoursDan` |

Strip the `.server.lua` / `.client.lua` suffixes when naming in Studio — those suffixes are only for disk clarity. Paste the **file contents** into the Script/ModuleScript/LocalScript source.

---

## Config knobs (edit `Config` ModuleScript)

| Key | Default | Meaning |
|-----|---------|---------|
| `HuntPlayerName` | `"David Hill"` | DisplayName or Username to hunt |
| `HuntAttributeName` | `"IsHuntTarget"` | Or set `Player:SetAttribute("IsHuntTarget", true)` |
| `HuntTagName` | `"HuntTarget"` | Or CollectionService tag on Player/Character |
| `InternSpawnInterval` | `25` | Seconds between intern spawns |
| `InternChaseSeconds` | `10` | Chase then despawn if no catch |
| `CatchRadius` | `4.5` | Proximity catch threshold |
| `EscortArriveDistance` | `8` | “Close to Dan” for camera beat |
| `BikeRideSeconds` | `4` | Ride length before blackout |
| `BlackoutDuration` | `3.5` | Fade-to-black length |
| `DetectRadius` | `80` | Dan starts chase within this range |
| `MaxInternsAlive` | `4` | Spawn cap |

Also rename under `Config.Workspace`: `DanModel`, `InternTemplate`, `PatrolWaypointsFolder`, `EchoBike`, `OutstretchedHandsAttachment`.

---

## How the systems connect

```
RemotesBootstrap
    → creates ReplicatedStorage.20HoursDan + Remotes + Bindables

DanAI (server)
    → patrols PatrolWaypoints (PathfindingService + Humanoid:MoveTo)
    → detects HuntTarget (name / attribute / tag)
    → on Dan catch: teleport to EchoBike → seat → wait BikeRideSeconds
         → StartBlackout:FireClient → client fades ScreenGui
    → listens EscortArriveNearDan → FocusDanHands:FireClient

InternSystem (server)
    → every InternSpawnInterval: clone InternTemplate near Dan
    → chase HuntTarget for InternChaseSeconds (pathfind)
    → timeout → Destroy unless HasCaughtPlayer
    → on catch: disable controls, CFrame-follow/weld, path to Dan
    → within EscortArriveDistance → EscortArriveNearDan:Fire(player)
    → after hands beat → EndEscortFocus → destroy intern

ClientEffects (client)
    → FocusDanHands: tween CurrentCamera to OutstretchedHands / UpperTorso
    → StartBlackout: fullscreen black fade
    → SetControlsEnabled: PlayerModule Enable/Disable + WalkSpeed 0 fallback
```

---

## Studio setup checklist

1. Build Floor 2 `PatrolWaypoints` Parts (unanchored? **No — keep waypoint Parts Anchored**).
2. Place `Dan` Model with Humanoid; add Attachment `OutstretchedHands` on hands/upper torso for the camera beat.
3. Build `InternTemplate` (simple R15/R6 NPC). Store in **ReplicatedStorage**. Anchor parts in the template if you like — InternSystem unanchors clones.
4. Place `EchoBike` with a `VehicleSeat` or `Seat`.
5. Paste all ModuleScripts / Scripts / LocalScript as in the table above.
6. Set `Config.HuntPlayerName` (or tag yourself with Attribute `IsHuntTarget = true` for solo testing).
7. Press Play (server + client). Watch Output for `[DanAI]` / `[Interns]` / `[20HoursDan]` prints.

---

## Testing tips

- Solo: `player:SetAttribute("IsHuntTarget", true)` from the command bar, or temporarily set `HuntPlayerName` to your Username.
- Temporarily set `InternSpawnInterval = 5` and `InternChaseSeconds = 8` while iterating.
- If pathfinding fails indoors, add PathfindingModifiers or simplify floor collision; scripts fall back to straight `MoveTo` when ComputeAsync fails.
- Camera: without `OutstretchedHands` Attachment, client looks at RightHand → UpperTorso → HRP.

---

## Remotes notes

You do **not** need to create RemoteEvents by hand. `RemotesBootstrap` creates:

- `FocusDanHands` — server → client (Dan model, tween seconds, FOV)
- `EndFocusDanHands` — restore camera
- `StartBlackout` — (duration) fade
- `SetControlsEnabled` — (bool)

Server-only Bindables on `20HoursDan`:

- `EscortArriveNearDan` — InternSystem → DanAI → FocusDanHands
- `EndEscortFocus` — clear camera after escort beat

See also `Remotes/NOTES.md`.
