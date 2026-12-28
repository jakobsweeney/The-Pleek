# OPTIMIZATION.md

AI and developer instructions for writing fast, direct, measurable Luau and
Roblox code in The-Pleek. Rewritten from the Roblox Luau Reference (Studio 733,
new type solver, August 2026) and the TNLØ optimization notes, filtered through
the project rules in [CLAUDE.md](./CLAUDE.md) and [NETWORK.md](./NETWORK.md).

This is an instruction reference, not a bag of tricks to apply blindly.

## How to use this file

1. Read [CLAUDE.md](./CLAUDE.md) first for project structure and ownership rules.
2. Read [NETWORK.md](./NETWORK.md) before changing replication or network payloads.
3. Read this file before touching hot loops, per-frame work, low-level runtime
   code, tables, `RawLib`, instance-heavy code, or serialization.
4. Always prefer: correctness and server authority -> readability and structure
   -> measured performance -> micro-optimization.
5. Every abstraction, allocation, lookup, and indirection must justify itself.
   Do not add a wrapper or layer "just in case".
6. Optimize only paths that profiling or benchmarks prove matter. Keep startup,
   config, and one-off code simple.
7. Optimize without changing behavior, error handling, types where practical,
   cleanup, or security boundaries. A behavior change is a bug.
8. Keep changes scoped. Never reformat or "clean up" low-level code you did not
   need to change.

### Status used in the source references

- **server + client** -- plain Luau or Roblox behavior available in the live game.
- **type-check only** -- compiled away; helps editor/CI, zero runtime cost.
- **server only** -- not available or not allowed on the client.
- **caveat** -- works, but Studio/live or platform differences matter.
- **pattern** -- a way of working, not an engine feature.

## Contents

