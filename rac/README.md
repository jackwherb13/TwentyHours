# 20 Hours — Dan AI Pack (RAC / GMU)

Drop-in Luau scripts for **Dan** in Gabe’s Roblox game *20 hours*.

Dan patrols the second floor and carries caught players to the Echo Bike. The RAC Rojo project overlays the existing Team Create map. Its build alone does not include the full building or the Studio-owned NPCs. The server disables legacy intern scripts retained by Studio.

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
    └── DanAI                    -- Script  ← Server/DanAI.server.lua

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
| `Client/ClientEffects.client.lua` | **LocalScript** named `ClientEffects` | `StarterPlayer.StarterPlayerScripts.20HoursDan` |

Strip the `.server.lua` / `.client.lua` suffixes when naming in Studio — those suffixes are only for disk clarity. Paste the **file contents** into the Script/ModuleScript/LocalScript source.

---

## Config knobs (edit `Config` ModuleScript)

| Key | Default | Meaning |
|-----|---------|---------|
| `HuntPlayerName` | `"David Hill"` | DisplayName or Username to hunt |
| `HuntAttributeName` | `"IsHuntTarget"` | Or set `Player:SetAttribute("IsHuntTarget", true)` |
| `HuntTagName` | `"HuntTarget"` | Or CollectionService tag on Player/Character |
| `CatchRadius` | `4.5` | Proximity catch threshold |
| `EscortArriveDistance` | `8` | “Close to Dan” for camera beat |
| `BikeRideSeconds` | `4` | Ride length before blackout |
| `BlackoutDuration` | `3.5` | Fade-to-black length |
| `DetectRadius` | `80` | Dan starts chase within this range |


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


ClientEffects (client)
    → FocusDanHands: tween CurrentCamera to OutstretchedHands / UpperTorso
    → StartBlackout: fullscreen black fade
    → SetControlsEnabled: PlayerModule Enable/Disable + WalkSpeed 0 fallback
```

---

## Studio setup checklist

1. Build Floor 2 `PatrolWaypoints` Parts (unanchored? **No — keep waypoint Parts Anchored**).
2. Place `Dan` Model with Humanoid; add Attachment `OutstretchedHands` on hands/upper torso for the camera beat.
3. Place `EchoBike` with a `VehicleSeat` or `Seat`.
4. Paste all ModuleScripts / Scripts / LocalScript as in the table above.
5. Set `Config.HuntPlayerName` (or tag yourself with Attribute `IsHuntTarget = true` for solo testing).

---

## Testing tips

- Solo: `player:SetAttribute("IsHuntTarget", true)` from the command bar, or temporarily set `HuntPlayerName` to your Username.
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

- `EndEscortFocus` — clear camera after escort beat

See also `Remotes/NOTES.md`.
