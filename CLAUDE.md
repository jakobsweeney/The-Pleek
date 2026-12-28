# CLAUDE.md

## Project overview

The-Pleek is a Roblox game project authored in Luau and synchronized with Roblox
Studio by Rojo. Source is under `src/`; generated/package data is separate from
game source. The project uses strict Luau where practical and has no obvious
automated test suite at present.

Read [README.md](./README.md) and [NETWORK.md](./NETWORK.md) before making
networking or project setup changes.

## Rojo structure

`default.project.json` is the source of truth for DataModel placement:

- `src/client/` -> `ReplicatedStorage.Scene`
- `src/loaders/client/init.client.luau` -> `StarterPlayerScripts.Scene`
- `src/server/` -> `ServerStorage.Scene`
- `src/loaders/server/init.server.luau` -> `ServerScriptService.Scene`
- `src/lib/shared/` -> `ReplicatedStorage.Util`
- `src/config/` -> `ReplicatedStorage.Configs`
- `pkgs/` -> `ReplicatedStorage.Packages`

Keep filesystem paths and runtime locations in sync with this mapping. Do not
add source files that depend on a DataModel location unless the new location is
represented in `default.project.json`.

## Bootstrapping

- The client loader is `src/loaders/client/init.client.luau`.
- The server loader is `src/loaders/server/init.server.luau`.
- Both loaders discover descendant `ModuleScript`s under their Scene folders and
  require them. The client sorts modules by full name; the server does not.
- A module placed under `src/client/` or `src/server/` should be safe to load
  automatically. Put explicit initialization in a module or loader rather than
  assuming import order.
- The server sets `workspace.ServerStarted` after its Scene modules are loaded.
  The client waits for this attribute before starting its bootstrap.
- `src/lib/server/` exists in the project structure but is currently empty.
  Server-only shared code belongs there when it is added and mapped by Rojo.

## Folder guide

### `src/client/`

Client-only gameplay, UI-facing systems, effects, and replication logic.
Subfolders may own a feature; add a barrel `init.luau` when it provides a stable
public API. The sound system demonstrates this pattern:

- `src/client/Sounds/init.luau` -- sound manager implementation
- `src/client/Sounds/Replication.luau` -- network replication adapter
- `src/client/Front/Scale.luau` -- client UI scaling

Use `RunService:IsClient()` or appropriate runtime guards before server-only
work. Never put server authority or DataStore access here.

### `src/server/`

Server-owned systems and the generated BlinkBlox server module. Gameplay code
must validate state and client intent on the server; the client is untrusted.
This folder currently contains `Net.luau` only.

### `src/lib/shared/`

Reusable modules available to both realms:

- `AssetPipeline/` -- prefab/asset lookup and generated asset metadata
- `Debug/` -- structured logging and debug helpers
- `Math/` -- shared math utilities
- `Replicated/` -- shared replicated wrappers such as tweens
- `Runtime/` -- steppers, timers, and raw library operations
- `Maid.luau` -- connection and object cleanup
- `Value.luau` -- observable typed state
- `GetLocalGui.luau`, `NetTypes.luau` -- shared UI/network types and helpers

Shared modules must not access realm-only services or assume client-only/server-
only instances. Use `RunService` to branch behavior when deliberately shared.
Expose a focused return table or API from folder barrel modules.

### `src/config/`

Static configuration and feature/environment state:

- `Constants/` -- project-wide constants
- `FFlags/` -- runtime feature flags and state
- `Sound/` -- channels, presets, and sound manifest

Keep data definitions here instead of embedding repeated values in gameplay
modules. Runtime mutable state belongs in `FFlags/` or a purpose-built state
module, not in config tables.

### `src/router/`

BlinkBlox `.blink` source schemas:

- `init.blink` imports sub-schemas and declares output locations.
- `Sound.blink` owns sound remotes.
- `Tween.blink` owns tween remotes.

## Utility API examples

Require utilities from their runtime paths and keep one role per module.

### Runtime

`ReplicatedStorage.Util.Runtime` exposes `Stepper`, `Timer`, and `RawLib`.

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Util = ReplicatedStorage.Util

local Runtime = require(Util.Runtime)
local Stepper = Runtime.Stepper
local Timer = Runtime.Timer

