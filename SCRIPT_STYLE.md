# SCRIPT_STYLE.md

Canonical structure, formatting, and naming rules for Luau scripts in The-Pleek.
This guide is based on an audit of `src/` and is intended for both people and
coding agents editing the repository.

Read alongside:

- [CLAUDE.md](./CLAUDE.md) -- paths, ownership boundaries, runtime utilities
- [OPTIMIZATION.md](./OPTIMIZATION.md) -- performance and Luau codegen rules
- [NETWORK.md](./NETWORK.md) -- BlinkBlox schema and generated networking rules
- [default.project.json](./default.project.json) -- Rojo/DataModel mapping

## How to apply this guide

- Follow this guide for new files and for blocks you substantially rewrite.
- Match the nearest file in a focused edit. Do not reformat an entire legacy
  file or rename unrelated symbols just to satisfy this document.
- Generated files are exempt and must never be hand-edited.
- Keep correctness, strict typing, server authority, cleanup, and readability
  ahead of any stylistic preference.
- When this guide and an actual runtime path disagree, the filesystem and
  `default.project.json` are the source of truth.

---

## 1. File placement and naming

### 1.1 Placement

Source is mapped into the DataModel by `default.project.json`:

| Filesystem                            | Runtime location             | Use for                                                          |
| ------------------------------------- | ---------------------------- | ---------------------------------------------------------------- |
| `src/client/`                         | `ReplicatedStorage.Scene`    | Client ModuleScripts: `Core/`, `Front/`, feature folders         |
| `src/server/`                         | `ServerStorage.Scene`        | Server ModuleScripts: authoritative gameplay, systems            |
| `src/lib/shared/`                     | `ReplicatedStorage.Util`     | Shared helpers usable by both realms                             |
| `src/lib/server/`                     | `ServerStorage.Util`         | Server-only shared helpers (mapping exists; folder may be added) |
| `src/config/`                         | `ReplicatedStorage.Configs`  | Static data, channels, presets, FFlags                           |
| `pkgs/`                               | `ReplicatedStorage.Packages` | Wally/vendored packages                                          |
| `src/loaders/client/init.client.luau` | `StarterPlayerScripts.Scene` | Client bootstrap script                                          |
| `src/loaders/server/init.server.luau` | `ServerScriptService.Scene`  | Server bootstrap script                                          |
| `src/router/`                         | Build-time schemas           | BlinkBlox `.blink` sources                                       |

Do not add a source file that assumes a DataModel location not represented in
`default.project.json`. See [CLAUDE.md](./CLAUDE.md) for realm and ownership
rules.

### 1.2 Filenames and folder modules

- Use `PascalCase.luau` for modules: `Keybind.luau`, `TouchButtons.luau`,
  `SoundChannels.luau`, `Character.luau`.
- Use `init.luau` when a folder itself is the module/barrel:
  `src/lib/shared/Runtime/init.luau`, `src/lib/shared/AssetPipeline/init.luau`.
- Use the exact loader names `init.client.luau` and `init.server.luau`. They are
  executable script instances, not auto-loaded ModuleScripts.
- Name feature folders by responsibility and domain (`Sounds/`, `Core/Player/`,
  `Front/`, `Runtime/`, `Replicated/`), not by generic buckets.
- Router schemas use `PascalCase.blink` (`Sound.blink`, `Tween.blink`) and are
  imported from `src/router/init.blink`.
- Keep one primary purpose per module. A receiver/adapter is a separate module
  from the system it drives, as with `Sounds/init.luau` and
  `Sounds/Replication.luau`.
- Actual Character path in this tree is
  `src/client/Core/Player/Character.luau`; use paths from the filesystem rather
  than assuming a remembered layout.

### 1.3 Generated files: never edit or reformat

The following are generated and have their own formatting/style:

- `src/client/Net.luau`
- `src/server/Net.luau`
- `src/lib/shared/NetTypes.luau`
- `src/lib/shared/AssetPipeline/assets.luau`

Generated networking comes from `src/router/*.blink`; regenerate with
BlinkBlox. Asset metadata is regenerated with Asphalt after changing
`assets/`. Do not paste generated code into handwritten modules, and do not
"fix" generated formatting or lints by hand.

---

## 2. Required structure: what comes after what

### 2.1 Canonical top-to-bottom order

Every handwritten module should follow this order. The exact placement of type
aliases can vary only when a declaration must precede another one, but the
general sequence is:

