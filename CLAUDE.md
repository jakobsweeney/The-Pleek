# CLAUDE.md

## Project overview

The-Pleek is a Roblox game project authored in Luau and synchronized with Roblox
Studio by Rojo. Source is under `src/`; generated/package data is separate from
game source. The project uses strict Luau where practical and has no obvious
automated test suite at present.

Read [README.md](./README.md) and [NETWORK.md](./NETWORK.md) before making
networking or project setup changes. Read [OPTIMIZATION.md](./OPTIMIZATION.md)
before changing hot paths, low-level runtime code, table-heavy code, or `RawLib`
usage. Read [SCRIPT_STYLE.md](./SCRIPT_STYLE.md) for script styling rules.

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
- `src/lib/server/` is currently empty (a `.gitkeep` holds its place) and is mapped
  by `default.project.json` to `ServerStorage.Util`. Server-only shared code
  belongs there when it is added.

## Folder guide

### `src/client/`

Client-only gameplay, UI-facing systems, effects, and replication logic.
Subfolders may own a feature; add a barrel `init.luau` when it provides a stable
public API. The sound system demonstrates this pattern:

- `src/client/Sounds/init.luau` -- sound manager implementation
- `src/client/Sounds/Replication.luau` -- network replication adapter
- `src/client/Core/MoveInput.luau` -- which way the player wants to walk
- `src/client/Core/Keybind.luau` -- named action input routing and holds
- `src/client/Core/Character/Character.luau` -- local character lifecycle tracker
- `src/client/Front/Scale.luau` -- client UI scaling
- `src/client/Front/TouchButtons.luau` -- touch buttons generated from `Configs.Actions`

Use `RunService:IsClient()` or appropriate runtime guards before server-only
work. Never put server authority or DataStore access here.

#### Client folder organization

Divide `src/client/` by responsibility, not by implementation size. The folder
name should describe what the code owns, and a folder should have one primary
purpose.

- `Front/` -- visible player-facing UI and presentation: GUI controllers,
  settings, menus, screens, HUD modules, UI scaling, input-to-UI adapters, and
  visual state. Code in this folder may listen to player input and maintain UI
  state, but it must not become the authority for gameplay decisions.
- `Core/` -- invisible client runtime/backend code: client state management,
  prediction, input routing, local replication, camera orchestration,
  session/client lifecycle, caches, and coordination between visible features.
- `Sounds/` -- audio behavior and sound replication.
- Feature folders may be used when a gameplay feature is large enough to have
  several modules, for example `Inventory/`, `Character/`, or `Lobby/`. Split a
  feature by role when it has meaningful internal structure.

`Core/` is for code players do not directly see; `Front/` is for code players
see or interact with. They are not replacement names for arbitrary folders:
create a domain folder when the code is owned by a feature, and use `Core/` or
`Front/` only when the responsibility matches those categories.

Use this split inside client feature folders:

```text
src/client/
├── Core/
│   ├── Input.luau
│   ├── LocalState.luau
│   └── Replication.luau
├── Front/
│   ├── Scale.luau
│   ├── Settings/
│   │   ├── init.luau
│   │   └── VolumeScreen.luau
│   └── Screens/
│       ├── MainMenu.luau
│       └── PauseMenu.luau
└── Sounds/
    ├── init.luau
    └── Replication.luau
```

In a feature folder:

- `init.luau` may expose the public manager/API and initialize owned modules.
- `Controller.luau` or `Core.luau` may coordinate invisible client behavior.
- `View.luau` or `Front/` may own visible presentation.
- Use a descriptive module name instead of a generic `Manager.luau` when the
  system is local to one feature.
- Do not create empty folders, placeholder modules, or parallel
  `Front2`/`Core2` folders. Evolve the existing structure or rename through one
  focused change.

Client modules must obey these ownership boundaries:

- UI modules may read client state and call public client controllers.
- UI modules must not perform server authority, DataStore operations, or direct
  gameplay mutation that belongs on the server.
- Core modules may coordinate network callbacks and local state.
- Core modules must not own GUI tree mutation or screen presentation.
- Replication modules translate network events into module calls and cache/state
  updates; they should not contain the feature's complete gameplay logic.
- Sound and visual effects are client presentation, while their cause and
  authoritative state should come from the server or a documented client state
  model.