local timer = Timer.new(5)

local connection = Stepper.Heartbeat("Example", function(dt: number)
	if timer:Expired() then
		return
	end

	print(`Remaining simulation time: {Stepper.GetTime()}`)
end)

task.defer(connection.Disconnect, connection)

Stepper.Delay(2, function()
	print("Delayed by two timescaled seconds")
end)

Stepper.SetLocalTimescale(0.5)
print(Stepper.GetSpeed())
```

`Stepper` does not currently export a getter for the local timescale. Use
`LocalTimescaleChanged` and `SetLocalTimescale` for local timescale behavior.

Use `Stepper.Renderstep` for client visual work and `Stepper.Heartbeat` for
simulation work. Call `Stepper.UpdateHeartbeat(dt)` once from the system that
owns the simulation clock. `Wait` and `Delay` apply the current timescale when
they are called; a timescale change while already waiting does not rescale the
existing wait.

`Timer` uses `Workspace:GetServerTimeNow()` rather than elapsed RenderStepped
time:

```lua
local timer = Timer.new(10)

if timer:Expired() then
	timer:Reset()
end

timer:Reset(3)
timer:Expire()
```

### Observable state and cleanup

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Util = ReplicatedStorage.Util

local Value = require(Util.Value)
local Maid = require(Util.Maid)

local health = Value(100)
local maid = Maid.new()

local cancel = health:onChanged(function(value: number, oldValue: number)
	print(`Health {oldValue} -> {value}`)
end)
maid:Add(cancel)

health:set(75)
print(health:get())

maid:LinkToInstance(workspace)
maid:DoCleaning()
```

`onChanged` immediately invokes its callback with the current value and also
fires future changes. Pass `true` to `Value:set` to force a notification even
when the value is unchanged.

`Maid:Add` accepts connections, threads, instances, tables with `Destroy` or
`Disconnect`, and callable cleanup functions. `DoCleaning` or `Destroy` releases
them; `LinkToInstance` additionally cleans when an instance is destroyed.

### Math

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Mathf = require(ReplicatedStorage.Util.Math).Mathf

local frameAlpha = Mathf.FrameDelta(0.1, 1 / 60)
local smoothed = Mathf.Smooth(0, 1, 8, 1 / 60)
local mapped = Mathf.Map(25, 0, 100, 0, 1)

local choice = Mathf.GetWeighedRandom({
	Common = 80,
	Rare = 20,
})
```

Use `Mathf.Map` for clamped range conversion and `Smooth` for frame-rate-
independent exponential smoothing. Use `FrameDelta` when a multiplier already
describes behavior over 60 FPS.

### Debug and asset helpers

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Util.Debug).Log
local logger = Log:ForContext("Network"):ForContext("Replication")

logger:Verbose("Payload {Payload}", payload)
logger:Debug("Player {Player}", player.Name)
logger:Warn("Missing pawn {Pawn}", pawnName)

local AssetPipeline = require(ReplicatedStorage.Util.AssetPipeline)
local cursor = AssetPipeline.GetAssetFromArgs("images", "UI", "Cursor.png")
local prefab = AssetPipeline.GetPrefabFromPath("Characters/LudoPawn")
local pawnModel = AssetPipeline.GetPawnModel("Pawn")
```

Do not edit `src/lib/shared/AssetPipeline/assets.luau`; regenerate it with
Asphalt after changing files under `assets/`.

`GetLocalGui` returns the local `GameGui` and waits if necessary:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GetLocalGui = require(ReplicatedStorage.Util.GetLocalGui)
local gui = GetLocalGui()
```

Call it only on the client.

### Replicated tweens

`src/lib/shared/Replicated/Tween.luau` creates a real `Tween` on the client and
a networked proxy on the server.

Client behavior:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Tween = require(ReplicatedStorage.Util.Replicated).Tween

local tween = Tween.new(frame, TweenInfo.new(0.25), {
	Position = UDim2.fromScale(0.5, 0.5),
})
tween:Play()
```

On the client, the real Roblox Tween API is exposed, so normal `Pause` and
`Cancel` calls remain available. The proxy API is server-side:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Tween = require(ReplicatedStorage.Util.Replicated).Tween