| #   | Block                           | What belongs here                                                                                                                                                    |
| --- | ------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | Directives                      | `--!strict` on line 1. Extra directives only for a documented reason.                                                                                                |
| 2   | Header and module docs          | `-- ModuleName`, optional author/date, then `--[=[ ... ]=]` summary/API docs.                                                                                        |
| 3   | Services                        | `local ReplicatedStorage = game:GetService("ReplicatedStorage")`, one service per line.                                                                              |
| 4   | DataModel roots                 | `local Util = ReplicatedStorage.Util`, `local Configs = ReplicatedStorage.Configs`, `local Packages = ReplicatedStorage.Packages`, `local Scene = ...`, etc.         |
| 5   | Requires                        | Grouped package, shared `Util`, `Configs`, and local `Scene` requires. Blank line between groups.                                                                    |
| 6   | Aliases and logger              | `local Stepper = Runtime.Stepper`, `local setProperty = Runtime.RawLib.instance_newindex`, `local logger = Log:ForContext("Name")`.                                  |
| 7   | Types                           | Supporting `type`s, then `export type`s; dependency types before types that reference them. Class export types come after the local class table and its fields type. |
| 8   | Constants                       | Module-level `UPPER_SNAKE_CASE` values and frozen/static lookup tables.                                                                                              |
| 9   | State and caches                | Module-scoped tables, maps, sets, caches, threads, and mutable runtime state. Declare before functions capture them.                                                 |
| 10  | Module/class tables             | `local Class = {}` with `Class.__index = Class`, or `local Manager = {}`.                                                                                            |
| 11  | Private helpers                 | `local function` helpers used by constructors/public functions. Declare dependencies before callers.                                                                 |
| 12  | Public constructors/methods/API | `Class.new`, `Manager.DoThing`, `Class.Method(self: Class, ...)`. Put explicit types on the public boundary.                                                         |
| 13  | Wiring and lifecycle            | Signal/event connections, observers, initial character dispatch, cleanup hooks. Only after referenced functions exist.                                               |
| 14  | Bootstrap/side effects          | Build graphs/caches, connect shared steppers, perform initial updates. Keep these at the bottom and safe to run on module load.                                      |
| 15  | Final return                    | Exactly one final `return` for a `ModuleScript`. Loader scripts do not return.                                                                                       |

Two practical rules behind this order:

1. **Luau locals are lexical.** A `local function` cannot call a later local
   function unless that later name was forward-declared. Declare state,
   constants, the module table, and helper dependencies before anything that
   captures them. Avoid mutual recursion unless it is genuinely necessary; if
   needed, forward-declare the local name first.
2. **Top-level side effects must be last.** `require` runs a module body once
   per realm/VM. Put connections, observers, graph construction, and initial
   callbacks after all functions and state they depend on have been defined.

### 2.2 Service/class module skeleton

Use this pattern for an OOP service or handle owned by one module. The class
table and `__index` come before the exported class type and methods. Helpers
come before the public methods that call them. Wiring is at the bottom.

````lua
--!strict
-- ExampleService
-- Author Name
-- Month Day, Year

--[=[
	One or two sentences describing what this module owns.

	```lua
	local ExampleService = require(ReplicatedStorage.Scene.ExampleService)
	local service = ExampleService.new()
	service:Add("alpha")
	```
]=]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Util = ReplicatedStorage.Util
local Log = require(Util.Debug).Log

local logger = Log:ForContext("ExampleService")

type Entry = {
	Name: string,
	Count: number,
}

export type AddedCallback = (entry: Entry) -> ()

local MAX_ENTRIES = 256

local ExampleService = {}
ExampleService.__index = ExampleService

type ExampleServiceFields = {
	_entries: { Entry },
	_addedCallbacks: { AddedCallback },
}

export type ExampleService = typeof(setmetatable(
	{} :: ExampleServiceFields,
	ExampleService
))

local function normalizeName(name: string): string
	return string.lower(name)
end

function ExampleService.new(): ExampleService
	return setmetatable({
		_entries = {},
		_addedCallbacks = {},
	}, ExampleService)
end

function ExampleService.Bind(self: ExampleService, callback: AddedCallback): () -> ()
	assert(typeof(callback) == "function", "Invalid callback")

	table.insert(self._addedCallbacks, callback)
	local connected = true

	return function()
		if not connected then
			return
		end
		connected = false

		local index = table.find(self._addedCallbacks, callback)
		if index then
			table.remove(self._addedCallbacks, index)
		end
	end
end

function ExampleService.Add(self: ExampleService, name: string): Entry?
	if #self._entries >= MAX_ENTRIES then
		logger:Warn("Entry limit reached while adding {Name}", name)
		return nil
	end

	local entry: Entry = {
		Name = normalizeName(name),
		Count = 0,
	}
	table.insert(self._entries, entry)

	for _, callback in self._addedCallbacks do
		task.spawn(callback, entry)
	end

	return entry
end

Players.PlayerRemoving:Connect(function(player: Player)
	logger:Debug("Player removed: {Player}", player.Name)
end)

return ExampleService
````

For a **functional module** (no instances/metatable, such as `Keybind`,
`AssetPipeline`, or `Character`), keep the same order and either:

- define local functions and return a table of them at the end, or
- declare `local Module = {}` near the top and define `function Module.X(...)`,
  then `return Module`.

Public functions in either style are `PascalCase`; public module tables are
`PascalCase`.

### 2.3 Config/static-data module skeleton

Config modules should contain types, data, and at most small deterministic
builders. No connections, no player state, no runtime loops. Freeze immutable
returned config tables where nothing mutates them; remember `table.freeze` is
shallow.