### `src/server/`

Server-owned systems and the generated BlinkBlox server module. Gameplay code
must validate state and client intent on the server; the client is untrusted.
It contains the generated `Net.luau`, `Round/`, `Pleek/`, `Doors/` and `Bodies/`.

#### Server folder organization

Organize `src/server/` by server responsibility:

- `Core/` -- server lifecycle, session coordination, player joining/leaving,
  shared server state, replication setup, and high-level bootstrapping.
- `Systems/` -- reusable server subsystems such as matchmaking, persistence,
  inventory, combat, teams, or DataStore services.
- Feature folders such as `Lobby/`, `Combat/`, or `Progression/` -- authoritative
  implementation owned by one gameplay feature.
- `Net.luau` -- generated networking output only; never add handwritten server
  gameplay logic to this file.

Proposed server layout:

```text
src/server/
├── Net.luau
├── Core/
│   ├── init.luau
│   └── PlayerLifecycle.luau
├── Systems/
│   ├── Persistence.luau
│   └── Matchmaking.luau
└── Lobby/
    ├── init.luau
    └── LobbyState.luau
```

Server modules should validate all client input, enforce ownership and
permissions, decide authoritative outcomes, and then replicate state or effects.
Player-specific and shared state should be separated when one can leak or
misrepresent another player's information.

#### Choosing a location

Before creating a folder, use this decision table:

| Code behavior | Put it in |
| --- | --- |
| GUI, screens, settings, HUD, presentation | `src/client/Front/` |
| Invisible client state, prediction, input routing | `src/client/Core/` |
| Client-only feature implementation | `src/client/<Feature>/` |
| Authoritative gameplay, validation, persistence | `src/server/` |
| Shared pure logic used by client and server | `src/lib/shared/` |
| Static values, feature flags, data | `src/config/` |
| Network declarations | `src/router/` |
| Third-party/vendored package | `pkgs/` |

The server-authoritative row in the table is intentionally
`src/server/`, not `src/client/` even though a similar local feature may exist
on the client.

#### Creating a new folder

1. Define the folder's owner and one-sentence responsibility.
2. Decide whether it is client-only, server-only, or shared.
3. Use domain names (`Inventory`, `Lobby`, `Combat`) instead of generic names
   (`Stuff`, `Utils`, `Misc`).
4. Add the folder under the matching realm:
   - visible client work: `src/client/Front/<Feature>/`
   - invisible client work: `src/client/Core/` or `src/client/<Feature>/`
   - server work: `src/server/<Feature>/` or `src/server/Systems/`
   - shared work: `src/lib/shared/<Area>/`
5. Add an `init.luau` only when the folder needs a public API or explicit
   initialization.
6. Keep a module with multiple unrelated responsibilities out of the folder;
   split it by behavior.
7. Add or verify the Rojo mapping. In this project, recursive source folders
   are already placed by `default.project.json`, but nested runtime names and
   require paths must match the file layout.
8. Add require statements in loaders or public barrels where automatic bootstrap
   is not enough. Remember that loaders recursively require every
   `ModuleScript` under their Scene folder.

Avoid files whose only purpose is re-exporting many unrelated modules. A barrel
should expose a coherent subsystem, not act as a global import registry.

### `src/lib/shared/`

Reusable modules available to both realms:

- `AssetPipeline/` -- prefab/asset lookup and generated asset metadata
- `Debug/` -- structured logging and debug helpers
- `Math/` -- shared math utilities
- `Replicated/` -- shared replicated wrappers such as tweens
- `Runtime/` -- steppers, timers, and raw library operations
- `GrabTarget.luau` -- which survivor a Pleek would pick up right now
- `DoorKit.luau` -- how a door and its buttons belong together, and how far it is open
- `Upright.luau` -- where a character stands after lying or tumbling
- `ThrowSwing.luau` -- where a survivor is during the wind-up and the throw
- `Maid.luau` -- connection and object cleanup
- `Value.luau` -- observable typed state
- `Types.luau` -- shared exported types for packages and content rigs
- `GetLocalGui.luau`, `NetTypes.luau` -- shared UI/network types and helpers

Shared modules must not access realm-only services or assume client-only/server-
only instances. Use `RunService` to branch behavior when deliberately shared.
Expose a focused return table or API from folder barrel modules.