local tween = Tween.new(frame, TweenInfo.new(1, Enum.EasingStyle.Sine), {
	Transparency = 0,
})

tween:QueuePlay(true)
tween:Pause()
tween:Stop()

-- Optional player targeting:
tween:Play(false, targetPlayer)
```

`QueuePlay` waits behind the latest tween requested for the same instance.
Use `shouldYield = true` only on the server for code that should wait for the
proxy's simulated finish time.

## Sound API examples

The sound manager lives in `src/client/Sounds/init.luau` and is available
through `ReplicatedStorage.Scene.Sounds`. The replication module listens for
BlinkBlox `PlaySound` events and does not need to be called directly.

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundManager = require(ReplicatedStorage.Scene.Sounds)

local click = SoundManager.Play(
	"UI",
	nil,
	true,
	"ui",
	"Click"
)
click:FadeOut(0.25)
click:Destroy(0.5)
```

`Play(channelName, parent, autoPlay, ...pathSegments)` resolves a sound by
descending through `src/config/Sound/SoundManifest.luau`. It applies a matching
preset from `SoundPresets.luau`, and supports diegetic `BasePart` parents.

```lua
local worldSfx = SoundManager.Play(
	"SFX",
	part,
	true,
	"ludo",
	"PawnMove"
)

worldSfx:Destroy()
```

Available public handle methods:

- `Play()` starts the `AudioPlayer`.
- `FadeOut(duration?)` fades the active player out.
- `Destroy(fadeTime?)` stops and destroys immediately, or fades then destroys.

Channel mixing is public:

```lua
SoundManager.SetChannelMix("Music", 0.35)
```

Channel names must follow the nested channel hierarchy in
`src/config/Sound/SoundChannels.luau`.

Sound replication shape:

```lua
Net.Sound.PlaySound.On(function(data)
	local handle = SoundManager.Play(
		data.Channel,
		data.Parent,
		true,
		table.unpack(string.split(data.Asset, "/"))
	)
	handle:Destroy(data.DestroyDelay)
end)
```

Server-side emitters should normally call `Net.Sound.PlaySound.FireAll(...)`
or `Fire(...)` only after the replicated scene and sound path are valid.

## Networking API examples

Generated APIs are based on `src/router/*.blink`. BlinkBlox listeners use
`On`, client/server event send methods use `Fire*`, and listeners run in their
own dispatch context.

Require the generated modules only at runtime:

```lua
-- Client
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Scene.Net)

-- Server
local ServerStorage = game:GetService("ServerStorage")
local Net = require(ServerStorage.Scene.Net)
```

For `From: Server` events, subscribe on the client:

```lua
local disconnect = Net.Tween.RunTween.On(function(data)
	print(data.Instance, data.Info.Time)
end)

disconnect()
```

An `On` result is a disconnect function. Use `SingleSync` only for one listener;
changing schemas to `ManySync` or `ManyAsync` is required when several systems
need to consume the same event.

Fire a server-to-client sound event:

```lua
Net.Sound.PlaySound.FireAll({
	Channel = "UI",
	Parent = nil,
	Asset = "ui/Click",
	DestroyDelay = 1,
})

Net.Sound.PlaySound.Fire(player, {
	Channel = "SFX",
	Parent = part,
	Asset = "ludo/PawnMove",
	DestroyDelay = 2,
})
```

The server also exposes `FireList({ playerA, playerB }, value)` and
`FireExcept(playerToSkip, value)`.

Replicated tween example:

```lua
-- Prefer src/lib/shared/Replicated/Tween.luau instead of calling raw
-- tween events from gameplay code.
Net.Tween.RunTween.FireAll({
	Instance = frame,
	Info = {
		Time = 0.5,
		EasingStyle = "Quad",
		EasingDirection = "Out",
		RepeatCount = 0,
		Reverses = false,
		DelayTime = 0,
	},
	Properties = {
		Position = UDim2.fromScale(0.5, 0.5),
	},
})
```

For client-to-server events, listen on the server and send on the client:

```lua
-- Server
Net.SomeClientEvent.On(function(player: Player, value: number)
	assert(typeof(player) == "Instance")
	print(player.Name, value)
end)

-- Client
Net.SomeClientEvent.Fire(value)
```