```lua
--!strict
-- ExampleConfig
-- Brief description of the data this file owns.

export type ExampleEntry = {
	Value: number,
	Enabled: boolean?,
}

local Entries: { [string]: ExampleEntry } = {
	Alpha = {
		Value = 1,
	},
	Beta = {
		Value = 2,
		Enabled = true,
	},
}

return table.freeze(Entries)
```

Use `src/config/` for static data and feature flags. Put mutable runtime state
in `FFlags` (`Value`-backed) or a purpose-built runtime module, never by
mutating a shared config table. Sound manifest metadata uses leading
underscores for special keys (`_sound`, `_region`, `_regions`) and game-facing
property names matching Roblox properties (`Volume`, `FadeIn`, `Looping`).

### 2.4 Side-effect module skeleton

Client Scene modules are auto-required for their side effects. They must be
safe to load without depending on the load order of sibling Scene modules.
Build instances, connect signals, and perform initial updates at the bottom.
Return `nil` when there is no public API.

```lua
--!strict
-- ExampleFeature

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Util.Debug).Log
local logger = Log:ForContext("ExampleFeature")

local function onCharacterAdded(character: Model)
	logger:Debug("Character added: {Character}", character.Name)
end

local player = Players.LocalPlayer
player.CharacterAdded:Connect(onCharacterAdded)

if player.Character then
	task.spawn(onCharacterAdded, player.Character)
end

return nil
```

Existing syntax-level differences:

- `Scale.luau` and `Sounds/Replication.luau` return `nil`.
- `TouchButtons.luau` currently returns `{}`; new side-effect modules should
  return `nil` instead. `nil` is the canonical "no public API" return.

### 2.5 Barrel/folder `init.luau` skeleton

Barrel modules only wire child modules together and expose the folder API.
Keep requires first, then the return table. Inside shared folders, use
`@self/...` for sibling modules (as in `Debug/init.luau`, `Runtime/init.luau`,
`Math/init.luau`, `Replicated/init.luau`).

```lua
--!strict
-- Example

local Child = require("@self/Child")

return {
	Child = Child,
}
```

A folder's `init.luau` may be a real implementation module rather than a pure
barrel (as with `Sounds/init.luau`); in that case follow the service/class
skeleton above and keep sibling adapters in their own files.

### 2.6 Loader scripts

The two files under `src/loaders/` are bootstrap scripts, not modules:

1. `--!strict` and title header.
2. Module-level timeout constant (`TIMEOUT`).
3. Service and Scene references.
4. Helpers: `SafeRequire`, `Bootstrap`, `Startup`, `OnFail` in dependency
   order.
5. Main execution at the bottom only, wrapped with `xpcall(Startup, OnFail)`.
6. No `return`.

Keep loaders free of gameplay logic. The client loader waits for
`workspace.ServerStarted` before bootstrapping; the server loader sets
`workspace:SetAttribute("ServerStarted", true)` after requiring its Scene
modules. The client loader sorts modules by full name; the server loader does
not guarantee order, so Scene modules must not assume sibling load order.

---

## 3. Formatting rules

### 3.1 Indentation and whitespace

- Use **one tab per indentation level** in new files.
- Continuation lines and multiline arguments get one additional tab; closing
  `)`, `}`, and `]` return to the indentation of the line that opened them.
- Legacy files that consistently use 4 spaces (`Mathf.luau`, `Stack.luau`,
  `Debug/init.luau`, several shared `init.luau`, parts of `Value.luau`) may
  keep their existing indentation. Do not mix tabs and spaces inside a file you
  edit, and do not mass-reformat unrelated lines.
- One blank line between logical blocks and import groups. Avoid double blank
  lines in new code.
- No trailing whitespace, and end every file with a single newline.
- Keep lines readable; break long calls, signatures, and table constructors
  instead of creating dense one-liners.

### 3.2 Spacing

- Spaces around binary operators and assignment:
  `local count = 0`, `value += 1`, `a .. b`, `x ~= y`.
- Space after commas, not before: `foo(a, b, c)`.
- No spaces inside empty `()` or `{}`; use spaces inside non-empty inline table
  literals: `{ Name = name, Volume = 1 }`.
- No space between a function name and its call parentheses:
  `function Module.DoThing(...)`, `function()`, `callback(entry)`.
- Method calls use `:`; property access uses `.`:
  `handle:DestroyAfter(1)`, `entry.Name`, `Module.new`.
- Type annotations use `: Type` with a space after the colon:
  `local entry: Entry = ...`.
- Type operators use spaces around unions and arrows, and no space before `?`:
  `string | number`, `() -> ()`, `Entry?`.
- `::` casts have one space on each side: `value :: Entry`.
- Unary operators attach to their operand: `not condition`, `-amount`.

### 3.3 Strings and text

- Use double quotes for ordinary strings: `"Example"`.
- Use backtick interpolation for readable errors/assertions where a value is
  embedded:
  ``assert(channel, `unknown sound channel "{name}"`)``.
- Use `..` or `table.concat` for hot string building; follow
  [OPTIMIZATION.md](./OPTIMIZATION.md) before using interpolation in hot loops.