### `src/config/`

Static configuration and feature/environment state:

- `Constants/` -- project-wide constants
- `FFlags/` -- runtime feature flags and state
- `Sound/` -- channels, presets, and sound manifest
- `Actions.luau` -- named input actions and optional touch button definitions

Keep data definitions here instead of embedding repeated values in gameplay
modules. Runtime mutable state belongs in `FFlags/` or a purpose-built state
module, not in config tables.

### `src/router/`

BlinkBlox `.blink` source schemas:

- `init.blink` imports sub-schemas and declares output locations.
- `Pleek.blink` owns the Pleek's input remotes.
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

## Action, keybind, and touch API examples

### Actions config

`src/config/Actions.luau` defines the named actions accepted by `Keybind` and
optional touch buttons rendered by `TouchButtons`. Each action supports
`Keyboard` (`KeyCode | UserInputType` list), `Gamepad` (`KeyCode` list), and
`Touch` (`Text`, `Position`, `Size`). When adding an action, also extend the
exported `ActionName` union and export any needed types.

```lua
local Actions = require(ReplicatedStorage.Configs.Actions)

local interact = Actions.Interact
local touch = interact.Touch -- { Text, Position, Size } or nil
```

### Keybind

`src/client/Core/Keybind.luau` routes keyboard/gamepad input to actions from
`Configs.Actions` and tracks held inputs per source. `Bind` returns an unbind
function; `Start` runs when the first source for the action goes down and
`Stop` when the last one is released.

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Keybind = require(ReplicatedStorage.Scene.Core.Keybind)

local unbind = Keybind.Bind("Sprint", {
	Start = function()
		print("sprint on")
	end,
	Stop = function()
		print("sprint off")
	end,
})

unbind()
```

Handlers are invoked with `task.spawn`. Unbinding an active listener calls its
`Stop` handler. `Bind` asserts that the action exists in `Configs.Actions`.

For custom input sources, such as on-screen controls, call the public
`Press(action, source)` and `Release(source)` APIs. The same `source` key must
be passed to both. Keyboard/gamepad listeners ignore `gameProcessed` input and
release all held sources when window focus or the game menu opens.

```lua
Keybind.Press("Interact", inputObject)
Keybind.Release(inputObject)
```

### TouchButtons

`src/client/Front/TouchButtons.luau` is auto-loaded by the client loader. It
creates a `TouchButtons` ScreenGui in `PlayerGui`, adds a `TextButton` for every
action that has a `Touch` config, and calls `Keybind.Press(name, input)` on
touch `Begin`. The screen is enabled only while
`UserInputService.PreferredInput == Enum.PreferredInput.Touch`; it returns no
public API.

### Character

`src/client/Core/Character/Character.luau` tracks the local player's current
character. A character is only exposed after its `Humanoid`,
`HumanoidRootPart`, and `Head` exist; loading times out after 30 seconds with a
warning.

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Character = require(ReplicatedStorage.Scene.Core.Character.Character)

local unbind = Character.BindToCharacter(function(
	character,
	humanoid,
	humanoidRootPart,
	head
)
	print(`Loaded {character.Name}`)
end)

local current = Character.GetCharacter() -- returns nil if not loaded
local loaded = Character.GetCharacter(true) -- yields until a character loads

unbind()
```

`BindToCharacter` validates that the callback is a function, runs immediately
for an already-loaded character, and returns an unbind function that is safe to
call more than once. Callbacks run asynchronously. The module connects to the
local player's `CharacterAdded` and `CharacterRemoving` events itself.

### Shared types

`src/lib/shared/Types.luau` exports type aliases backed by the Wally packages
and the content rig (`ReplicatedStorage.Content.Prefabs.Other.Rig`). The module
returns a sentinel value, so use it for type annotations only and do not read
runtime fields from it. Requiring it assumes `ReplicatedStorage.Content` and the
rig prefab exist at runtime.

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Types = require(ReplicatedStorage.Util.Types)

local function SetupCharacter(
	character: Types.RobloxCharacter,
	humanoid: Types.RobloxHumanoid
)
	local _promise: Types.Promise
	local _signal: Types.Signal
