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