- **Structured `Log` messages use `{Placeholder}` templates plus separate
  arguments**, not pre-formatted interpolation:
  ```lua
  logger:Warn("Unknown sound preset {Preset}", node.preset)
  ```
  Do not write ``logger:Warn(`Unknown preset {node.preset}`)``; that bypasses
  Logger's template/argument handling and formats even when the level is
  disabled.
- Use `logger:IsEnabled(level)` before computing expensive log arguments.
- Normal modules use `Log` from `ReplicatedStorage.Util.Debug`; only bootstrap
  loaders and low-level fallback code (`RawLib.luau`) use `print`/`warn`
  directly. Do not leave debug `print` calls in gameplay code.

### 3.4 Multiline tables, calls, and signatures

Use inline tables only when short and simple. Use one field per line, trailing
commas, and no column alignment for larger or nested tables:

```lua
local short = { Value = 1 }

local entry: Entry = {
	Name = "alpha",
	Count = 0,
}
```

Long signatures and calls put arguments one per line, with the closing
delimiter on its own line:

```lua
local function Resolve(
	name: string,
	fallback: string,
	attempts: number
): string
	-- ...
end

logger:Warn(
	"Could not resolve {Name}; using {Fallback} after {Attempts} tries",
	name,
	fallback,
	attempts
)
```

### 3.5 Statements and control flow

- Omit semicolons; only use a leading `;` if a statement would otherwise be
  ambiguous with a previous expression.
- Prefer early-return guards over deeply nested `if` blocks.
- Prefer `continue` over wrapping the rest of a loop body in `if`.
- Prefer multiline `if` blocks. Use the `if` expression for a simple value
  choice: `local size = if condition then 64 else 32`.
- Use `elseif`, not `else if`.
- Use generalized iteration (`for key, value in table do`) instead of
  `pairs`/`ipairs` unless a specific iterator is required.
- Use compound assignment (`+=`, `-=`, `*=`, `/=`, `..=`) where it clarifies
  intent.
- Use `and`, `or`, and `not`, not symbolic alternatives.
- Avoid deeply nested expressions; assign meaningful intermediate locals.
- Use `task.*` APIs (`task.spawn`, `task.defer`, `task.delay`, `task.cancel`),
  never legacy `spawn`/`wait`/`delay`.
- Never use `getfenv`/`setfenv`, and do not store game state in `_G` or
  `shared`. ModuleScript state belongs in module locals.

### 3.6 Comments

- `-- Inline comment` with one space after `--`; trailing comments are fine for
  short metadata notes such as `_region = { 0, 1 }, -- [start, end]`.
- Comments explain invariants, intent, or why an exception exists. They should
  not simply restate the next line.
- Remove commented-out code and stale markers. Do not add `TODO`/`FIXME`
  without an owner or actionable reason.
- Use `--[=[ ... ]=]` for module/function documentation. Keep the indentation
  of the file inside the block.
- Existing files use either triple-backtick fenced `lua` examples or
  `"""lua` examples. Do not mix both styles in one file; for new public docs,
  use fenced `lua` blocks.

---

## 4. Naming and casing

| Kind                     | Convention                                     | Examples                                                                 |
| ------------------------ | ---------------------------------------------- | ------------------------------------------------------------------------ |
| Files and folders        | `PascalCase` (except reserved module names)    | `Keybind.luau`, `TouchButtons.luau`, `Runtime/Steppers.luau`             |
| Folder barrels           | `init.luau`                                    | `Runtime/init.luau`, `AssetPipeline/init.luau`                           |
| Loader scripts           | Fixed names                                    | `init.client.luau`, `init.server.luau`                                   |
| Types                    | `PascalCase`; public types `export type`       | `CharacterSignal`, `SoundNode`, `LogEvent`, `Entry`                      |
| Modules/classes          | `PascalCase`                                   | `SoundManager`, `SoundHandle`, `Logger`, `Timer`, `Keybind`              |
| Public fields            | `PascalCase`                                   | `Player`, `BaseSpeed`, `Destroyed`, `Volume`, `Enabled`                  |
| Private fields/methods   | Leading underscore + `camelCase`               | `_fade`, `_delayThread`, `_sinks`, `_currentValue`, `_finalize`          |
| Public functions/methods | `PascalCase`                                   | `BindToCharacter`, `GetCharacter`, `SetChannelMix`, `ForContext`         |
| Constructors             | `Class.new`                                    | `Timer.new`, `Logger.new`, `Maid.new`                                    |
| Module constants         | `UPPER_SNAKE_CASE`                             | `TIMEOUT`, `MIN_TIMESCALE`, `DEFAULT_ROLLOFF_MIN`, `REGION_END_TRIM`     |
| Locals and parameters    | `camelCase` in new code                        | `viewportSize`, `candidate`, `props`, `handle`, `source`                 |
| Booleans                 | `is`/`has`/`can`/`should` prefix where natural | `isProd`, `didNotYield`, `finished`, `connected`                         |
| Private local helpers    | `camelCase` in new code                        | `getChannel`, `renderTemplate`, `normalizeTimeout`, `buildChannel`       |
| Config identifiers       | Match the schema's existing convention         | `Actions.Interact`, `Core.IS_PROD`, `Environment.sv_timescale`, `_sound` |