end
```

## Sound API examples

The sound manager lives in `src/client/Sounds/init.luau` and is available
through `ReplicatedStorage.Scene.Sounds`. The replication module in
`src/client/Sounds/Replication.luau` listens for BlinkBlox `PlaySound` events
and does not need to be called directly.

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
click:DestroyAfter(1)
```

### Channels and audio graph

On load, the manager builds one `AudioFader` and `AudioListener` per channel in
`src/config/Sound/SoundChannels.luau`, parented under `SoundService` and
`Workspace.CurrentCamera`, and wired through an `AudioDeviceOutput` tree. Every
channel name in that hierarchy is addressable directly (`NonDiegetic`, `Music`,
`UI`, `Diegetic`, `World`, `Ambience`, `SFX`).

Channel mixing is public and multiplies the channel's configured base volume:

```lua
SoundManager.SetChannelMix("Music", 0.35)
```

`SetChannelMix` asserts on unknown channel names. Each `SoundChannel` also has
`SetVolume(volume)` and `SetMix(mix)` methods, though channel objects are not
exposed through `SoundManager`.

### `SoundManager.Play`

```lua
function SoundManager.Play(
	channelName: string,
	parent: BasePart?,
	autoPlay: boolean,
	...: string
): SoundHandle
```

The path segments descend through `src/config/Sound/SoundManifest.luau`. A path
may point to a single sound leaf (`_sound` present) or to a group, in which case
one direct child is picked at random per call. Invalid paths and empty groups
assert. Resolved candidates and merged properties are cached for module
lifetime; there is no periodic cache flush.

Properties come from the node's `preset` in `SoundPresets.luau` first, then the
node's own non-underscore fields override the preset. Unknown presets warn.
Other fields are applied to the `AudioPlayer` (failed property sets warn),
except these managed keys:

- `preset` -- selects a preset.
- `FadeIn` -- volume fade-in duration in `Stepper` seconds; the player starts
  at volume 0 and fades up. Only `FadeIn` is handled automatically; use
  `handle:FadeOut(...)` for outgoing fades. Do not set `FadeOut` on sound
  nodes/presets, since it is not in `NON_PLAYER_KEYS` and would be attempted as
  an `AudioPlayer` property (logging a warning).
- `RollOffMinDistance` / `RollOffMaxDistance` -- used for spatial emitter
  distance attenuation when `parent` is a `BasePart`; defaults are `10` and
  `10000`.
- `_sound` -- Roblox asset ID, converted to `rbxassetid://<id>`.
- `_region = { start, end }` -- fixed playback region, end trimmed by `0.01`.
- `_regions = { boundary1, boundary2, ... }` -- random region between adjacent
  boundaries, trimmed at the end and avoiding the same region twice in a row.

Supplying a `parent` makes the sound spatial: the player is parented under the
part, wired to a reused `AudioEmitter` named `Emitter_<channel>` with
`AudioInteractionGroup = channelName`, and positioned with the rolloff props.
Without a parent, the player is parented under `SoundService` and wired to the
channel fader.

```lua
local click = SoundManager.Play("UI", nil, true, "ui", "Click")

local worldSfx = SoundManager.Play("SFX", part, true, "ludo", "PawnMove")
worldSfx:DestroyAfter(2)

-- Group path: picks one child from ludo/death
local death = SoundManager.Play("SFX", part, true, "ludo", "death")
```

`autoPlay = false` creates the handle without calling `AudioPlayer:Play()`.

### Sound handles

`SoundHandle` fields include `Player`, `BaseSpeed`, and `Destroyed`. Playback
speed follows `Configs.FFlags.Environment.sv_timescale`; active handles are
updated when timescale changes, and new handles start at the current speed.
Fades run on `Stepper.GetTime()` through a single `SoundMixing` renderstep.

Public methods:

- `Play()` -- starts the `AudioPlayer` if the handle is not destroyed.
- `FadeOut(duration?)` -- fades from current volume to 0 over `duration`
  seconds (default `1`). Does not destroy the handle.
- `Destroy(fadeTime?)` -- cancels any pending delayed destroy; without
  `fadeTime` stops and destroys immediately. With `fadeTime`, starts a fade out
  and finalizes when it finishes.
- `DestroyAfter(delayTime?)` -- cancels any previous delayed destroy; without
  `delayTime` destroys immediately. With `delayTime`, finalizes after
  `delayTime / Stepper.GetSpeed()` seconds without fading.

