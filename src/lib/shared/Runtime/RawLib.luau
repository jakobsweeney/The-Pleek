--!optimize 2
--!nocheck

-- Vaist
-- May 15th, 2026

local function returnFunc()
	local returnV = debug.info(2, "f")

	if returnV == error then
		return nil
	end

	return returnV
end

type PropertyKey = string
type RawFunction = (...any) -> ...any

local function index(tbl: any, key: PropertyKey): any
	return tbl[key]
end

local function newIndex(tbl: any, key: PropertyKey, value: any): ()
	tbl[key] = value
end

local function mul(a: any, b: any): any
	return a * b
end

local function add(a: any, b: any): any
	return a + b
end

local function sub(a: any, b: any): any
	return a - b
end

local function div(a: any, b: any): any
	return a / b
end

local function getRaw(func: (...any) -> any, ...): RawFunction
	local ok, raw = xpcall(func, returnFunc, ...)

	if raw then
		return raw
	end

	warn("Raw call unavailable")

	return func
end

local RawLib = {

	instance_index = select(2, xpcall(index, returnFunc, game, ""))
		or warn("Instance index raw call is not available") and index :: any,
	instance_newindex = select(2, xpcall(newIndex, returnFunc, game, "", nil))
		or warn("Instance newIndex raw call is not available") and newIndex :: any,

	cframe_index = select(2, xpcall(index, returnFunc, CFrame.identity, ""))
		or warn("CFrame index raw call is not available") and index :: any,
	cframe_add = select(2, xpcall(add, returnFunc, CFrame.identity, nil))
		or warn("CFrame add raw call is not available") and add :: any,
	cframe_sub = select(2, xpcall(sub, returnFunc, CFrame.identity, nil))
		or warn("CFrame sub raw call is not available") and sub :: any,
	cframe_mul = select(2, xpcall(mul, returnFunc, CFrame.identity, nil))
		or warn("CFrame mul raw call is not available") and mul :: any,

	vector2_index = select(2, xpcall(index, returnFunc, Vector2.zero, ""))
		or warn("Vector2 index raw call is not available") and index :: any,
	vector2_add = select(2, xpcall(add, returnFunc, Vector2.zero, nil))
		or warn("Vector2 add raw call is not available") and add :: any,
	vector2_div = select(2, xpcall(div, returnFunc, Vector2.zero, nil))
		or warn("Vector2 div raw call is not available") and div :: any,
	vector2_mul = select(2, xpcall(mul, returnFunc, Vector2.zero, nil))
		or warn("Vector2 mul raw call is not available") and mul :: any,
	vector2_sub = select(2, xpcall(sub, returnFunc, Vector2.zero, nil))
		or warn("Vector2 sub raw call is not available") and sub :: any,

	vector3_index = select(2, xpcall(index, returnFunc, Vector3.zero, ""))
		or warn("Vector3 index raw call is not available") and index :: any,
	vector3_add = select(2, xpcall(add, returnFunc, Vector3.zero, nil))
		or warn("Vector3 add raw call is not available") and add :: any,
	vector3_div = select(2, xpcall(div, returnFunc, Vector3.zero, nil))
		or warn("Vector3 div raw call is not available") and div :: any,
	vector3_mul = select(2, xpcall(mul, returnFunc, Vector3.zero, nil))
		or warn("Vector3 mul raw call is not available") and mul :: any,
	vector3_sub = select(2, xpcall(sub, returnFunc, Vector3.zero, nil))
		or warn("Vector3 sub raw call is not available") and sub :: any,

	udim_index = getRaw(index, UDim.new(), "") :: any,

	udim_add = getRaw(add, UDim.new(), UDim.new()) :: any,

	udim_sub = getRaw(sub, UDim.new(), UDim.new()) :: any,

	udim2_index = getRaw(index, UDim2.new(), "") :: any,

	udim2_add = getRaw(add, UDim2.new(), UDim2.new()) :: any,

	udim2_sub = getRaw(sub, UDim2.new(), UDim2.new()) :: any,

	raycastparams_index = getRaw(index, RaycastParams.new(), "") :: any,

	raycastparams_newindex = getRaw(newIndex, RaycastParams.new(), "", nil) :: any,

	rect_index = select(2, xpcall(index, returnFunc, Rect.new(), ""))
		or warn("Rect index raw call is not available") and index :: any,
	color3_index = select(2, xpcall(index, returnFunc, Color3.new(), ""))
		or warn("Color3 index raw call is not available") and index :: any,
	brickcolor_index = select(2, xpcall(index, returnFunc, BrickColor.random(), ""))
		or warn("BrickColor index raw call is not available") and index :: any,
}

return RawLib