Notes:

- New local helpers use `camelCase` (matching `Sounds/init.luau`, `Timer.luau`,
  `Logger.luau`, and `Steppers.luau`). Older files such as `Keybind.luau`,
  `Character.luau`, and the loaders use `PascalCase` local helpers; match that
  file rather than renaming unrelated locals. Never expose a `camelCase`
  helper in a module's public return table.
- FFlag/config keys use the casing already established by their subsystem
  (`sv_timescale`, `dbg_profiling`), while Roblox-style data fields and event
  payloads use `PascalCase` (`PlaySoundData.Channel`, `Action.Keyboard`).
- Preserve public names from generated packages/APIs; do not rename them to
  fit local casing preferences.
- Do not use single-letter names except conventional loop/index variables
  (`i`, `j`), generic type parameters (`T`, `K`, `V`), or tiny math helpers.

---

## 5. Types and public APIs

### 5.1 Strictness and directives

- Start authored Luau with `--!strict`. The repo's `.luaurc` already selects
  strict mode; keep the directive explicit for clarity.
- `--!nocheck` is an exception for low-level or interop-heavy modules where
  the type checker cannot express the implementation, such as
  `src/lib/shared/Runtime/RawLib.luau` and
  `src/lib/shared/Replicated/Tween.luau`. Do not use it for ordinary gameplay
  or UI modules.
- `--!optimize 2` in `RawLib.luau` is a deliberate low-level setting. Do not
  add optimization directives or `--!native` casually; read
  [OPTIMIZATION.md](./OPTIMIZATION.md) and measure first.
- Confine `any`, type assertions (`::`), and unchecked table indexing to
  boundaries such as `WaitForChild`, generated network payloads, raw property
  access, or `require` of dynamic modules. Do not sprinkle casts to silence the
  checker.
- Type casts do not validate runtime input. Validate untrusted or external
  data explicitly with `assert`/checks even when it is typed.

### 5.2 Annotating definitions

- Annotate exported functions, methods, module state shapes, and callbacks on
  the public boundary.
- Use `()` for no return, never `: void`.
- Use `?` for optional values and `|` for unions. Use nil explicitly in return
  types where nil is meaningful (`Entry?`, `RobloxCharacter?`).
- Prefer named aliases for reusable table shapes and callbacks instead of
  repeating structural types.
- Small local helpers may rely on inference when it is obvious, but add
  parameter/return types when they clarify behavior or guard against accidental
  `any`.
- Use `assert(condition, message)` and guard clauses to narrow optional values
  before using them.

### 5.3 Classes and table APIs

For a class, declare the table and `__index` first, then its fields type and
exported type alias:

```lua
local Handle = {}
Handle.__index = Handle

type HandleFields = {
	_value: number,
	_fade: Fade?,
}

export type Handle = typeof(setmetatable(
	{} :: HandleFields,
	Handle
))
```

Define instance methods with **dot syntax plus an explicitly typed `self`** in
strict modules; call them with colon syntax:

```lua
function Handle.SetValue(self: Handle, value: number)
	self._value = value
end

-- Caller:
handle:SetValue(10)
```

This is the pattern in `Timer.luau`, `SoundHandle`, and `Logger.luau`. Older
colon-defined methods (`function Stack:Push(...)`) are acceptable in untouched
legacy files, but new strict methods should type `self` explicitly. Static
constructors/helpers use `Class.new` / `Class.Utils` dot syntax.

For a callable factory (`Value.luau`), export the type using `typeof`:

```lua
local function Value<V>(value: V)
	-- ...
end

export type Value<V> = typeof(Value(... :: V))
return Value
```

For module-level config or immutable public tables, `return table.freeze(Module)`
is encouraged when no runtime mutation is expected (`Actions.luau` and
`Maid.luau` demonstrate this). Freezing a module table does not freeze instances
created with `setmetatable(..., Module)`, and it is shallow for nested tables.

### 5.4 Documentation blocks

Public modules and non-obvious functions should have a `--[=[ ... ]=]` block
above them containing:

- a short summary of purpose/behavior;
- a usage example when the call shape is not obvious;
- `@param name Type -- description` for parameters;
- `@return Type -- description` for return values;
- `@error "message" -- condition` for contract errors;
- `@yields` when the function can yield;
- `@private` for internal methods, and `@class`, `@within`, or `@client` where
  applicable (as used in `Logger.luau`, `Tween.luau`, `Timer.luau`, and
  `Character.luau`).

Use `@param`/`@return` tags on the API that other modules consume. Internal
helpers only need documentation when their behavior or preconditions are not
obvious from the name and types.

---

## 6. Module and runtime rules that affect structure

### 6.1 Imports and module state

- Require service references with `game:GetService("...")` and cache them at
  the top. Never call `GetService` in loops or event handlers.
- Reuse runtime paths:
  ```lua
  local ReplicatedStorage = game:GetService("ReplicatedStorage")
  local Util = ReplicatedStorage.Util
  local Log = require(Util.Debug).Log
  ```
  Server code uses `ServerStorage.Scene` / `ServerStorage.Util`; client code
  uses `ReplicatedStorage.Scene`; config uses `ReplicatedStorage.Configs`.