All methods are no-ops once `Destroyed` is true. Finalizing disconnects ancestry
tracking, stops and destroys the `AudioPlayer`, and cleans up fade/timer state.
If the player is removed from the DataModel, the handle finalizes automatically.

### Sound replication

`src/router/Sound.blink` defines `PlaySound` with `Channel`, `Asset` (slash
path), optional `Parent`, and optional `DestroyDelay`. The client replication
module calls `SoundManager.Play(...)` and schedules cleanup with
`handle:DestroyAfter(data.DestroyDelay)`:

```lua
Net.Sound.PlaySound.On(function(data)
	local handle = SoundManager.Play(
		data.Channel,
		data.Parent,
		true,
		table.unpack(string.split(data.Asset, "/"))
	)
	handle:DestroyAfter(data.DestroyDelay)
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

## Rounds and the Pleek

One random player becomes the Pleek each round; everyone else is a survivor.
The Pleek is player-controlled, there is no monster AI.

- `src/config/Round.luau` -- round timing, minimum players, spawn tags
- `src/config/Pleek.luau` -- speed, attack, model size, animation IDs
- `src/server/Round/init.luau` -- round loop, role pick, win conditions
- `src/server/Round/Revives.luau` -- sells revives; owns the only ProcessReceipt
- `src/config/Survivor.luau` -- the dive and the slowdown of survivors
- `src/client/Survivor/FirstPersonView.luau` -- locks survivors to first person
- `src/config/Emotes.luau` -- the emotes on the wheel
- `src/client/Survivor/Emotes.luau` -- plays and stops the emotes of the local player
- `src/client/Survivor/Dive.luau` -- the dive and the slide after it
- `src/client/Survivor/Handheld.luau` -- makes that view look filmed with a camcorder
- `src/client/Survivor/Flinch.luau` -- lets the view react to pain and landings
- `src/client/Survivor/ViewShake.luau` -- knocks and shakes the view of a survivor
- `src/server/Bodies/init.luau` -- limp bodies of dead survivors, kept until the next round
- `src/server/Bodies/Joints.luau` -- connects a body again that fell apart
- `src/server/Bodies/Solid.luau` -- gives every part of a body its own collision
- `src/server/Round/Injury.luau` -- slows hurt survivors down for a while
- `src/server/Round/SurvivorSpeed.luau` -- running speed of everyone but the Pleek
- `src/server/Pleek/Rig.luau` -- makes the prefab controllable
- `src/server/Pleek/Grab.luau` -- grabbing, carrying and throwing, input through a Tool
- `src/server/Pleek/Thrown.luau` -- the flight, the damage and getting up again
- `src/server/Pleek/Ragdoll.luau` -- loosens the arms and legs of a survivor
- `src/server/Pleek/Shield.luau` -- keeps the Pleek off a survivor for a few seconds
- `src/server/Pleek/Dummies.luau` -- stand-ins for survivors in the test mode
- `src/server/Pleek/Control.luau` -- swaps a player into the Pleek
- `src/server/Pleek/Sandbox.luau` -- test mode, see below
- `src/server/Pleek/Speed.luau` -- how fast the Pleek may go
- `src/server/Pleek/Rage.luau` -- the enraged Pleek of the last seconds
- `src/server/Pleek/RageTest.luau` -- lets testers enrage the Pleek
- `src/server/Pleek/Suppression.luau` -- the ability to be silent and dark
- `src/client/Pleek/Movement.luau` -- heavy starts, stops and turns
- `src/client/Core/Player/CameraSubject.luau` -- points the camera at every new character
- `src/client/Pleek/Animations.luau` -- animations of the body
- `src/client/Pleek/Grip.luau` -- where a carried survivor is, and the wind-up
- `src/client/Pleek/HoldPose.luau` -- arms of a carrying Pleek seen from outside
- `src/client/Pleek/FirstPerson/init.luau` -- the Pleek player's view
- `src/client/Core/Player/Look.luau` -- mouse, stick and touch to a direction
- `src/client/Pleek/FirstPerson/Handover.luau` -- the moment between letting go and the server's throw
- `src/client/Pleek/FirstPerson/Limbs.luau` -- keeps loose limbs attached while carried
- `src/client/Pleek/FirstPerson/GrabHighlight.luau` -- outlines who can be picked up
- `src/client/Pleek/FirstPerson/ClearView.luau` -- fades a survivor in front of the camera
- `src/client/Pleek/FirstPerson/Hands.luau` -- holds the hands up in that view
- `src/client/Pleek/Feet/init.luau` -- runs the legs of every Pleek
- `src/client/Pleek/Feet/Targets.luau` -- creates the IK targets in Terrain
- `src/client/Pleek/Feet/Stepping.luau` -- decides when and where feet step
- `src/client/Pleek/Feet/Weight.luau` -- moves the hips with the steps
- `src/client/Pleek/Feet/Legs.luau` -- works out the hip, knee and ankle angles
- `src/client/Pleek/Feet/Footsteps.luau` -- step sounds, silences Roblox's own
- `src/client/Pleek/Voice.luau` -- body loops and occasional calls
- `src/client/Pleek/RageView.luau` -- the red, shaking view during the rage
- `src/client/Pleek/GetUp.luau` -- lets a thrown player run again at once
- `src/client/Pleek/Blackout.luau` -- turns the lights of the map off while suppressed
- `src/client/Pleek/Glow.luau` -- fades the glow while suppressed
- `src/client/Pleek/SuppressionInput.luau` -- sends the suppression key to the server
- `src/client/Pleek/SoundFolders.luau` -- finds the Sound objects in Content
- `src/client/Pleek/Jiggle/init.luau` -- which parts wobble and how much; runs SmartBone2
- `src/client/Pleek/Jiggle/Chains.luau` -- connects the bones to SmartBone2
- `src/config/Doors.luau` -- times, tags, light colors and sounds of the doors
- `src/server/Doors/init.luau` -- doors that survivors can shut
- `src/server/Doors/ClearDoorway.luau` -- moves people out of a closing door
- `src/server/Doors/Doorway.luau` -- measures a door and blocks its doorway
- `src/client/Doors/Slide.luau` -- shows doors moving, with their sounds
- `src/client/Doors/Buttons.luau` -- the lights and buttons around a door
- `src/client/Doors/DoorSound.luau` -- finds and plays the sounds of a door
- `src/client/Doors/Prompts.luau` -- shows the prompts to survivors only
- `src/client/Front/TestButtons.luau` -- buttons that only testers see
- `src/client/Front/SuppressionButton.luau` -- shows the ability and its cooldown
- `src/client/Front/EmoteWheel.luau` -- the wheel to pick an emote from
- `src/client/Front/ReviveButton.luau` -- buy button for caught players
- `src/client/Front/RoundHud.luau` -- role and timer text

Set `Enabled = false` in `src/config/Round.luau` to turn rounds off. Everyone then
spawns as `TestRole`, and testers can switch with a button while `TestButtons` is on.

The place file must provide:

- the model at `ServerStorage.Content.Prefabs.Characters.Pleek`
- footstep `Sound`s in folders under `ReplicatedStorage.Content.Sounds.Pleek`; each
  step plays one from every folder (`StepThud`, `StepWet`)
- body `Sound`s in `ReplicatedStorage.Content.Sounds.PleekVoice`, in the folders
  `Loops`, `Calls` and `Scream`
- SmartBone2 anywhere in `ReplicatedStorage`; without it nothing wobbles
- parts tagged `SurvivorSpawn` and `PleekSpawn` in the map
- doors: copies of `maps/Shutter.rbxm`. The part or model that moves is tagged `Door`
  and placed shut; buttons in the same model are tagged `DoorButton`, and parts called
  `Light` show the state. The attribute `OpensDown` lets it sink into the floor
- normal `SpawnLocation`s in the lobby, for caught players and late joiners

State is replicated through attributes: `RoundPhase`, `RoundEndsAt` and
`RoundWinner` on `Workspace`, `Role` on each `Player`, and `IsPleek` on the
Pleek's character. A Pleek that carries someone has them in the ObjectValue
`HeldVictim` and, while it winds up, the start time in `ChargeStart`. `ThrowStart`
is set during the throwing swing. `Suppressed` is set while the ability is on, and
`SuppressionReadyAt` is the server time from which it can be used again. `Enraged`
is set for the last seconds of a round. Players who may use the test buttons have
`CanTest`. Caught players have `CanRevive`, and
`Revives` counts the ones they bought and did not use yet.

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