Replace `SomeClientEvent` with an event declared `From: Client` in a schema.
Schema names and generated fields are exact; use the declarations and generated
types instead of guessing event names or data shapes.

## Networking rules

BlinkBlox is the networking compiler for this repository.

- Never hand-edit `src/client/Net.luau`, `src/server/Net.luau`, or
  `src/lib/shared/NetTypes.luau`.
- Edit the relevant schema under `src/router/`, then recompile.
- Before changing schema syntax or options, consult BlinkBlox's official
  documentation at `https://xopoiii.github.io/BlinkBlox/llms-full.txt`.
- Check a schema without writing files:

  ```sh
  blinkblox src/router/init --check --json
  ```

- Recompile the generated modules:

  ```sh
  blinkblox src/router/init
  ```

Do not create ad-hoc `RemoteEvent`/`RemoteFunction` instances for new traffic.
Keep server event handlers authoritative and use schema bounds/rate limits for
hostile-client protection.

## Packages and assets

- Third-party Wally packages and vendored package code live under `pkgs/`.
- Prefer packages declared in `wally.toml`; do not hand-edit `_Index/` files.
- `pkgs/` is mapped to `ReplicatedStorage.Packages`.
- Asset source files live under `assets/`, especially `assets/images/`.
- Asphalt generates `src/lib/shared/AssetPipeline/assets.luau`.
- Do not hand-edit generated asset metadata. Run Asphalt after changing inputs:

  ```sh
  asphalt
  ```

Project tool versions are pinned in `aftman.toml` and `rokit.toml`. Run tools
through the pinned environment where available.

## Luau conventions

- Start game modules with `--!strict` unless strict mode is intentionally
  incompatible, as in a few existing generated or low-level modules.
- Use exported types for public module APIs and keep exported fields descriptive.
- Prefer `require(ReplicatedStorage.Util.<Module>)`,
  `require(ReplicatedStorage.Configs.<Module>)`, and
  `require(ReplicatedStorage.Scene.<Module>)` for stable runtime paths.
- Inside shared folders, `require("@self/...")` is acceptable for local barrels
  and sibling modules.
- Prefer `task` APIs (`task.spawn`, `task.defer`, `task.delay`, `task.wait`) over
  legacy `spawn`, `wait`, and `delay` APIs.
- Use `pcall`/`xpcall` at bootstrap and external-operation boundaries. Surface
  failures with the structured `Log` or `warn`, and do not silently swallow
  errors.
- Cleanup connections, threads, and instances explicitly. Use `Maid` or an
  instance destruction hook when lifetimes require cleanup.
- Preserve existing naming: PascalCase for public classes/APIs, `_`-prefixed
  fields for private state, and contextual logger categories.
- Match nearby formatting. Luau files commonly use tabs, but do not reformat
  unrelated code.

## Runtime systems

- Use `src/lib/shared/Runtime/Steppers.luau` for RenderStepped/Heartbeat work that
  should follow the shared timescale.
- Use `src/lib/shared/Runtime/Timer.luau` for timers.
- Use `src/lib/shared/Replicated/Tween.luau` for server-controlled replicated
  tweens instead of constructing independent tween behavior on both realms.
- Use `src/lib/shared/Value.luau` for simple observable state.
- Use `src/lib/shared/Debug/Log.luau` for contextual logging.
- Use `Maid` for owned lifetime cleanup.

## Change workflow

1. Inspect `default.project.json` and place new modules according to its realm
   mapping.
2. Read neighboring modules and reuse existing exports and helpers.
3. Decide whether behavior is shared, client-only, or server-only before adding
   services or requires.
4. Keep schema changes in `src/router/`; regenerate, inspect the diff, and ship
   client/server/type outputs together.
5. Run the smallest relevant validation:
   - Blink: `blinkblox src/router/init --check --json`
   - Rojo build: `rojo build default.project.json -o The-Pleek.rbxlx`
   - Assets: `asphalt`
   - Luau lint: `selene .` if the repository tooling is available
6. Do not claim success until the generated project builds or the relevant
   command reports no errors. Remove only temporary build artifacts you created.