- Inside shared folder modules/barrels, `@self/...` is the established local
  require form (`require("@self/Logger")`, `require("@self/Steppers")`).
- Avoid circular requires. If two modules need to coordinate, extract shared
  types/state or inject a callback/API at initialization instead of requiring
  back into the dependent module.
- Cache repeatedly used property lookups/methods/sibling values locally when
  profiling shows a hot path benefit; do not obscure simple cold code for
  micro-optimizations.
- Alias `RawLib` operations only in measured hot modules, as `Sounds/init.luau`
  does with `local setProperty = Runtime.RawLib.instance_newindex`. Keep raw
  bridge access isolated from normal gameplay code.

### 6.2 Connections, events, and cleanup

- Connect signals only after the handler functions and state they use are
  defined (bottom of module or lifecycle function).
- Event callbacks should be short and non-yielding. Use `task.spawn`/`task.defer`
  when invoking user callbacks or handlers that may yield or error, and keep
  their errors isolated (see `Keybind`, `Character`, and `Steppers`).
- Give long-lived/dynamic connections, threads, and instances an owner and
  cleanup path:
  - return an unbind/cancel function (`Keybind.Bind`, `Character.BindToCharacter`);
  - track threads and `task.cancel` them (`SoundHandle._cancelDelay`, loader
    timeout threads);
  - use `Maid` or explicit `:Disconnect()`/`Destroy()` on removal.
- Use `WaitForChild(name, timeout)` on the client and handle a `nil` result with
  a warning/log instead of hanging forever.
- Instance construction sets properties before `Parent`; set `Parent` last, as
  in `Sounds/init.luau`'s `create` helper and `TouchButtons.luau`.
- Avoid side effects at the top of a module that another Scene module must
  observe. The server loader does not sort modules, and client/server module
  load order should not be an implicit dependency. Use explicit initialization
  APIs or attributes (`ServerStarted`).

### 6.3 Config, state, and services

- Keep static data in `src/config/`; keep mutable state in `FFlags` (`Value`
  objects) or a purpose-built runtime module. No runtime connections or
  per-player state in config files.
- Use `Value` for observable single values/settings, but keep per-entity hot
  data in plain fields/tables where listener dispatch or per-frame allocation
  would be wasteful.
- Use existing shared utilities instead of re-creating behavior: `Log`, `Maid`,
  `Value`, `Stepper`, `Timer`, `Mathf`, `Tween`, `AssetPipeline`,
  `GetLocalGui`, and `Types` as documented in [CLAUDE.md](./CLAUDE.md).
- `src/config/Constants/Core.luau` and `Environment.luau` define startup flags
  and environment values; reuse them instead of duplicating `PlaceId`/server
  type/timescale checks.

### 6.4 Client, server, and networking boundaries

- Client modules under `src/client/` are presentation/input/state only. Never
  put server authority, DataStore access, or trusted gameplay decisions there.
  Server modules validate all client intent, enforce ownership/permissions, and
  decide authoritative outcomes before replicating.
- Network declarations live in `src/router/*.blink`; never create ad-hoc
  `RemoteEvent`/`RemoteFunction` instances for new traffic. Never edit
  `src/client/Net.luau`, `src/server/Net.luau`, or
  `src/lib/shared/NetTypes.luau`; see [NETWORK.md](./NETWORK.md).
- Network adapter modules such as `src/client/Sounds/Replication.luau` should
  only translate generated event payloads into calls on a feature manager. Do
  not put complete gameplay rules inside a replication adapter.
- Listen to generated events at the module's wiring section:

  ```lua
  Net.Sound.PlaySound.On(function(data)
  	logger:Verbose("Replicating {Sound} on {Channel}", data.Asset, data.Channel)
  	-- delegate to the feature manager
  end)

  return nil
  ```

- Schema files: place `option` lines first, then `import`s, then declarations in
  dependency order (enums, maps/structs, then events/functions). The compiler
  workflow is:
  ```sh
  blinkblox src/router/init --check --json
  blinkblox src/router/init
  ```
  Read the BlinkBlox documentation before changing schema syntax/options.

### 6.5 Performance and security points that affect code shape

- Profile first; keep cold setup/config code readable. For hot paths, follow
  [OPTIMIZATION.md](./OPTIMIZATION.md) (preallocated tables, reuse, cached
  accessors, no per-frame closures/allocations, no `getfenv`, etc.).
- Use constant locals for magic numbers/limits, and avoid allocations in loops.
- Never trust client data: validate types, ranges, ownership, sizes, and
  buffer bounds on the server; use schema validation and rate limits rather
  than hand-rolled remote protocols.
- Use `os.clock()` for elapsed-time benchmarks/profiling and
  `Workspace:GetServerTimeNow()`/`Timer` for shared real-time scheduling, not
  ad-hoc wall-clock guesses.

---

## 7. Common mistakes and preferred forms