|  #  | Section                                                                                        |
| :-: | ---------------------------------------------------------------------------------------------- |
|  0  | [Measuring first and local rules](#0-measuring-first-and-local-rules)                          |
|  1  | [Bindings, syntax, and direct codegen](#1-bindings-syntax-and-direct-codegen)                  |
|  2  | [Type-level optimization](#2-type-level-optimization)                                          |
|  3  | [Directives and native compilation](#3-directives-and-native-compilation)                      |
|  4  | [Instance access, methods, and RawLib](#4-instance-access-methods-and-rawlib)                  |
|  5  | [Tables from the inside](#5-tables-from-the-inside)                                            |
|  6  | [bit32, buffers, and network optimization](#6-bit32-buffers-and-network-optimization)          |
|  7  | [Closures, coroutines, errors, and task](#7-closures-coroutines-errors-and-task)               |
|  8  | [Engine semantics, clocks, lifecycle, and data](#8-engine-semantics-clocks-lifecycle-and-data) |
|  9  | [Memory, profiling, limits, and benchmarks](#9-memory-profiling-limits-and-benchmarks)         |
| 10  | [Project-specific rules for The-Pleek](#10-project-specific-rules-for-the-pleek)               |
| 11  | [Verification checklist and anti-patterns](#11-verification-checklist-and-anti-patterns)       |
| 12  | [Quick reference and sources](#12-quick-reference-and-sources)                                 |

---

## 0. Measuring first and local rules

- **Profile before optimizing.** Use the MicroProfiler, `debug.profilebegin` /
  `debug.profileend`, and `debug.setmemorycategory`. The MicroProfiler and memory
  categories also work in the live client.
- **Measure with `os.clock()`.** It has the precision for microbenchmarks.
  `os.time()` is whole Unix seconds, `tick()` is deprecated, and
  `workspace:GetServerTimeNow()` is for synchronized simulation/network time.
- **Warm up, then measure enough iterations.** A single call is noise. Record
  before/after numbers and keep benchmark code out of the shipped tree.
- **Studio is not the live client.** Published games already compile at
  optimization level 2, so `--!optimize 2` only changes Studio behavior.
  `--!native` is officially server-side and Studio compiles LocalScripts
  natively anyway, so Studio timings can lie about the client. Measure the code
  you actually ship.
- **Preserve error semantics and cleanup.** Do not hide errors with naked
  `pcall` in hot paths; do not trade connection/player cleanup for speed.
- **A type error is not a compile error.** Scripts still compile and run with
  type errors. Exhaustiveness checks, invalid property names, and strict API
  boundaries only protect you if CI or tooling actually fails on them.

### Rules for hot paths

- Cache repeated table lookups inside hot loops when the table cannot change
  during the loop:

  ```lua
  -- Repeated nested lookup in a loop
  for _, entity in entities do
  	update(entity, entity.state.health, entity.state.maxHealth)
  end

  -- Cache the inner table once per iteration
  for _, entity in entities do
  	local state = entity.state
  	update(entity, state.health, state.maxHealth)
  end
  ```

- **Do not hoist global math/string library functions into locals for speed.**
  `math.sqrt`, `table.insert`, and similar globals are resolved through imports
  and fastcalls in Luau. A local alias of `math.sqrt` does not beat `math.sqrt`.
- **Never use `getfenv` or `setfenv`.** They mark the whole script's environment
  impure and disable global/import/fastcall optimizations for the entire file.
  There is no optimization reason to keep them.
- Do not use `_G` or `shared` for game state. Server and client are separate VMs,
  values are untyped, and nobody owns the writes. Use ModuleScripts.
- Prefer `task.spawn`, `task.defer`, `task.delay`, `task.wait`, and `task.cancel`
  over legacy `spawn`, `delay`, and `wait`.
- Avoid per-frame `Instance.new`, `Destroy`, temporary tables, temporary
  closures, string builders, and repeated descendant searches. Reuse, pool,
  cache, or batch instead.

---

## 1. Bindings, syntax, and direct codegen

> Most of this section is **server + client** Luau. It describes what the
> compiler actually emits, not a reason to obfuscate readable code.

### 1.1 `const` and `local`

Luau has `const` bindings next to `local`. A `const` cannot be rebound or compound
assigned. It is a safety feature, not a runtime speed feature: Luau's multi-pass
compiler already knows whether a local is ever rewritten.

```lua
const MAX_PLAYERS = 10
const SPAWN_RATE: number = 2.5

-- ERROR: cannot rebind
-- MAX_PLAYERS = 20

const config = { speed = 16 }
-- ERROR: cannot rebind the binding
-- config = {}
config.speed = 100 -- OK: contents are not protected
```

- Use `const` for values that are never rebound (services, required modules,
  constants) and `local` only where rebinding is real, **when the tooling
  supports `const`**.
- Older StyLua, Selene, and luau-lsp versions may not parse `const`. The project
  currently uses `local` throughout; do not mass-rewrite code for `const` unless
  updating tooling is part of the task.
- For runtime immutability use `table.freeze`, not `const`. `table.freeze` is
  shallow; freeze nested tables separately when needed.
- Luau does not use Lua 5.4's `local x <const> = 0` syntax.

### 1.2 Strings: `..`, interpolation, `table.concat`

- A chain of `..` compiles to a single `CONCAT` instruction over a register
  range. In hot loops, `..` is cheaper than both interpolation and
  `string.format`.
- String interpolation (backticks) is lowered to a format call under the hood:
  ```lua
  print(`Player {name} is level {level}`)
  ```
  Use it for readability in cold code, logs, and errors. Do not use it in a hot
  loop when direct concatenation works.
- For many pieces, build a reusable array and call `table.concat` once instead
  of repeated `..=`:
  ```lua
  local parts = table.create(count)
  for i = 1, count do
  	parts[i] = tostring(i)
  end
  local result = table.concat(parts)
  ```
- `table.concat` accepts a separator. Prefer it over manual separator strings.
- When searching for literal user input, use `string.find(text, needle, 1, true)`
  (plain mode). Patterns are slower and user input can contain pattern magic.
  Escape patterns when pattern matching is actually required:
  ```lua
  local function escapePattern(s: string): string
  	return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%1"))
  end
  ```
- For display-name truncation, use `utf8.len` and `utf8.offset`; `string.sub`
  operates on bytes and can split a multi-byte character.

### 1.3 Math and branch hot paths

- **Floor with `//`:** `math.floor(value)` calls a fastcall; `value // 1` uses
  the floor-division instruction and is faster in interpreted code:
  ```lua
  local index = value // 1
  ```
  Prefer `math.floor` outside hot paths if it reads better. `//` rounds down
  for negative values too (`-7 // 2` is `-4`).
- **NaN in a branch:** `value ~= value` is a single compare-and-branch, while
  `math.isnan(value)` is a fastcall. In a tight branch, use the self-compare:
  ```lua
  if value ~= value then
  	return
  end
  ```
  Assigning the result (`local bad = math.isnan(value)`) or checking outside a
  hot loop is fine and reads better.
- At untrusted or deserialized boundaries use `math.isfinite(value)`; an
  infinite value breaks position math just as badly as a NaN. Use
  `math.isinf(value)` when you specifically need infinity rather than `value ==
math.huge or value == -math.huge` in a hot path.
- **Do not localize `math.*` globals for speed.** `local sqrt = math.sqrt` is
  not a win in Luau; imports and fastcalls already specialize builtins.
- `bit32` operations are fast for flags and masks; see section 6.
- Use `Random.new(seed)` for a deterministic stream; reuse one `Random` object
  rather than constructing one in a loop. Use `math.random` for non-critical
  randomness.

### 1.4 Syntax that reduces work

- **Compound assignment** evaluates the left side once:
  ```lua
  x += 1
  table[index()] += 1 -- index() runs once, not twice
  ```
  Supported operators: `+=`, `-=`, `*=`, `/=`, `//=`, `%=`, `^=`, `..=`.
- **`continue`** skips iterations without restructuring a loop:
  ```lua
  for i = 1, 10 do
  	if i % 2 == 0 then
  		continue
  	end
  	process(i)
  end
  ```
- **If-then-else expressions** avoid temporary mutation:
  ```lua
  local status = if health > 50 then "healthy" else "hurt"
  ```
  `else` is mandatory; it is an expression, not a statement.
- **Generalized iteration** (`for k, v in t do`) is the recommended form. Its
  performance is comparable to `pairs`/`ipairs`; this is readability, not a
  speed trick, and it does not work on varargs. Use `ipairs` if you specifically
  need "stop at first nil" semantics.
- **`#t` in a numeric `for` bound is evaluated once**, before the first
  iteration. `for i = 1, #list do` does not need a cached length. Luau also
  caches table lengths internally for normal table operations.
- Numeric and binary literals can include underscores:
  ```lua
  const MAX_COINS = 1_000_000
  const FLAGS = 0b0000_1010
  ```

### 1.5 Varargs, multiple returns, and recursion

- **Never iterate varargs directly:**

  ```lua
  -- WRONG: for _, v in ... do takes the first 3 varargs as iterator/state/control
  ```

  Use one of:

  ```lua
  local args = table.pack(...)
  for i = 1, args.n do
  	process(args[i])
  end

  for i = 1, select("#", ...) do
  	process((select(i, ...)))
  end
  ```

  `select("#", ...)` counts trailing nils; `#{...}` and `ipairs` do not.

- `select(-1, ...)` gets the last argument; `select(-2, ...)` gets the last two.
  `select` does not allocate a table.
- To preserve trailing nils through `table.pack`, unpack with the stored count:
  `table.unpack(packed, 1, packed.n)`.
- Multiple returns are truncated unless the call is the final expression in a
  list or assignment. Parentheses always truncate:

  ```lua
  local function two() return 1, 2 end

  print((two()))        -- 1
  local t = { two(), 3 } -- {1, 3}
  local t2 = { 3, two() } -- {3, 1, 2}
  ```

  Be careful with `table.insert(t, returnsManyValues())`.

- **Luau has no tail-call optimization.** Deep recursion overflows the stack.
  Use a loop or an explicit stack:

  ```lua
  local function walk(root: Instance, visit: (Instance) -> ())
  	local stack = { root }
  	local top = 1

  	while top > 0 do
  		local current = stack[top]
  		stack[top] = nil
  		top -= 1

  		visit(current)
  		for _, child in current:GetChildren() do
  			top += 1
  			stack[top] = child
  		end
  	end
  end
  ```

### 1.6 Number precision and identifiers

Luau has one number type, a 64-bit double. Integers are exact only up to `2^53`:

```lua
print(2^53)     -- 9007199254740992
print(2^53 + 1) -- 9007199254740992 (precision loss)
```

- Roblox `UserId`s are below `2^53`, so they are safe as Luau numbers, **not** in
  `bit32` operations or `buffer.writeu32`. Use `buffer.writef64` or store them as
  strings when crossing HTTP/JSON.
- Hashes, nanosecond timestamps, and external 64-bit IDs need care. Do not pack
  them into 32-bit fields; split fields or keep them as strings.
- `tonumber(value, base)` handles bases 2 through 36. `gsub` returns two values,
  so wrap it before passing to `tonumber`:
  ```lua
  local value = assert(tonumber(("ff"):match("^#?(%x+)$") or "", 16))
  ```
- `math.random` and `Random` are not suitable for security; never use them for
  anti-cheat secrets or tokens.

---

## 2. Type-level optimization

> **type-check only** -- all of section 2 is erased at runtime. It costs zero
> performance and is the cheapest optimization available: catch mistakes and
> produce specialized call signatures before the game runs.

The project uses the new type solver and `--!strict` where practical (see
`RawLib.luau` for the intentional `--!nocheck` exception).

### 2.1 Annotations, generics, and compile-time contracts

- Use annotations for public module APIs and hot functions. They document types
  and let Luau validate calls without runtime checks.
- Use generics for containers and transforms instead of `any`:
  ```lua
  local function map<T, U>(list: { T }, transform: (T) -> U): { U }
  	local out = table.create(#list)
  	for i, value in list do
  		out[i] = transform(value)
  	end
  	return out
  end
  ```
- Use function types and aliases for callbacks:
  ```lua
  type StepCallback = (dt: number) -> ()
  type Result<T, E> =
  	{ success: true, value: T }
  	| { success: false, error: E }
  ```
- Prefer `unknown` for untrusted input over `any`: `unknown` must be narrowed
  before use; `any` disables checking.
- `assert` returns its arguments and narrows in strict mode:
  ```lua
  local part = assert(workspace:FindFirstChild("Spawn"), "Spawn missing")
  local humanoid = assert(part:FindFirstChildOfClass("Humanoid"), "Humanoid missing")
  ```
- `read` fields and write-only fields are type-check-only. For runtime
  immutability use `table.freeze` (and `table.isfrozen`, lowercase `f`).
- Branded types (`number & { __brand: "UserId" }`) collapse to `never` in Luau.
  Do not use TypeScript branding; use named parameters, boundary validation, or
  an explicit wrapper table if two IDs must be distinct.
- OOP with inferred `typeof(Constructor.new(...))` is convenient internally.
  For public classes, write the public read-only surface by hand if internal
  fields should not be part of the API.

### 2.2 Singletons, tagged unions, `never`, and `keyof`

- Singleton string/number literals catch typos and make tagged unions narrow:

  ```lua
  type Packet =
  	{ kind: "move", x: number, y: number }
  	| { kind: "shoot", targetId: number }
  	| { kind: "reload" }

  local function assertNever(value: never): never
  	error(`Unhandled variant: {value}`)
  end

  local function handle(packet: Packet)
  	if packet.kind == "move" then
  		move(packet.x, packet.y)
  	elseif packet.kind == "shoot" then
  		shoot(packet.targetId)
  	elseif packet.kind == "reload" then
  		reload()
  	else
  		assertNever(packet)
  	end
  end
  ```

  Adding a variant later without updating `handle` produces a type error. Make
  CI fail on type errors, because the script still runs otherwise.

- **Enum tables should use `keyof<typeof(Table)>`:**

  ```lua
  local GameState = table.freeze({
  	Lobby = "Lobby",
  	Loading = "Loading",
  	Playing = "Playing",
  	Ended = "Ended",
  })

  export type GameStateValue = keyof<typeof(GameState)>
  -- "Lobby" | "Loading" | "Playing" | "Ended"
  ```

  `typeof(GameState.Lobby)` widens to `string`; it does not give the literal
  union. Use a union of string singletons directly when no runtime table is
  needed.

- Result-style unions need a discriminant tag. `{ ok: T } | { err: E }` does not
  narrow because `.ok` cannot be read on the `err` variant. Use
  `{ success: true, value: T } | { success: false, error: E }`.
- `never` in the `else` branch gives exhaustiveness checking for tagged unions.
- `typeof` works in type context on values and functions; `keyof` and `index`
  are built-in type functions for keys and member lookup:
  - `index<Player, "Kick">` is the type of `Kick`.
  - `index<DataModel, "GetService">` is the type of `GetService`.
  - `keyof<typeof(t)>` is the union of `t`'s keys.

### 2.3 Type functions for typed raw property access

`type function` runs only in the type checker. It can build a union of valid
property names from the instance hierarchy and resolve the property's actual
type. This restores IntelliSense and compile-time validation when using the raw
property getter/setter from section 4. It requires the new type solver and is
optional; keep it in a small dedicated module if adopted.

```lua
--!strict
-- Example only: adapt and verify under the project's current type solver.

type _Instance = Instance

type function Properties(ins: type)
	if not ins:issubtypeof(_Instance) then
		error("Has to be an Instance")
	end

	local union: type = types.singleton("Name")
	local current = ins
	while current do
		for property in current:properties() do
			union = types.unionof(union, property)
		end
		current = current:readparent()
	end
	return union
end

type function InstanceIndex(ins: type, key: type)
	if not ins:issubtypeof(_Instance) then
		error("Has to be an Instance")
	end
	if not key:is("singleton") then
		return types.singleton("Name")
	end
	local literal = key:value() :: string
	if type(literal) ~= "string" then
		error("Has to be a string")
	end
	local current = ins
	while current do
		for property in current:properties() do
			if property == key then
				return property
			end
		end
		current = current:readparent()
	end
	return types.singleton("Name")
end

type function InstanceIndexFinale(key: type, sentinel: type, resolved: type)
	if key ~= sentinel then
		return types.any -- dynamic/non-literal names fall back to any
	end
	return resolved
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Runtime = require(ReplicatedStorage.Util.Runtime)
local rawGet = Runtime.RawLib.instance_index
local rawSet = Runtime.RawLib.instance_newindex

local GetProperty = (rawGet :: any) :: typeof(function<T, P>(
	instance: T,
	property: P & Properties<T>
): InstanceIndexFinale<P, InstanceIndex<T, P>, index<T, InstanceIndex<T, P>>>
	return nil :: any
end)

local SetProperty = (rawSet :: any) :: typeof(function<T, P>(
	instance: T,
	property: P & Properties<T>,
	value: InstanceIndexFinale<P, InstanceIndex<T, P>, index<T, InstanceIndex<T, P>>>
): ()
	return
end)
```

Usage:

```lua
local name = GetProperty(game, "Name") -- string, with autocomplete
SetProperty(game, "Name", "NewName")   -- checks value type against Name

local GetService = GetProperty(game, "GetService")
local services = GetService(game, "ReplicatedStorage") :: ReplicatedStorage

-- Repeated method lookup: cache the bound function once
local Destroy = game.Destroy
Destroy(part)
```

Rules for this pattern:

- The type function has **zero runtime cost**; the actual call is the captured
  native index/newindex function.
- `GetProperty`/`SetProperty` are still subject to Roblox property validation.
  Invalid names, read-only properties, and wrong value types can still throw.
- Property-name strings from clients are never trusted. Validate them at the
  boundary; the type checker only analyzes static code.
- In benchmarks from the reference: cached property getters can be **slower**
  than normal indexing without native compilation, while setters are roughly
  equal; both gain when native compilation is enabled. Do not replace all
  indexing blindly. Use the raw wrappers in measured hot paths, especially in
  `--!native` server code.
- Cached method calls (`Destroy(part)`, `GetService(game, ...)`) are useful
  regardless of `--!native` because they remove repeated method lookup.
- If the project's toolchain or solver rejects a construct, keep the standard
  `RawLib.instance_index` alias pattern from section 4 and avoid fighting the
  type system.

---

## 3. Directives and native compilation

> **Caveats apply.** `--!strict`, `--!nonstrict`, and `--!nocheck` are analysis
> only. Published games already compile at optimization level 2, so
> `--!optimize 2` changes Studio behavior only. `--!native` is documented as
> server-side; there are reports of it on Android clients but no guarantee.
> Studio compiles LocalScripts natively either way.

Script directives must be the first lines of the file:

```lua
--!strict      -- full type checking
--!nonstrict   -- lighter checking
--!nocheck     -- no checking (use only for low-level modules such as RawLib)
--!native      -- compile computationally heavy code to machine code
--!optimize 2  -- Studio-only optimization level; published games already use 2
```

- **Project convention:** start game modules with `--!strict` unless strict mode
  is intentionally incompatible. `src/lib/shared/Runtime/RawLib.luau` is the
  known intentional exception (`--!nocheck`, `--!optimize 2`).
- **Do not add `--!optimize 2` to normal game modules** as a performance fix.
  It does nothing in published games; it only masks Studio timing differences.
- **`--!native` only pays off for CPU-heavy server loops**: math, procedural
  generation, pathfinding-adjacent inner loops, image/data processing,
  compression, physics-like simulation. It costs startup compile time.
- **Do not use `--!native` for event-driven code** that waits on DataStore,
  remotes, or UI updates. It buys nothing there.
- Native compilation is **not recursive** into nested functions. Mark hot inner
  functions too, or use function-level attributes:
  ```lua
  @native
  local function outer(n: number)
  	@native
  	local function inner(x: number)
  		return x * x
  	end
  	return inner(n)
  end
  ```
  Attributes also support `@deprecated` and parameterized forms:
  ```lua
  @[deprecated { use = "Network.send()", reason = "Old API is not type-safe" }]
  local function sendData() end
  ```
- **Studio benchmarks cannot validate client `--!native`.** Test the live client
  where possible and use `--!native` where documented/measurable.
- Optimization level 2 and native compilation do not fix algorithmic problems.
  Fix allocations, data structures, and network traffic first.

---

## 4. Instance access, methods, and RawLib

Roblox property and method access goes through Luau's C++ bridge/metamethod
dispatch. Most code should use normal syntax; in measured hot paths, capture the
native function once and call it directly.

### 4.1 What the bridge costs

```lua
-- Every access resolves through dynamic indexing / dispatch
instance["Parent"] = workspace
local parent = instance["Parent"]
instance:Destroy()
```

Alternatives:

- Direct cached property functions (`GetProperty`/`SetProperty` from section
  2.3), which validate property names and types at analysis time.
- Cached instance methods (`local Destroy = game.Destroy`), which avoid repeated
  method lookup.
- `RawLib` raw operators (`instance_newindex`, `vector3_add`, `cframe_mul`,
  etc.) in numeric/property-heavy loops.

Important measured nuance from the reference:

- Raw/cached property **getters** can be slower than normal indexing without
  native code, and roughly break even with native.
- Raw/cached property **setters** are roughly equal without native and faster
  with native.
- Cached **methods** avoid lookup and help whether or not native is enabled.
- None of these bypass Roblox validation, replication cost, allocation, or
  security. Benchmark the actual access pattern in the actual compilation mode.

### 4.2 Caching instance methods

Instance methods are functions that take the instance as `self`. Cache the
function once at module load (or lazily on first use) and call it with dot
syntax:

```lua
local Destroy = game.Destroy
local GetService = game.GetService
local FindFirstChild = game.FindFirstChild

Destroy(part)
local ReplicatedStorage = GetService(game, "ReplicatedStorage") :: ReplicatedStorage
local child = FindFirstChild(workspace, "Spawn")
```

For a single hot method that is not needed until called, self-replacing cache:

```lua
local Kick: index<Player, "Kick">

Kick = function(player: Player, message: string?)
	local cached = player.Kick
	Kick = cached
	cached(player, message)
end :: typeof(Kick)
```

- Call the cached function with the receiver as the first argument. Do not mix
  colon and dot calls on cached functions.
- Cache methods on the correct class/type. `FindFirstChild` is an `Instance`
  method; `Raycast` is a `Workspace` method; `Kick` is a `Player` method.
- Do not cache an instance you do not own or hold beyond its lifetime (see weak
  tables and cleanup in section 5).
- Cache `GetService` once and service references at module load, never inside a
  frame loop.

### 4.3 RawLib: probing and fallback contract

`src/lib/shared/Runtime/RawLib.luau` captures the native functions behind
property access and math operators once at module load. It is intentionally
`--!nocheck` and `--!optimize 2`.

```lua
local function returnFunc()
	local returnV = debug.info(2, "f")
	if returnV == error then
		return nil
	end
	return returnV
end

local function index(tbl: any, key: string): any
	return tbl[key]
end

local function newIndex(tbl: any, key: string, value: any): ()
	tbl[key] = value
end

local function getRaw(func: (...any) -> any, ...): RawFunction
	local ok, raw = xpcall(func, returnFunc, ...)

	if raw then
		return raw
	end

	warn("Raw call unavailable")
	return func
end
```

How it works:

- A tiny Luau function performs the operation on a valid engine value with an
  invalid key/argument. The native operation errors.
- `xpcall` runs the error handler before stack unwinding. The handler calls
  `debug.info(2, "f")` on the error frame to capture the native function that
  raised the error.
- If the capture fails or returns Lua `error`, the entry warns and falls back to
  the normal Luau function. Callers do not branch per call.
- **Do not replace this with plain `pcall`, remove `returnFunc`, or assume the
  probe works outside Roblox.** The exact probe pattern and warning fallback are
  part of the contract.

### 4.4 Available raw operations

Call raw functions with dot syntax and pass the receiver as the first argument.
The operations live in `Runtime.RawLib`:

| Group          | Raw keys                                                                    |
| -------------- | --------------------------------------------------------------------------- |
| Instance       | `instance_index`, `instance_newindex`                                       |
| CFrame         | `cframe_index`, `cframe_add`, `cframe_sub`, `cframe_mul`                    |
| Vector2        | `vector2_index`, `vector2_add`, `vector2_sub`, `vector2_mul`, `vector2_div` |
| Vector3        | `vector3_index`, `vector3_add`, `vector3_sub`, `vector3_mul`, `vector3_div` |
| UDim           | `udim_index`, `udim_add`, `udim_sub`                                        |
| UDim2          | `udim2_index`, `udim2_add`, `udim2_sub`                                     |
| RaycastParams  | `raycastparams_index`, `raycastparams_newindex`                             |
| Value indexers | `rect_index`, `color3_index`, `brickcolor_index`                            |

There are no raw `vector` operators because `vector` is a VM primitive with its
own library (section 4.7).

Require it through the Runtime barrel and alias raw calls locally:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Runtime = require(ReplicatedStorage.Util.Runtime)

local getProperty = Runtime.RawLib.instance_index
local setProperty = Runtime.RawLib.instance_newindex
local cframeMul = Runtime.RawLib.cframe_mul
local vectorAdd = Runtime.RawLib.vector3_add
```

Batch-create an instance, parenting last:

```lua
local function create(
	className: string,
	properties: { [string]: any },
	parent: Instance?
): Instance
	local instance = Instance.new(className)
	for key, value in properties do
		setProperty(instance, key, value)
	end
	setProperty(instance, "Parent", parent)
	return instance
end
```

Math-heavy loop:

```lua
local function moveMany(parts: { BasePart }, offset: Vector3)
	for _, part in parts do
		setProperty(part, "Position", vectorAdd(part.Position, offset))
	end
end

local function transformMany(parts: { BasePart }, delta: CFrame)
	for _, part in parts do
		setProperty(part, "CFrame", cframeMul(delta, part.CFrame))
	end
end
```

`src/client/Sounds/init.luau` uses a local `setProperty = RawLib.instance_newindex`
alias for repeated writes and its creation helper. Follow that pattern instead
of looking up `Runtime.RawLib.instance_newindex` repeatedly inside a loop.

### 4.5 RawLib rules and extending it

- **Only use raw calls in measured hot paths.** They remove dispatch overhead
  per call; they do not remove property validation, replication, allocation, or
  security checks.
- **Raw calls still validate.** Invalid property names, read-only properties,
  and wrong values throw just like normal access.
- **Errors propagate.** Do not wrap every raw call in `pcall` inside a hot loop.
  Validate untrusted keys/values before the loop.
- **Trusted keys only.** Config/preset property names are acceptable; client
  input is not. Validate property names at the network boundary first.
- **Scope the `any`.** Keep raw functions in local aliases; keep the surrounding
  module `--!strict` and comment why the raw path exists.
- **No re-probing at runtime.** The fallback is chosen at module load. Callers
  just invoke the alias.
- **Do not duplicate capture logic in gameplay modules.** Add new operations to
  `RawLib.luau` once with a probe/fallback, and benchmark before/after.
- **Preserve dot-call semantics.** Raw functions are table fields, not methods.
  Methods obtained from `instance_index` are unbound and require the receiver as
  the first argument.
- **Raw calls and `--!native`:** property get/set wrappers benefit most when
  compiled natively; raw vector/cframe operators are most useful in interpreted
  math loops as well. Measure both modes you actually ship.

Adding a raw operation:

1. Add a small probe using the existing helper/`returnFunc` pattern.
2. Pass a valid representative value plus an invalid argument that forces the
   native operation to error.
3. Keep the `warn` + fallback path.
4. Keep the entry typed as `any`; keep `RawLib.luau` `--!nocheck`.
5. Test error behavior and benchmark before/after.

### 4.6 Roblox instance hot-path practices

- **Parent last.** Configure an instance fully before assigning `Parent`.
  `Instance.new("Part", workspace)` replicates/signals every property change
  against a live tree. Use `Instance.new(className)`, set properties, then set
  `Parent` last (or use a raw helper that does this).
- **Cache services, modules, and stable references at module load.** Never call
  `game:GetService` or walk the same path inside a frame loop.
- **Avoid polling.** Use signals (`GetPropertyChangedSignal`, `CharacterAdded`,
  `ChildAdded`, `CollectionService` signals) instead of scanning every frame.
- **Use `GetPropertyChangedSignal("Position")`, not `.Changed`.** `.Changed` gives
  different arguments for ValueObjects and fires for every property. The
  specific signal is cheaper and consistent.
- **Client waits need timeouts:**
  ```lua
  local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
  if not remotes then
  	error("Remotes missing after 10 seconds")
  end
  ```
  On the server, `WaitForChild` is almost never required. On the client, an
  infinite `WaitForChild` is a common silent startup stall.
- Know the lookup methods:
  - `FindFirstChild(name, recursive?)`
  - `FindFirstChildOfClass(className)` -- exact class only
  - `FindFirstChildWhichIsA(className)` -- includes subclasses
  - `FindFirstAncestorOfClass` / `FindFirstAncestorWhichIsA`
- **Attributes** replicate from server to client and are typed via
  `GetAttribute`/`SetAttribute` (cast or validate the result). Avoid ValueObject
  spam for config/state that attributes express cleanly.
- **Tags:** `instance:AddTag("Damageable")`, `HasTag`, `GetTags`, `RemoveTag` are
  faster than CollectionService calls. Use `CollectionService:GetTagged` and
  `GetInstanceAddedSignal`/`GetInstanceRemovedSignal` when you need the global
  registry or lifecycle signals.
- **Reuse query params.** Create `RaycastParams`/`OverlapParams` once per system
  and mutate filters (`AddToFilter`, `FilterDescendantsInstances`) instead of
  allocating params per cast. Set `OverlapParams.MaxParts` to bound query
  results. `RaycastParams` also supports `RespectCanCollide`,
  `CollisionGroup`, and `IgnoreWater`.
- **Use the right RunService phase.** Per frame ordering:
  - `PreRender` -- just before rendering (client)
  - `PreAnimation` -- before animation evaluation (client)
  - `PreSimulation` -- before physics (both)
  - `PostSimulation` -- after physics (both)
  - `BindToRenderStep` with `Enum.RenderPriority` when ordering relative to
    camera/input matters (`First=0`, `Input=100`, `Camera=200`,
    `Character=300`, `Last=2000`).
    Prefer existing `Stepper.Renderstep` / `Stepper.Heartbeat` in project code so
    timescale, profiling flags, and yield checks remain consistent.
- **Batch work in one system loop.** Do not create one `task.spawn` or one
  `RunService` connection per entity. Update all entities in one stepper.
- **Pool temporary objects.** Reuse projectiles, particles, hitboxes, effect
  models, and UI rows. Reset and return to a pool rather than `Destroy` +
  `Instance.new` churn.
- **Preload before showing.** Use `ContentProvider:PreloadAsync` for decals,
  sounds, and images that must appear immediately.
- **Parent/cleanup lifetimes explicitly.** Use `Maid` or instance-destruction
  hooks; disconnect per-player connections on removal.

### 4.7 Allocation-free constants and the `vector` library

- `Vector3` is a native value type in Luau: `Vector3.new(0, 0, 0)` does not
  allocate a userdata, and `Vector3.zero`, `Vector3.one`, `Vector3.xAxis`,
  `Vector3.yAxis`, `Vector3.zAxis` are readability wins.
- `CFrame`, `Vector2`, and `Color3` are still userdata in Roblox: every `.new`
  allocates. Reuse `CFrame.identity`, `Vector2.zero`, `Vector2.one`, and cached
  `Color3` values in hot loops.
- The Luau `vector` library is a VM primitive: no allocation and no GC work.
  Use it for hot math (raymarching, physics-like loops, procedural work) and
  convert/cast at the Roblox API boundary:

  ```lua
  local v = vector.create(1, 2, 3)

  vector.magnitude(v)
  vector.normalize(v)
  vector.cross(a, b)
  vector.dot(a, b)
  vector.angle(a, b)
  vector.floor(v)
  vector.abs(v)
  vector.max(a, b)
  ```

  Available constants: `vector.zero`, `vector.one`. Components are lowercase
  (`v.x`, `v.y`, `v.z`) and immutable. `typeof(vector.create(1, 2, 3))` is
  `"Vector3"` at runtime, but the strict type checker may not treat `vector` and
  `Vector3` as interchangeable:

  ```lua
  part.Position = vector.create(x, y, z) :: any
  ```

  Use `vector` inside pure math and `Vector3` when calling Roblox APIs.

- Cache `CFrame`/`Vector3` constants used every frame; do not recompute or
  reconstruct them per entity when a shared value works.
- `Random.new(seed)` is a userdata object; create one per system, not per call.

---

## 5. Tables from the inside

Tables are the main allocation and data-structure cost in Luau gameplay code.
The biggest wins come from less allocation, keeping arrays in the array part,
and avoiding repeated hash lookups.

### 5.1 Array part versus hash part

Every Luau table has an array part (consecutive integer keys starting at 1) and
a hash part (everything else). Array access is compact and fast; hash access is
more expensive and uses more memory.

```lua
const fast = { 1, 2, 3 }              -- array part
const holey = { [1] = 1, [3] = 3 }    -- hole at 2, partly hash
const mixed = { 1, 2, name = "x" }    -- both parts
```

- Prefer contiguous, 1-based arrays for lists.
- Fill arrays upward from 1. Never start by writing a high index:

  ```lua
  -- Anti-pattern: no array part reserved, entries go to hash
  local t = {}
  t[1000] = "x"
  t[999] = "y"

  -- Better: reserve, or build in order
  local t2 = table.create(1000)
  ```

- Use `table.create(count)` when the final size or an upper bound is known.
  `table.create(count, value)` fills it immediately if needed.
- Use `table.move(source, first, last, target, destination)` for bulk
  shifts/copies instead of Luau loops.
- Do not assume dictionary iteration order. Use an array if order matters.
- **NaN cannot be a table key.** `t[0 / 0] = 1` throws. Validate computed keys
  at boundaries; `value ~= value` or `math.isfinite(value)` catches it.
- **Removing keys:** writing `t[k] = nil` removes the key. Avoid doing this
  repeatedly for hot membership maps when a separate generation counter or
  reuse strategy is simpler; do not leave tables sparse unless intentional.

### 5.2 Reuse: `table.clear`, `table.clone`, `table.freeze`

```lua
-- Allocates a new table; old table becomes GC work
buffer = {}

-- Reuses capacity; no allocation
table.clear(buffer)
```

- Use `table.clear(t)` in per-frame/per-heartbeat buffers instead of assigning
  `{}`. **`table.clear` keeps the reserved capacity.** A table that once held
  10,000 entries keeps that memory reserved; do not clear a huge table into a
  long-lived empty state unless that is intended.
- Use `table.clone(t)` for a shallow copy instead of writing a copy loop.
- `table.freeze(t)` makes a table read-only at runtime; `table.isfrozen(t)`
  checks it (lowercase `f`). Freeze static config/constant tables where
  practical.
- `table.freeze` is shallow. Freeze nested tables individually during startup:
  ```lua
  local function deepFreeze<T>(t: T & {}): T
  	for _, value in t :: any do
  		if type(value) == "table" and not table.isfrozen(value) then
  			deepFreeze(value)
  		end
  	end
  	return table.freeze(t)
  end
  ```
- Avoid creating a metatable-based read-only wrapper in hot paths;
  `table.freeze` is faster and simpler. `__newindex` read-only proxies are only
  useful when writes need custom behavior/logging.
- Never create temporary tables in per-frame loops. Keep one reusable table per
  system and clear it; if you need snapshots, clone or pool explicitly.

### 5.3 Length, empty checks, and holes

`#t` is a **border**, not a guaranteed count, when a table has holes:

```lua
const t = { 1, 2, 3 }
t[5] = 5
print(#t) -- may return 3 or 5; both are valid borders
```

- If holes are possible, track an explicit count:
  ```lua
  export type List<T> = { items: { T }, count: number }
  ```
- `table.pack(...)` stores `.n` including trailing nils. Restore with
  `table.unpack(packed, 1, packed.n)`.
- Check if a dictionary is empty with `next(t) == nil`. `#dictionary == 0` is
  wrong for string-keyed tables (and misleading for mixed tables):
  ```lua
  if next(dictionary) == nil then
  	-- empty
  end
  ```
- `table.find` is linear. For repeated membership checks in hot paths, build a
  set/map:
  ```lua
  local seen = {}
  if seen[id] then
  	return
  end
  seen[id] = true
  ```
- `table.find(list, value, fromIndex)` starts at `fromIndex` when needed.
- For ordered work, sort using `table.sort(list, comparator)`. Avoid sorting
  inside per-frame loops; cache sorted results or mark dirty and rebuild only
  when data changes.

### 5.4 Removing elements and iterating while mutating

- **Backward removal** preserves order:
  ```lua
  for i = #list, 1, -1 do
  	if shouldRemove(list[i]) then
  		table.remove(list, i)
  	end
  end
  ```
- **Never mutate a list forward while iterating over it.** The numeric `for`
  limit was captured before the loop, so removing shifts elements and skips the
  next one.
- **Swap-remove** for unordered lists (particles, bullets, enemies, pooled
  items) is O(1) instead of `table.remove`'s O(n) shift:
  ```lua
  local function swapRemove<T>(list: { T }, index: number): T?
  	local n = #list
  	local removed = list[index]
  	list[index] = list[n]
  	list[n] = nil
  	return removed
  end
  ```
  `table.remove(list)` at the end is already O(1); use swap-remove only when
  removing an arbitrary index and order does not matter.
- Numeric `for i = 1, #list do` evaluates the limit once. Caching `#list` in a
  local before the loop is not needed. If the loop can grow the list, use a
  separate captured/incrementing index intentionally.

### 5.5 Sets, weak tables, memoization, and pooling

- **Weak caches** let instances be collected while cached:
  ```lua
  local instanceCache = setmetatable({}, { __mode = "k" })
  ```
  Modes: `"k"` weak keys, `"v"` weak values, `"kv"` both. Add `"s"` (`"ks"`,
  `"vs"`, `"kvs"`) to allow the GC to shrink an emptied weak table; without it,
  a cache that once held thousands of entries keeps that capacity.
- Still clean per-player state on `Players.PlayerRemoving`. Weak tables do not
  fix wrong lifetimes or keys that remain strongly referenced elsewhere.
- **Memoization** is fine for pure, bounded work. Do not memoize unbounded user
  input without eviction; a cache that grows forever is a memory leak:
  ```lua
  local function memoize<K, V>(fn: (K) -> V): (K) -> V
  	local cache = {}
  	return function(key: K): V
  		local cached = cache[key]
  		if cached ~= nil then
  			return cached
  		end
  		local result = fn(key)
  		cache[key] = result
  		return result
  	end
  end
  ```
- **Pooling** avoids instance/tween allocation churn:

  ```lua
  local Pool = {}
  Pool.__index = Pool

  function Pool.new<T>(factory: () -> T, reset: (T) -> (), initial: number?)
  	local self = setmetatable({}, Pool)
  	self._factory = factory
  	self._reset = reset
  	self._available = table.create(initial or 0)
  	for _ = 1, initial or 0 do
  		table.insert(self._available, factory())
  	end
  	return self
  end

  function Pool.get<T>(self: Pool<T>): T
  	local obj = table.remove(self._available)
  	if obj then
  		return obj
  	end
  	return self._factory()
  end

  function Pool.release<T>(self: Pool<T>, obj: T)
  	self._reset(obj)
  	table.insert(self._available, obj)
  end
  ```

  Pool projectiles, particles, UI items, and effect instances. Do not pool
  objects whose external references must become invalid; clear callbacks and
  state in `reset`.

- **Metatables in hot loops:** `__index`/`__newindex` calls add up. Prefer plain
  arrays and hash maps in the hottest inner loops. `__iter` (`for k, v in object
do`) is a clean Luau API feature, not a speed optimization.
- **Unique sentinel keys** can distinguish "unset" from `nil`:

  ```lua
  local function Symbol(name: string)
  	local self = newproxy(true)
  	getmetatable(self).__tostring = function()
  		return `Symbol({name})`
  	end
  	return self
  end

  local NONE = Symbol("None")
  local settings = { volume = NONE }
  ```

  Use sparingly; a plain sentinel string/table or an explicit `hasX` boolean is
  often simpler and more serializable.

- **Prefer explicit tables/arrays over class/metatable indirection** in hot
  loops. A method call `obj:method()` resolves the method through `__index`
  every time; caching the method locally (`local method = obj.method`) can help
  when the object table itself cannot be flattened. Do not localize global
  library functions for speed (section 0).

---

## 6. bit32, buffers, and network optimization

### 6.1 `bit32` flags and masks

`bit32` operates on 32-bit values. Use it for flags, dirty bits, packed fields,
and compact state. Do **not** use it for values wider than 32 bits (Roblox
`UserId`, 64-bit hashes, millisecond timestamps).

Define flags once in a frozen config module with binary literals:

```lua
local Flags = table.freeze({
	None = 0,
	Visible = 0b0000_0001,
	Solid = 0b0000_0010,
	Owned = 0b0000_0100,
	Active = 0b0000_1000,
})

local function hasFlag(flags: number, flag: number): boolean
	return bit32.band(flags, flag) ~= 0
end

local function addFlag(flags: number, flag: number): number
	return bit32.bor(flags, flag)
end

local function removeFlag(flags: number, flag: number): number
	return bit32.band(flags, bit32.bnot(flag))
end

local function toggleFlag(flags: number, flag: number): number
	return bit32.bxor(flags, flag)
end
```

- Combine with `bit32.bor`; test with `band(value, mask) ~= 0`; clear with
  `band(value, bnot(mask))`; toggle with `bxor`.
- `bit32.bnot` is a full 32-bit complement. Mask to the field width when needed.
- `bit32.lshift` / `bit32.rshift` are logical; `bit32.arshift` preserves sign.
- `bit32.countlz` / `bit32.countrz` count leading/trailing zeros for fast scans.
- `bit32.extract(value, offset, width)` reads `width` bits starting at LSB offset
  `0`. `bit32.replace(value, field, offset, width)` writes them.
- Validate/mask field values at the boundary so they fit their bit width.
  Overlapping or oversized fields corrupt state silently. Keep field layout
  documented next to the constants.

### 6.2 Packing fields and bit flags

```lua
local function packEntity(idA: number, idB: number, active: boolean): number
	local packed = 0
	packed = bit32.bor(packed, bit32.band(idA, 0xF))
	packed = bit32.bor(packed, bit32.lshift(bit32.band(idB, 0xF), 4))
	packed = bit32.bor(packed, bit32.lshift(if active then 1 else 0, 8))
	return packed
end

local function unpackEntity(packed: number): (number, number, boolean)
	local idA = bit32.band(packed, 0xF)
	local idB = bit32.band(bit32.rshift(packed, 4), 0xF)
	local active = bit32.band(packed, 0x100) ~= 0
	return idA, idB, active
end
```

Player input flags in one byte:

```lua
const InputFlags = table.freeze({
	Forward = 0b0000_0001,
	Backward = 0b0000_0010,
	Left = 0b0000_0100,
	Right = 0b0000_1000,
	Jump = 0b0001_0000,
	Sprint = 0b0010_0000,
	Crouch = 0b0100_0000,
	Fire = 0b1000_0000,
})
```

Pack/unpack boolean arrays only when a compact byte is actually useful (network
payload, dirty flags). For local in-memory state, plain booleans or a set are
usually clearer and faster to reason about.

### 6.3 Buffers and binary data

Buffers are much smaller and cheaper to send than tables. A table
`{ x = 1.5, y = 2.5, z = 3.5 }` can cost 40+ bytes serialized; three `f32` values
are 12 bytes, and quantized `u16` positions are 6 bytes.

```lua
local buf = buffer.create(64)

buffer.writeu8(buf, 0, 255)
buffer.writei8(buf, 1, -128)
buffer.writeu16(buf, 2, 65535)
buffer.writei32(buf, 4, -100000)
buffer.writef32(buf, 8, 3.14)
buffer.writef64(buf, 12, player.UserId) -- UserIds do not fit in u32
buffer.writestring(buf, 20, "hello")

local a = buffer.readu8(buf, 0)
local f = buffer.readf32(buf, 8)
local s = buffer.readstring(buf, 20, 5) -- offset, length

buffer.len(buf)
buffer.fill(buf, 0, 0, 64)
buffer.copy(dest, 0, source, 0, 32)
buffer.tostring(buf)
buffer.fromstring("data")
```

- Buffers have a fixed size; they cannot grow. Use a writer with `ensure(bytes)`
  that doubles and copies into a larger buffer, then finish with an exact-size
  copy.
- **Always bounds-check reads from clients.** Without checks a short/malicious
  buffer can overread or throw. Keep a cursor, size, and a `check(bytes)`
  method; parse untrusted payloads inside `pcall`.
- `buffer.writeu32` is little-endian packing of 32 bits; you can pack four bytes
  (for example RGBA pixels) into one `writeu32` instead of four `writeu8` calls.
- `writeu32` cannot hold a `UserId` (up to 2^32 - 1 only). Use `writef64` or a
  string.
- Reuse a preallocated buffer for tight loops (for example `EditableImage`
  pixel writes). Create one buffer and overwrite it rather than allocating per
  frame.

### 6.4 Quantization and CFrame compression

Positions rarely need float64 precision. Clamp and quantize to `u16` when the
map fits, and use `u8` for 0..1 values:

```lua
const MAP_SIZE = 2048
const HALF = MAP_SIZE / 2

local function quantizePosition(value: number): number
	local clamped = math.clamp(value, -HALF, HALF)
	return math.round((clamped + HALF) / MAP_SIZE * 65535)
end

local function dequantizePosition(value: number): number
	return (value / 65535) * MAP_SIZE - HALF
end

local function quantizeUnit(value: number): number -- 0..1 -> 0..255
	return math.round(math.clamp(value, 0, 1) * 255)
end

local function dequantizeUnit(value: number): number
	return value / 255
end
```

Angles are periodic over 0..2π and also fit in `u16`. A character CFrame can be
sent as position (3 x `u16`) plus yaw (`u16`) -- 8 bytes instead of 48+ for a
full CFrame. For full rotation, use axis-angle (4 values) or smallest-three
quaternion compression. Quantization precision must be documented and validated
on the server; never trust decoded values blindly.

### 6.5 Batching, delta compression, and unreliable traffic

- **Batch per frame.** Roblox has fixed per-remote-fire overhead. Collect writes
  and send one packet per player per frame instead of many tiny fires.
- **Use `UnreliableRemoteEvent` only for replaceable state** (positions,
  rotations, animation state, health bars). It has no delivery or ordering
  guarantee, and payloads over 1000 bytes are **silently dropped** in the live
  game (Studio warns). Aim well under 900 bytes per fire.
- **Use reliable `RemoteEvent` for critical events**: purchases, damage,
  inventory, chat, anything that must arrive once.
- **Delta compression:** send only changed fields, optionally with a dirty
  bitmask byte:

  ```lua
  const DirtyFlags = table.freeze({
  	Position = 0b0001,
  	Rotation = 0b0010,
  	Health = 0b0100,
  	State = 0b1000,
  })

  if bit32.band(dirty, DirtyFlags.Position) ~= 0 then
  	-- write quantized position fields only
  end
  ```

- **Avoid `RemoteFunction:InvokeClient` on the server.** A client that never
  answers blocks the server thread forever. Use two event directions with a
  request id and timeout. In The-Pleek, network declarations belong in
  `src/router` and compile through BlinkBlox; never create ad-hoc remotes.

### 6.6 Server-side validation and clocks

Rule: the client always lies. Every payload from a client is hostile.

Order of checks on an incoming packet:

1. **Rate limit** per player before parsing.
2. **Type check** (`buffer`, expected shape/type).
3. **Size check** before reading fields.
4. **Bounds-checked parse** inside `pcall`; corrupted payloads must fail
   cleanly.
5. **Validate values**: NaN/infinity, ranges, enum ids, bitfield masks.
6. **Validate against server state**: for movement, compare distance from the
   authoritative character/position against the maximum allowed per tick; never
   accept client position as truth.
7. **Clean up** per-player tables on `Players.PlayerRemoving` (rate limits,
   queues, last-sent state).

For time synchronization in packets use `workspace:GetServerTimeNow()` (synced
on server and client). `os.time()` is for storage/cooldowns; compare against
server time, never client time.

---

## 7. Closures, coroutines, errors, and task

### 7.1 Closure caching and the upvalue trap

Luau caches closures that capture **no mutable upvalues**:

```lua
local function make()
	return function()
		print("hi")
	end
end

print(make() == make()) -- true: same closure, no allocation
```

As soon as a closure captures a mutable local, each creation allocates:

```lua
local function makeCounter()
	local count = 0
	return function()
		count += 1
		return count
	end
end

print(makeCounter() == makeCounter()) -- false: new closure each time
```

- Any closure that captures values from scope is not free. In hot loops create
  one function and pass values as arguments:

  ```lua
  -- Allocates a closure per entity per frame
  for _, entity in entities do
  	task.spawn(function()
  		update(entity, dt)
  	end)
  end

  -- No per-iteration closure
  for _, entity in entities do
  	task.spawn(update, entity, dt)
  end
  ```

- Prefer `pcall(fn, arg1, arg2)` over `pcall(function() fn(arg1, arg2) end)`.
  The same applies to `xpcall`, event handlers, and task APIs.
- Luau creates a **fresh loop variable per iteration** (`for i = 1, 3` closures
  capture 1, 2, 3 separately). Only explicitly captured outer locals are shared
  upvalues.
- Reusable callbacks that depend on context should take parameters or read from
  a passed object instead of closing over per-entity values. Cache callback
  functions at module load for event connections where possible.
- Don't create temporary closures in `BindToRenderStep`, `task.defer`, tween
  callbacks, or signal handlers per frame. Reuse a single handler and route by
  id/argument.

### 7.2 Coroutines for state machines and generators

```lua
local function range(from: number, to: number, step: number?)
	return coroutine.wrap(function()
		for i = from, to, step or 1 do
			coroutine.yield(i)
		end
	end)
end

for i in range(1, 5) do
	print(i)
end
```

- `coroutine.create`, `coroutine.resume`, `coroutine.yield`, `coroutine.status`.
- `coroutine.close(co)` forces a dead coroutine and releases stack resources;
  `task.cancel(thread)` is the Roblox variant for `task.spawn` threads.
- Prefer one stepper/state machine over thousands of coroutines. Each suspended
  coroutine keeps a stack/thread and adds scheduling/resumption cost.
- Cleanup: cancel timers/threads and disconnect connections on destroy or
  player removal. Do not leave coroutines waiting on signals that will never
  fire.

### 7.3 Error handling

- `error(message, level)`:
  - `0`: no position prefix (use for table/error objects)
  - `1` (default): line where `error()` is called
  - `2`: caller of the function
  - `3+`: further up the stack
    Use level `2` in public module APIs so errors point at the caller, not
    internal implementation lines.
- `assert(value, message)` returns its arguments and narrows types in strict
  mode:
  ```lua
  local part = assert(workspace:FindFirstChild("Spawn"), "Spawn missing")
  ```
- Error objects are allowed; when throwing a table use level `0` so Luau does
  not try to prefix position info:
  ```lua
  error({ code = "INVALID_PAYLOAD", detail = "expected buffer" }, 0)
  ```
- `xpcall` calls its handler **before** unwinding, so it can capture a
  traceback:
  ```lua
  local ok, err = xpcall(riskyFunction, function(e)
  	return {
  		message = tostring(e),
  		traceback = debug.traceback(nil, 2),
  	}
  end, arg1, arg2)
  ```
  Use traceback captures at network handlers, task wrappers, and bootstrap
  boundaries.
- Do not wrap every raw call or loop iteration in `pcall`; `pcall` allocates and
  hides bugs. Validate before hot loops and catch only at external/untrusted
  boundaries. Log or warn; never silently swallow errors.

### 7.4 `task` library, not legacy waits

```lua
task.spawn(fn, ...)     -- run immediately in a new thread
task.defer(fn, ...)     -- run after the current resumption cycle
task.delay(seconds, fn, ...)
task.wait(seconds)      -- yield; returns elapsed time
task.cancel(thread)
task.synchronize()      -- return to serial (only inside an Actor)
task.desynchronize()    -- enter parallel (only inside an Actor)
```

- Legacy `spawn`, `delay`, and `wait` have throttling and unreliable timing.
  Do not use them in new code.
- `task.defer` is the right "after current code finishes" tool; do not fake it
  with an arbitrary `task.wait()`.
- `task.spawn` is immediate and schedules a new thread; it still has overhead.
  For per-frame work on many entities, iterate in one loop rather than spawning a
  task per entity per frame.
- For simulation/effects timing in project code, use the existing `Stepper` /
  `Timer` utilities so timescale and profiling behavior stay consistent.

---

## 8. Engine semantics, clocks, lifecycle, and data

These are correctness and performance traps that repeatedly cost frames, data,
or server threads.

### 8.1 Pick the right clock

| Function                       | What it is                 | Use for                               |
| ------------------------------ | -------------------------- | ------------------------------------- |
| `os.clock()`                   | monotonic, high precision  | benchmarks, deltas, profiling         |
| `os.time()`                    | Unix seconds               | storing dates/cooldowns in DataStores |
| `tick()`                       | epoch, deprecated          | do not use                            |
| `workspace:GetServerTimeNow()` | server-synchronized time   | hit reg, replay, network timers       |
| `DateTime.now()`               | formatted/object date-time | UI/log display                        |

- For daily rewards/cooldowns store `os.time()` on the server and compare with
  `os.time()` on the server. Never trust client time.
- `Timer` in `ReplicatedStorage.Util.Runtime` already uses
  `Workspace:GetServerTimeNow()`; use it instead of writing another timer.
- `os.clock()` is per-machine; do not compare it between client and server.

### 8.2 Deferred events

`Workspace.SignalBehavior` controls event dispatch. Places created from modern
templates use `Deferred`; `Default` may behave as `Immediate` but can change.
Write handlers that are correct in both modes.

- In `Deferred` mode, a handler does **not** run inside the engine call that
  fired the event. It runs at the next resumption point (`PreRender`,
  `PreAnimation`, `PreSimulation`, `PostSimulation`, `Heartbeat`, `task.*`,
  `game:BindToClose`).
- **Do not read a flag the handler was supposed to set immediately after firing
  an event.** Yield until the handler should have run, or use a completion event:
  ```lua
  local done = Instance.new("BindableEvent")
  someEvent:Once(function()
  	done:Fire()
  end)
  fireTheEvent()
  done.Event:Wait()
  ```
- **Do not assume the world is unchanged inside a handler.** By the time it
  runs, a part may already be detached/emptied. Read event arguments or copy
  state before making the change.
- `Disconnect()` discards pending invocations; `Destroy()` on an instance
  disconnects immediately but still runs already-queued handlers. Use `Once`
  instead of a manual `connected` bool to mean "first time only".
- Event re-entrancy has a depth limit (currently 10); recursive event firing
  throws `Maximum event re-entrancy depth exceeded`.
- Test new systems with both `Immediate` and `Deferred` settings where feasible.

### 8.3 Instance streaming

With `Workspace.StreamingEnabled`, the server has the whole world; the client
only has regions around the player.

- Streaming affects descendants of `Workspace`. `ReplicatedStorage`,
  `ReplicatedFirst`, and the rest replicate normally.
- On the client, `WaitForChild` without a timeout can hang until the player
  happens to stream that area in. Use timeouts on streamed content.
- Client raycasts and overlap queries only hit loaded/streamed instances.
- Client-side physics only simulates in streamed regions; a Sound under a
  streamed-out part stops.
- `ModelStreamingMode`:
  - `Nonatomic` (default): parts stream individually.
  - `Atomic`: model appears only once all initial descendants arrive. Use for
    models a script needs as a unit.
  - `Persistent`: sent complete shortly after join and never streams out. Use
    sparingly; costs permanent memory on every client.
  - `PersistentPerPlayer`: persistent for added players via
    `Model:AddPersistentPlayer()`, atomic for the rest.
- Wait for persistent content on the client before use:
  `workspace.PersistentLoaded:Wait()`.
- Avoid streaming pauses on teleport: `player:RequestStreamAroundAsync(pos)` in
  a `pcall` before moving the character. Use `Player:AddReplicationFocus()` for
  frequently visited areas.
- All authoritative logic stays on the server; client scripts must tolerate
  instances appearing/disappearing. CollectionService's
  `GetInstanceAddedSignal` is often better than `WaitForChild` for streamed
  content because it fires again when content returns.

### 8.4 What replicates and what does not

- **Server -> client:** nearly everything replicates except properties that are
  local by definition (for example `LocalTransparencyModifier`, Camera
  properties).
- **Client -> server:** almost nothing replicates. Only:
  - physics (CFrame/velocity) of assemblies the client has network ownership of,
    including its own character;
  - humanoid state and animations of its own character.
- Client-created instances, `part.Transparency` changes, attributes, tags,
  destroys, and similar local mutations are **invisible to the server** and other
  players unless sent through networking.
- Everything gameplay-relevant goes through validated remotes. Treat client
  physics/position as untrusted input and validate on the server (section 6.6).
- **Network ownership** (`BasePart:SetNetworkOwner`, server only):
  - `SetNetworkOwner(nil)` keeps authoritative control on the server for
    projectiles, objectives, pickups, anti-cheat-critical parts.
  - Give ownership to a player for their own character/vehicle so client-side
    physics feels responsive.
  - Check `CanSetNetworkOwnership()`; network ownership only applies to
    physics-enabled, unanchored assemblies.

### 8.5 Modules, lifecycle, and shutdown

- A ModuleScript's body runs once per Luau VM and its return value is cached.
  Server, client, and every Actor each have separate module caches and state.
  Never share state between realms through a module; use remotes or
  `SharedTable`.
- Require cycles error (`Requested module was required recursively`). Break
  cycles by extracting shared types/data into a third module or lazy-requiring
  inside a function.
- A module body error is cached; every later require returns the same error.
  Look for the first error in the console.
- Split loading from starting when initialization order matters:

  ```lua
  local Service = {}

  function Service.init()
  	-- connections, timers, listeners
  end

  return Service
  ```

  The project loaders discover modules and require them; keep module top-level
  side effects safe and idempotent.

- **`PlayerAdded` misses players already in the server** (common in Studio):

  ```lua
  local function onPlayerAdded(player: Player)
  	-- set up player
  end

  Players.PlayerAdded:Connect(onPlayerAdded)
  for _, player in Players:GetPlayers() do
  	task.spawn(onPlayerAdded, player)
  end
  ```

- **Character lifecycle:** `player.Character` can be nil or the old character
  during respawn, and children may not have arrived yet. Connect
  `CharacterAdded` and also handle the current character if present. Use a
  timeout on `WaitForChild("Humanoid", 10)` and validate nil.
  `CharacterAppearanceLoaded` fires after accessories/body colors when needed.
  `Players.CharacterAutoLoads = false` + `player:LoadCharacter()` gives manual
  control (server only).
- **Shutdown saving:** `PlayerRemoving` does not cover server shutdown. Use
  `game:BindToClose` and save players **in parallel**, not sequentially; there
  is a roughly 30-second budget:

  ```lua
  game:BindToClose(function()
  	if RunService:IsStudio() then
  		return
  	end

  	local players = Players:GetPlayers()
  	local remaining = #players
  	if remaining == 0 then
  		return
  	end

  	for _, player in players do
  		task.spawn(function()
  			pcall(savePlayer, player)
  			remaining -= 1
  		end)
  	end

  	local deadline = os.clock() + 25
  	while remaining > 0 and os.clock() < deadline do
  		task.wait(0.1)
  	end
  end)
  ```

  Combine with DataStore session locking; otherwise the old server may still be
  writing while the player joins a new one.

### 8.6 DataStores, HTTP, and external services

- **Use `UpdateAsync` for read-modify-write.** `SetAsync` overwrites blindly and
  races between servers. Session locking via `UpdateAsync` prevents data loss;
  production systems should use a proven library such as ProfileStore rather
  than reimplementing locking casually.
- Always wrap DataStore calls in `pcall`/`xpcall`, retry with exponential backoff
  plus jitter, and check request budgets:
  ```lua
  DataStoreService:GetRequestBudgetForRequestType(
  	Enum.DataStoreRequestType.UpdateAsync
  )
  ```
- `MemoryStoreService` and `MessagingService` are network calls too; wrap in
  `pcall`. MessagingService messages are limited (~1 KB), do not travel between
  Studio sessions and live servers, and are not ordered guarantees. Use
  MemoryStore for fast cross-server queues/maps; avoid it as permanent storage.
- **`HttpService` is server only** and requires HTTP requests enabled. Use
  `RequestAsync` (returns status/headers) rather than `GetAsync`/`PostAsync`.
  - A backend HTTP error is not a Luau error: check `result.Success` and
    `StatusCode` as well as the `pcall`.
  - Validate and decode the response at the boundary; do not trust backend
    shapes.
- **JSON pitfalls:** `HttpService:JSONEncode({})` produces `[]`, not `{}`; tables
  with holes or mixed keys serialize unpredictably; `math.huge`/NaN produce
  invalid JSON. Send UserIds and long IDs as strings; decode them as `unknown`
  and validate.
- **Retry helper:** exponential backoff with jitter:
  ```lua
  local function retry<T...>(attempts: number, fn: () -> T...): (boolean, T...)
  	local lastError
  	for attempt = 1, attempts do
  		local results = table.pack(pcall(fn))
  		if results[1] then
  			return true, table.unpack(results, 2, results.n)
  		end
  		lastError = results[2]
  		if attempt < attempts then
  			task.wait(2 ^ (attempt - 1) + math.random() * 0.5)
  		end
  	end
  	warn(`All {attempts} attempts failed: {lastError}`)
  	return false
  end
  ```

### 8.7 Parallel Luau with Actors (only when measured CPU-bound)

- Only code inside an `Actor` can call `task.desynchronize()` to run in parallel
  and `task.synchronize()` to return to serial execution. While parallel, do not
  write Instance properties; reading is allowed.
- Use `BindToMessage` (serial) and `BindToMessageParallel` (parallel) plus
  `Actor:SendMessage`. Share state through `SharedTable` and
  `SharedTableRegistry`, not modules (Actors have separate module caches).
- Only worthwhile for heavy CPU work (procedural generation, voxel/smoke
  simulation, large transforms) after profiling. It adds complexity and
  synchronization overhead; do not use it for ordinary gameplay loops.

### 8.8 Enums are objects, not stable numbers

`Enum.Material.Plastic` is an `EnumItem` object with `.Name` and `.Value`. Compare
by identity (`==`). Do **not** persist or transmit `.Value` as if it were stable;
Roblox has renumbered/deprecated enum items before.

```lua
const MaterialId = table.freeze({
	[Enum.Material.Plastic] = 0,
	[Enum.Material.Neon] = 1,
	[Enum.Material.Metal] = 2,
})

const MaterialById = table.freeze({
	[0] = Enum.Material.Plastic,
	[1] = Enum.Material.Neon,
	[2] = Enum.Material.Metal,
})

local id = MaterialId[part.Material] -- own stable id to send/store
part.Material = MaterialById[id] or Enum.Material.Plastic
```

`Enum.Material:FromValue(n)` and `FromName(name)` return `nil` for unknown items;
use your own mapping for network/storage. `EnumItem` works as a table key.

---

## 9. Memory, profiling, limits, and benchmarks

### 9.1 Tools

```lua
debug.profilebegin("PathfindingUpdate")
-- heavy code
debug.profileend()

debug.setmemorycategory("EnemyAI")
-- allocations in this thread are grouped in the Developer Console
debug.resetmemorycategory()

print(gcinfo())                   -- KB in use (Roblox)
print(collectgarbage("count"))    -- KB (Roblox supports only "count")
```

- Open the MicroProfiler with Ctrl+F6 in Studio; the live client also has the
  MicroProfiler and memory categories (F9 Developer Console).
- Group allocations with `debug.setmemorycategory` when hunting leaks or
  per-frame GC spikes. Reset the category afterward.
- Existing project flag `Environment.dbg_profiling` already controls profiling
  labels in `Stepper`; use that pattern for new systems instead of leaving
  always-on `debug.profilebegin` calls.

### 9.2 Benchmark harness

```lua
local function benchmark(name: string, iterations: number, fn: () -> ())
	for _ = 1, 100 do
		fn()
	end

	local start = os.clock()
	for _ = 1, iterations do
		fn()
	end
	local elapsed = os.clock() - start

	print(string.format(
		"%s: %.4fs total, %.4f us per call",
		name,
		elapsed,
		(elapsed / iterations) * 1e6
	))
end
```

- Warm up to avoid counting compile/JIT/cache warmup.
- Use enough iterations to get stable numbers; avoid measuring one call.
- Measure allocation separately with memory category / `gcinfo()` if allocation
  is the concern. A benchmark that only measures time can miss GC pressure.
- Run `--!native` and interpreted benchmarks separately. Never compare Studio
  LocalScript native timings to live-client timings as if they are the same.
- Delete benchmarks and temporary instrumentation from shipped code.

### 9.3 Luau limits

| Limit                     | Value                      |
| ------------------------- | -------------------------- |
| Locals per function       | 200 (including parameters) |
| Upvalues per function     | 200                        |
| Registers per function    | 255                        |
| Constants per function    | 2^23                       |
| Instructions per function | 1,000,000,000              |

If you hit a "too many local variables" error, split the function. Large lookup
tables belong in a ModuleScript, not inline in a single function body.

### 9.4 Working practice that supports optimization

- **Validate at the edge, trust inside.** Validate untrusted network/module
  input once at the boundary, then let strict types work inside. Do not make
  every internal function defensive; that is both slower and noisier.
- **No magic numbers.** Put tuning values, rates, ranges, masks, and limits in
  frozen config modules (for example `src/config/` or a feature's config),
  not inline in hot loops. `bit32` masks, network limits, and combat timings
  should have names.
- **`--!strict` everywhere practical**, especially public APIs and data
  structures. Keep raw/untyped code isolated.
- **Keep modules testable.** Separate pure math/targeting/serialization logic
  from code that touches `Players` or `workspace`; pure logic can be unit
  tested without a game session and reused on client/server for prediction and
  validation.
- **Use project tooling and CI checks**: BlinkBlox check, Rojo build, Selene,
  and the project's pinned toolchains. A type error alone does not stop the
  game from running, so fail CI on strict analysis errors.
- **Keep dependencies and abstractions minimal.** Every layer adds runtime work
  and maintenance. Prefer primitives that compose and APIs that expose
  capabilities over wrappers that multiply forever.
- **Test after optimizing:** verify cleanup (connections, threads, instances,
  per-player tables), error paths, deferred-event behavior, streaming behavior,
  and untrusted-input validation still work.

---

## 10. Project-specific rules for The-Pleek

These rules adapt the reference to the actual repository layout and runtime
mappings in [CLAUDE.md](./CLAUDE.md).

### 10.1 Use existing shared performance utilities

- **`RawLib`** (`src/lib/shared/Runtime/RawLib.luau`, exposed through
  `ReplicatedStorage.Util.Runtime`) is the only place for raw bridge probes.
  Alias its functions locally in hot modules, keep the module `--!nocheck`, and
  extend it only with the tested probe/fallback pattern. Do not create a second
  raw capture module elsewhere.
- **`Stepper`** (`Runtime.Stepper`):
  - use `Stepper.Renderstep` for visual/client presentation work;
  - use `Stepper.Heartbeat` for simulation work;
  - call `Stepper.UpdateHeartbeat(dt)` once from the system that owns the
    simulation clock;
  - use `Stepper.GetTime()` for timescale-scaled timing, and `Stepper.Delay` /
    `Stepper.Wait` for timescaled delays;
  - keep `Stepper`'s profiling labels and yield checks enabled via environment
    flags when debugging perf, not always-on ad hoc profilers.
- **`Timer`** (`Runtime.Timer`) uses `Workspace:GetServerTimeNow()`. Reuse it
  instead of writing another server-synchronized timer.
- **`Mathf`** (`ReplicatedStorage.Util.Math.Mathf`) already provides cached
  `Random` instances, `Vector3.zero`/`PI`/`TAU`, and shared lerp/smoothing/
  interpolation helpers. Reuse them rather than duplicating math helpers in
  systems. For pure math loops where profiling shows allocation or dispatch
  cost, consider the `vector` library and cast at Roblox API boundaries.
- **`AssetPipeline`**: look up assets/prefabs at module load or cache references.
  Do not call `GetAssetFromArgs` or path scans inside a per-frame loop. Never
  hand-edit generated `assets.luau`.
- **`Sounds`** (`src/client/Sounds/init.luau`) is the model for integrating raw
  property writes in a performance-sensitive system:
  - it aliases `Runtime.RawLib.instance_newindex` as `setProperty`;
  - it caches resolved manifest/preset data;
  - it runs fade mixing from one shared `Stepper.Renderstep("SoundMixing", ...)`
    instead of a loop per sound;
  - it uses handle methods (`FadeOut`, `DestroyAfter`, `Destroy`) for lifecycle.
    Follow those patterns when extending audio; do not create per-sound render
    steps or uncached manifest walks.
- **`Value`** (`ReplicatedStorage.Util.Value`) is observable state, useful for
  settings/FFlags/shared state. It is not a substitute for plain arrays/fields
  in per-entity per-frame inner loops: `set` dispatches listeners with
  `task.spawn`, and `onChanged` also schedules a callback with the current value
  when first bound. Avoid `force = true` updates unless a notification is
  actually required, and keep per-entity hot data in plain fields/tables.

### 10.2 Module and bootstrapping rules

- The client loader recursively requires client Scene modules (sorted by full
  name); the server loader requires server Scene modules without a sort guarantee.
  **Never assume load order.** Put explicit initialization in an `init` function
  or loader-managed bootstrap; keep module bodies safe to load automatically.
- Keep heavy work out of module top-level code. Cache static lookups at module
  load, but defer expensive setup to explicit initialization where order matters.
- Follow the project require convention:
  `require(ReplicatedStorage.Util.X)`, `require(ReplicatedStorage.Configs.X)`,
  `require(ReplicatedStorage.Scene.X)`, and `@self/...` inside shared barrels.
- If using Luau require-by-string, remember the rules: always a prefix
  (`./`, `../`, `@self/`, `@game/`), slashes not dots, no file extension,
  case-sensitive, literal strings only, and it does **not** wait for client
  replication (use `WaitForChild`/`game.Loaded:Wait()` first). Do not rewrite
  project require conventions just for style.
- Shared modules must not access realm-only services or assume client/server-only
  instances. Use `RunService` branching only when deliberately shared.
- Keep static config in `src/config/`; mutable runtime state belongs in
  `FFlags` or a purpose-built state module. Use frozen config tables and named
  constants instead of magic numbers in hot code.

### 10.3 Networking rules

- All network declarations live in `src/router/*.blink` and compile through
  BlinkBlox. Never hand-edit `src/client/Net.luau`, `src/server/Net.luau`, or
  `src/lib/shared/NetTypes.luau`.
- Before changing schema syntax/options, read the pinned BlinkBlox documentation
  and `NETWORK.md`. Check with:
  ```sh
  blinkblox src/router/init --check --json
  ```
  Recompile with `blinkblox src/router/init`.
- Do not create ad-hoc `RemoteEvent`/`RemoteFunction` traffic. Use schema bounds
  and rate limits for hostile-client protection.
- Server handlers must validate all inputs, enforce ownership/permissions, decide
  authoritative outcomes, and only then replicate state/effects. Client code
  predicts/renders; it does not decide gameplay outcomes.
- Sound/tween replication goes through generated events and the existing
  `SoundManager`/replicated tween wrappers, not raw remotes.
- Buffer/delta/quantization techniques in section 6 apply inside BlinkBlox
  schemas or server validation, not by bypassing the schema compiler.

### 10.4 Validation workflow

Before claiming an optimization or low-level change is complete, run the
smallest relevant validation from `CLAUDE.md`:

- Blink schema check: `blinkblox src/router/init --check --json`
- Build: `rojo build default.project.json -o The-Pleek.rbxlx`
- Lint: `selene .` when tooling is available
- Re-run the benchmark/profile under both relevant modes (Studio/live,
  native/interpreted) if you touched `--!native` or raw property access.
- Remove temporary build artifacts or benchmark scripts you created.

---

## 11. Verification checklist and anti-patterns

### Before claiming an optimization worked

- [ ] Profiling/benchmark showed the target path was hot.
- [ ] Behavior, error messages/levels, and cleanup are unchanged.
- [ ] Strict type boundaries are still enforced; `any`/`nocheck` stayed isolated
      to low-level modules.
- [ ] Server authority and untrusted-client validation still hold.
- [ ] No new per-frame allocations, temporary tables, closures, coroutine
      spawns, or string builders were introduced.
- [ ] Tables are preallocated/reused and arrays are not sparse unless intentional.
- [ ] `#` is not relied on for tables with holes; empty dictionaries use
      `next(t) == nil`.
- [ ] `bit32` values are masked/validated and fit 32 bits; UserIds and 64-bit
      values are not packed into 32 bits.
- [ ] `RawLib` is used only on trusted hot paths with local aliases; fallback
      probes unchanged.
- [ ] Property/method caching decisions account for `--!native` behavior and
      were measured in the actual compilation mode.
- [ ] No `getfenv`/`setfenv`, `_G`/`shared` state, or legacy
      `wait`/`spawn`/`delay`.
- [ ] Per-player/instance caches are cleaned up; weak tables are used where
      appropriate.
- [ ] Deferred-event and streaming behavior still work; no assumption that a
      handler runs immediately or a streamed instance exists.
- [ ] Benchmark code/instrumentation was not shipped.

### Common anti-patterns and fixes

| Anti-pattern                                                  | Better approach                                               |
| ------------------------------------------------------------- | ------------------------------------------------------------- |
| `Instance.new("Part", workspace)` then configuring properties | Configure first, set `Parent` last                            |
| Repeated `GetService`/`FindFirstChild` in a loop              | Cache at module/lifecycle load                                |
| Per-frame `{ ... }`, closures, string interpolation           | Reuse tables, pass args, use `..` / `table.concat`            |
| Localizing `math.sqrt`, `table.insert`, etc. for speed        | Leave globals; rely on imports/fastcalls                      |
| Using `getfenv`/`setfenv` "for compatibility"                 | Remove them                                                   |
| `wait`/`spawn`/`delay`                                        | `task.wait`/`task.spawn`/`task.defer`                         |
| `pcall(function() fn(args) end)` in hot loop                  | `pcall(fn, args)`                                             |
| `for _, v in ...` over varargs                                | `table.pack`, `select`, or `{...}`                            |
| `#{...}` / `#t` as a count with nils/holes                    | `select("#", ...)` / `table.pack(...).n` / explicit count     |
| `table.remove(t, i)` in large unordered loops                 | O(1) swap-remove                                              |
| Removing from a list in a forward loop                        | Iterate backwards or mark/filter                              |
| Growing arrays one insert at a time from empty                | `table.create(n)`                                             |
| `table.clear(t)` on a huge table kept forever                 | Note retained capacity; clear/resize intentionally            |
| `#dictionary == 0`                                            | `next(dictionary) == nil`                                     |
| Sparse arrays with many holes                                 | Contiguous 1-based arrays or hash map                         |
| `table.isFrozen`                                              | `table.isfrozen` (lowercase `f`)                              |
| `: void` return type                                          | `()`                                                          |
| `{ ok: T } \| { err: E }` Result                              | Tagged union with `success: true/false`                       |
| `typeof(t.Field)` as enum type                                | `keyof<typeof(t)>`                                            |
| Type error treated as compile error                           | Fail CI on strict type errors                                 |
| `math.floor(x)` in a hot numeric loop                         | `x // 1` (measure; `math.floor` outside hot paths)            |
| `math.isnan(x)` in a tight branch                             | `x ~= x` (use `math.isfinite` at boundaries)                  |
| String interpolation in a hot loop                            | `..` or build reusable array + `table.concat`                 |
| Deep recursion / tail-call recursion                          | Loop or explicit stack                                        |
| Assuming event handlers run immediately                       | Write for Deferred; yield or use completion event             |
| `WaitForChild(name)` without timeout on client                | Pass timeout; handle nil                                      |
| Assuming streamed part exists on client                       | Timeout/atomic/persistent/tags; check content                 |
| Saving only in `PlayerRemoving`                               | Also `game:BindToClose` in parallel with deadline             |
| Client-side instance/attribute change expecting server        | Send validated remote; only own physics replicates            |
| `HttpService:JSONEncode({})` expecting `{}`                   | Returns `[]`; use sentinel or omit/expect array               |
| Sharing state via ModuleScript across realms                  | Separate VMs; use remotes or `SharedTable`                    |
| `require("Modules/X")` with no prefix                         | `./`, `../`, `@self/`, or `@game/` prefix                     |
| Persisting `EnumItem.Value` as stable                         | Map to your own IDs and back                                  |
| `RemoteFunction:InvokeClient` blocking server                 | Two events + request id + timeout                             |
| `UnreliableRemoteEvent` near/over 1000 bytes                  | Keep well under 900; quantize/compress/batch                  |
| RawLib call wrapped in `pcall` per iteration                  | Validate before loop; raw call propagates errors              |
| Assuming `RawLib` getters are always faster                   | Benchmark with/without `--!native`; use on measured hot paths |
| Blanket raw/cached property replacement                       | Use typed wrappers in hot paths; keep normal access elsewhere |
| `getfenv`/`_G`/`shared` global state                          | ModuleScripts and explicit APIs                               |
| Optimizing startup/config code                                | Keep readable; profile hot paths first                        |
| Deep metatable/`__index` chains in inner loops                | Plain tables/arrays; cache methods where needed               |
| Unbounded memoization/caches                                  | Bounded cache, eviction, weak modes (`"ks"`/`"kvs"`)          |
| Benchmarking only once or only in Studio                      | Warm up, repeat, measure actual target mode                   |

---

## 12. Quick reference and sources

### Syntax and engine quick reference

| Feature               | Example                                       | Use for                                     |
| --------------------- | --------------------------------------------- | ------------------------------------------- |
| Const binding         | `const x = 0`                                 | Block reassignment; no runtime speedup      |
| Compound assign       | `x += 1`                                      | Shorter, evaluates LHS once                 |
| Continue              | `continue`                                    | Skip iteration                              |
| String interpolation  | `` `hi {x}` ``                                | Readability in cold code; lowered to format |
| Concatenation         | `a .. b .. c`                                 | Hot paths; single `CONCAT` range            |
| If expression         | `if a then b else c`                          | Inline conditional, `else` required         |
| Generalized iteration | `for k, v in t do`                            | Recommended table iteration                 |
| Type cast             | `x :: T`                                      | Tell checker; runtime no-op                 |
| Optional/union        | `T?`, `A \| B`                                | Type checking only                          |
| Tagged union          | `{ success: true, value: T }`                 | Result/event variants                       |
| `never`               | `x: never`                                    | Exhaustiveness checking                     |
| Generic               | `<T>` / `<T...>`                              | Reusable typed APIs                         |
| Read-only type        | `read x: T`                                   | Type-only immutability                      |
| Freeze                | `table.freeze(t)`                             | Runtime shallow immutability                |
| `table.isfrozen`      | `table.isfrozen(t)`                           | Lowercase `f`                               |
| `table.create`        | `table.create(n)`                             | Reserve array capacity                      |
| `table.clear`         | `table.clear(t)`                              | Reuse without allocation                    |
| `table.clone`         | `table.clone(t)`                              | Shallow copy                                |
| `table.move`          | `table.move(src, 1, #src, 1, dst)`            | Bulk copy/shift                             |
| Swap-remove           | `t[i] = t[#t]; t[#t] = nil`                   | O(1) unordered removal                      |
| `table.pack`/`unpack` | `pack.n`, `unpack(pack, 1, pack.n)`           | Preserve trailing nils                      |
| `select`              | `select("#", ...)`, `select(-1, ...)`         | Vararg count/last item, no table            |
| `buffer.create`       | `buffer.create(n)`                            | Fixed binary payload buffer                 |
| Buffer bounds         | `buffer.len(buf)`                             | Validate reads from clients                 |
| `bit32` masks         | `bit32.band(flags, mask) ~= 0`                | Flags/dirty bits/compact fields             |
| `vector`              | `vector.create(x, y, z)`                      | Allocation-free pure math                   |
| Native                | `--!native`, `@native`                        | CPU-heavy server loops after profiling      |
| Error level           | `error(msg, 2)`                               | Point at caller                             |
| Error objects         | `error(obj, 0)`                               | No position prefix                          |
| `assert`              | `local x = assert(v, "why")`                  | Return + narrow                             |
| `xpcall` traceback    | handler runs before unwind                    | Network/task boundaries                     |
| `task`                | `task.spawn`, `task.defer`, `task.delay`      | Replace legacy waits                        |
| `os.clock`            | `os.clock()`                                  | Benchmarks/deltas                           |
| Server time           | `workspace:GetServerTimeNow()`                | Network/hit-reg timing                      |
| GetProperty pattern   | `GetProperty(instance, "Name")`               | Typed raw getter (with native)              |
| Method cache          | `local Destroy = game.Destroy; Destroy(part)` | Avoid repeated method lookup                |
| Raycast params reuse  | mutate `FilterDescendantsInstances`           | Avoid per-cast allocation                   |
| Signal                | `GetPropertyChangedSignal("Position")`        | Specific, cheaper change signal             |
| Shutdown save         | `game:BindToClose(fn)`                        | Save in parallel with deadline              |
| String require        | `require("@game/ReplicatedStorage/X")`        | Path instead of chain; literal only         |
| Enum mapping          | own ID table                                  | Do not persist `EnumItem.Value`             |

### Core rules in one sentence each

1. Profile and benchmark with `os.clock()`; optimize only measured hot paths.
2. Normal readable code everywhere else; preserve behavior and security.
3. Never use `getfenv`/`setfenv`; do not localize globals for speed.
4. Prefer `const` when tooling supports it; `table.freeze` for runtime
   immutability.
5. Use `..` in hot string building, interpolation in cold/readable code,
   `table.concat` for many pieces.
6. Use `// 1` in hot numeric code; self-compare for NaN in hot branches;
   `math.isfinite` at boundaries.
7. Cache repeated table lookups and instance methods; call cached methods with
   dot syntax and self.
8. Use typed `GetProperty`/`SetProperty` or `RawLib` only in measured hot paths,
   and remember native-vs-interpreted differences.
9. Probe raw functions once with `xpcall` + `debug.info(2, "f")`; preserve
   fallback warnings.
10. Keep arrays contiguous from 1; use `table.create`, `table.clear`,
    swap-remove, and explicit counts for holes.
11. Always bounds-check client buffers; pack/quantize/delta/batch network data;
    never trust client state.
12. Set `Parent` last, reuse query params, use pools, one stepper per system,
    and clean up connections/tables/threads.
13. Write deferred-event-safe and streaming-safe code; test both event modes.
14. Cache `GetService` and static refs at module load; handle existing players
    and closing servers.
15. Type errors are not compile errors; keep `--!strict` and fail CI on types.

### Sources

**Luau**

- Syntax: https://luau.org/syntax
- Type system: https://luau.org/types
- Type functions: https://luau.org/types/type-functions
- Type function library: https://luau.org/types-library/
- Object-oriented programs: https://luau.org/types/object-oriented-programs/
- Compatibility: https://luau.org/compatibility
- Performance: https://luau.org/performance
- Standard library: https://luau.org/library
- RFCs: https://rfcs.luau.org

**Roblox**

- Creator Docs: https://create.roblox.com/docs
- Deferred events: https://create.roblox.com/docs/scripting/events/deferred
- Instance streaming: https://create.roblox.com/docs/workspace/streaming
- API reference source: https://github.com/Roblox/creator-docs
- BlinkBlox docs: https://xopoiii.github.io/BlinkBlox/llms-full.txt

**Tooling**

- Rojo: https://rojo.space
- Wally: https://wally.run
- Luau LSP: https://github.com/JohnnyMorganz/luau-lsp
- Jest-Lua: https://github.com/jsdotlua/jest-lua
- Lune: https://github.com/lune-org/lune
- Lute: https://github.com/luau-lang/lute

**Project**

- [README.md](./README.md)
- [CLAUDE.md](./CLAUDE.md)
- [NETWORK.md](./NETWORK.md)
- `src/lib/shared/Runtime/RawLib.luau`
- `src/lib/shared/Runtime/Steppers.luau`
- `src/lib/shared/Runtime/Timer.luau`
- `src/lib/shared/Math/Mathf.luau`
- `src/client/Sounds/init.luau`

> The source reference was verified against Roblox Studio 733 with the new type
> solver (August 2026). Luau and Roblox change regularly; when behavior or a
> feature looks unexpected, verify against the current Creator Docs and the
> project's pinned toolchain.