| Avoid                                                                     | Prefer                                                                   | Why                                                     |
| ------------------------------------------------------------------------- | ------------------------------------------------------------------------ | ------------------------------------------------------- |
| Mixing spaces/tabs or aligning with spaces in new code                    | One tab per level; match legacy file only when editing it                | Keeps diffs clean and formatting consistent             |
| `if x then return end` everywhere as a compressed one-liner               | Multiline guard blocks; inline `if` expressions only for value selection | Matches surrounding style and keeps branches readable   |
| `function Class:Method()` with an implicit, untyped `self` in strict code | `function Class.Method(self: Class, ...)` typed explicitly               | Stronger inference and fewer `self` errors              |
| `local x = Module["Field"]` for known fields                              | `Module.Field`                                                           | Clearer typing and faster/cleaner codegen               |
| `require("some/string/path")` in game code                                | Runtime path or `@self/...` as established                               | Avoids path strings drifting from Rojo structure        |
| Returning `{}` from a no-API side-effect module                           | `return nil`                                                             | Makes it clear the module exports nothing               |
| `print`/`warn` in ordinary gameplay modules                               | `Log:ForContext("Feature")` with `{Placeholder}` templates and args      | Structured levels, categories, and disabled-level cost  |
| ``logger:Info(`Player {player.Name} joined`)``                            | `logger:Info("Player {Player} joined", player.Name)`                     | Preserves structured Logger templates                   |
| `assert(cond, "bad " .. value)` in new code                               | ``assert(cond, `bad {value}`)``                                          | Reads cleanly for error messages                        |
| `spawn`/`wait`/`delay`                                                    | `task.spawn`/`task.wait`/`task.delay`/`task.cancel`                      | Modern scheduler and cancellable waits                  |
| `for k, v in pairs(t) do`                                                 | `for k, v in t do`                                                       | Generalized iteration is the project norm               |
| `: void` return type                                                      | `: ()`                                                                   | Valid Luau callback/return type                         |
| Setting `Parent` before other properties                                  | Configure properties first, set `Parent` last                            | Avoids replication/intermediate-state work              |
| Adding a raw `RemoteEvent` for new network traffic                        | `.blink` schema + regenerate with BlinkBlox                              | Validation, bounds, serialization, and type outputs     |
| Editing generated `Net.luau`/`assets.luau`                                | Edit schema/assets and regenerate                                        | Generated files are overwritten and not source of truth |
| `_G`/`shared`/`getfenv` state                                             | Module locals and explicit APIs                                          | Prevent hidden global coupling                          |
| Unbounded casts/`any` spread through gameplay code                        | Typed boundaries and isolated casts with comments                        | Strict checking remains useful                          |
| Leaving connections/threads untracked                                     | Return unbind functions, cancel tasks, use `Maid`, disconnect/destroy    | Avoids leaks and duplicate handlers                     |
| Magic numbers directly in logic                                           | Top-level `UPPER_SNAKE_CASE` constant                                    | Easier tuning and consistent behavior                   |
| Commented-out old implementations                                         | Delete it (Git preserves history)                                        | Prevents stale-code confusion                           |
| Mass reformatting an unrelated file                                       | Make focused changes matching the file                                   | Keeps reviewable diffs                                  |

---

## 8. Review checklist

Before opening or finishing a change to a Luau file:

- [ ] File is in the correct realm/folder and follows `default.project.json`.
- [ ] New module uses `PascalCase`; folder module uses `init.luau`; only
      loaders use `init.client.luau`/`init.server.luau`.
- [ ] First line is `--!strict` unless an exceptional directive is justified
      and documented.
- [ ] Header/doc block present for public modules; API docs use existing tags.
- [ ] Services, DataModel roots, requires, aliases, and logger are at the top
      and grouped.
- [ ] Types/constants/state are declared before functions that capture them.
- [ ] Helpers precede their callers or are forward-declared; no accidental
      global function references.
- [ ] Public constructors/methods are `PascalCase`; private fields/methods use
      leading `_`.
- [ ] Class methods use typed `self`; module API uses clear return/argument
      types; no `: void`.
- [ ] Connections, observers, and bootstrap work are at the bottom and safe on
      module load.
- [ ] Every `ModuleScript` ends with a final `return`; side-effect modules
      return `nil`; loader scripts have no return.
- [ ] Formatting: tabs for new code, double quotes, trailing commas in
      multiline tables, no semicolons, spacing matches section 3.
- [ ] Logging uses structured templates and `Log:ForContext`; no debug prints.
- [ ] Client/server boundaries and authority are respected; no DataStore or
      authority in client code.
- [ ] Network changes go through `.blink` schemas; generated files are
      untouched.
- [ ] Connections/threads/instances have cleanup; `WaitForChild` has a timeout;
      `Parent` is set last.
- [ ] Generated files (`Net.luau`, `NetTypes.luau`, `assets.luau`) were not
      edited by hand.
- [ ] Relevant validation was run:
  - `selene .` when available
  - `blinkblox src/router/init --check --json` for schema edits
  - `rojo build default.project.json -o The-Pleek.rbxlx` when buildable
  - remove temporary build artifacts you created

---

## 9. Reference files in this repository

Use these as concrete examples of the patterns described above:

| Reference                                                                          | Demonstrates                                                                                                                    |
| ---------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| [src/lib/shared/Runtime/Timer.luau](./src/lib/shared/Runtime/Timer.luau)           | Strict class module, `@class`/`@param` docs, typed `self` with dot method definitions, factory `Timer.new`                      |
| [src/lib/shared/Debug/Logger.luau](./src/lib/shared/Debug/Logger.luau)             | Exported types, `@private` methods, builder/configuration module, facades, structured template rendering                        |
| [src/client/Sounds/init.luau](./src/client/Sounds/init.luau)                       | `SoundChannel`/`SoundHandle` class pattern, fields types, cached lookups, local `RawLib` alias, bottom-level audio graph wiring |
| [src/lib/shared/Runtime/Steppers.luau](./src/lib/shared/Runtime/Steppers.luau)     | Shared API table, callback types, local signals, environment flag connections, profiling/yield checks                           |
| [src/lib/shared/Runtime/RawLib.luau](./src/lib/shared/Runtime/RawLib.luau)         | `--!optimize 2` + `--!nocheck` low-level exception and probe/fallback structure                                                 |
| [src/lib/shared/Replicated/Tween.luau](./src/lib/shared/Replicated/Tween.luau)     | `--!nocheck` interop module, realm branching, network adapter wiring, class proxy                                               |
| [src/client/Core/Keybind.luau](./src/client/Core/Keybind.luau)                     | Functional module, local state tables, callback dispatch, connections after functions, returned API                             |
| [src/client/Core/Player/Character.luau](./src/client/Core/Player/Character.luau)   | Exported callback type, contract `@error` docs, async dispatch, lifecycle connections at bottom                                 |
| [src/lib/shared/AssetPipeline/init.luau](./src/lib/shared/AssetPipeline/init.luau) | Utility module with local helpers, `@self` require, returned API table                                                          |
| [src/lib/shared/Debug/init.luau](./src/lib/shared/Debug/init.luau)                 | Shared barrel/logger setup using `@self`                                                                                        |
| [src/lib/shared/Runtime/init.luau](./src/lib/shared/Runtime/init.luau)             | Minimal barrel module                                                                                                           |
| [src/client/Front/Scale.luau](./src/client/Front/Scale.luau)                       | Side-effect module, observer cleanup functions, bottom-level connections, `return nil`                                          |
| [src/client/Front/TouchButtons.luau](./src/client/Front/TouchButtons.luau)         | Top-level UI construction, generated controls from config, connection before parent assignment                                  |
| [src/client/Sounds/Replication.luau](./src/client/Sounds/Replication.luau)         | Thin network replication adapter, generated `Net` usage, `return nil`                                                           |
| [src/config/Actions.luau](./src/config/Actions.luau)                               | Static config module, exported types, frozen return table                                                                       |
| [src/config/FFlags/Environment.luau](./src/config/FFlags/Environment.luau)         | Runtime flags backed by `Value` rather than static config tables                                                                |
| [src/config/Sound/SoundChannels.luau](./src/config/Sound/SoundChannels.luau)       | Recursive config shape with a small deterministic builder                                                                       |
| [src/config/Sound/SoundManifest.luau](./src/config/Sound/SoundManifest.luau)       | Nested static manifest and metadata-key conventions                                                                             |
| [src/loaders/client/init.client.luau](./src/loaders/client/init.client.luau)       | Client bootstrap, timeout helper, module load instrumentation, `xpcall(Startup, OnFail)`                                        |
| [src/loaders/server/init.server.luau](./src/loaders/server/init.server.luau)       | Server bootstrap, Scene discovery, `ServerStarted` attribute                                                                    |
| [src/router/init.blink](./src/router/init.blink)                                   | BlinkBlox output options/imports                                                                                                |
| [src/router/Sound.blink](./src/router/Sound.blink)                                 | Struct/event declaration order                                                                                                  |

### Existing baseline exceptions

The audit found these inconsistencies in existing source. Do not copy them
into new code, and do not mass-reformat them unless the task explicitly asks:

- Most authored modules use tabs, but `Mathf.luau`, `Stack.luau`,
  `Debug/init.luau`, several shared barrels, and parts of `Value.luau` use
  4-space indentation; `Value.luau` mixes both.
- Older modules use `PascalCase` for local helpers (`Keybind`, `Character`,
  loaders), while newer modules use `camelCase` (`Sounds`, `Runtime`,
  `Logger`). Follow the file for small edits; use `camelCase` for new files.
- `Tween.luau` defines colon methods without typed `self` and uses
  `--!nocheck`; newer strict classes use dot methods with explicit typed
  `self`.
- `TouchButtons.luau` returns `{}` even though it has no public API.
- Some legacy files have occasional semicolons, double blank lines, inconsistent
  type spacing (`x:: T`), or unfrozen static tables.
- Generated files (`Net.luau`, `assets.luau`) have their own style and must be
  left to their generators.

When in doubt, prefer the project's public utilities and the structure of the
nearest modern strict module, and keep changes focused on the file you were
asked to modify.
