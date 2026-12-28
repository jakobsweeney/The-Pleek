--!strict
-- Mathf

local VECTOR3_ZERO = Vector3.zero
local PI = math.pi
local TAU = PI * 2

local WeightRandom = Random.new()
local RNG = Random.new()


--[[
    GetWeighedRandom(tab: { [K]: number }): K?

    Returns a random element from the provided table, with weights for each element.
]]
local function GetWeighedRandom<K>(tab: { [K]: number }): K?
    local total = 0

    for _, weight in tab do
        total += weight
    end

    local random = WeightRandom:NextNumber(0, total)

    for index, weight in tab do
        random -= weight
        if random <= 0 then
            return index
        end
    end

    return next(tab)
end


--[[
    FrameDelta(mult: number, delta: number): number

    Calculates frame delta for smooth animation based on the provided multiplier and delta time.
]]
local function FrameDelta(mult: number, delta: number): number
    return 1 - (1 - mult) ^ (delta * 60)
end

--[[
    Smooth(current: number, target: number, speed: number, dt: number): number

    Smoothly interpolates a value towards a target based on speed and delta time.
]]
local function Smooth(current: number, target: number, speed: number, dt: number): number
	local alpha = 1 - math.exp(-speed * dt)

	return current + (target - current) * alpha
end

--[[
    RandomizeVector(basisVector: Vector3, radianSpreadX: number, radianSpreadY: number): Vector3

    Randomly deviates a vector within specified radian spreads on X and Y axes.
]]
local function RandomizeVector(basisVector: Vector3, radianSpreadX: number, radianSpreadY: number): Vector3
    local zVector = basisVector.Unit
    local xVector = zVector:Cross(Vector3.yAxis).Unit
    local yVector = zVector:Cross(xVector).Unit
    local deviatedRot = CFrame.fromMatrix(Vector3.one, xVector, yVector, zVector)
        * CFrame.Angles(RNG:NextNumber(-radianSpreadX, radianSpreadX), RNG:NextNumber(-radianSpreadY, radianSpreadY), 0)
    return deviatedRot.ZVector * basisVector.Magnitude
end


--[[
    SafeLerp(a: number | Color3, b: number | Color3, t: number): number | Color3

    Safely interpolates between two values or colors.
]]
local function SafeLerp(a: number | Color3, b: number | Color3, t: number)
    if a == nil or t >= 1 then
        return b
    elseif b == nil or t <= 0 then
        return a
    end

    if typeof(a) == "Color3" and typeof(b) == "Color3" then
        local it = 1 - t

        return Color3.new(
            (a.R ^ 2 * it + b.R ^ 2 * t) ^ 0.5,
            (a.G ^ 2 * it + b.G ^ 2 * t) ^ 0.5,
            (a.B ^ 2 * it + b.B ^ 2 * t) ^ 0.5
        )
    end

    return (a :: number) * (1 - t) + (b :: number) * t
end

-- Numbers

--[[
    PercentBetween(num: number, min: number, max: number): number

    Calculates the percentage a number is between two other numbers.
]]
local function PercentBetween(num: number, min: number, max: number): number
    return (max - min) == 0 and 1 or math.clamp((num - min) / (max - min), 0, 1)
end

--[[
    Round(num: number, grid: number, offset: number?): number

    Rounds a number to the nearest grid value with optional offset.
]]
local function Round(num: number, grid: number, offset: number?): number
    return math.floor(num / grid + (offset or 0.5)) * grid
end

--[[
    RoundNumber(x: number): number

    Rounds a number to the nearest integer.
]]
local function RoundNumber(x: number): number
    return if x >= 0 then math.floor(x + 0.5) else math.ceil(x - 0.5)
end

--[[
    Map(value: number, inMin: number, inMax: number, outMin: number, outMax: number): number

    Maps a value from one range to another.
]]
local function Map(value: number, inMin: number, inMax: number, outMin: number, outMax: number): number
	local mapped = math.map(value, inMin, inMax, outMin, outMax);

	return math.clamp(mapped, math.min(outMin, outMax), math.max(outMin, outMax));
end

--[[
    Lerp(a: number, b: number, t: number): number

    Linearly interpolates between two numbers.
]]
local function Lerp(a: number, b: number, t: number): number
    return a * (1 - t) + b * t
end

--[[
    SmoothLerp(a: number, b: number, t: number): number

    Smoothly interpolates between two numbers.
]]
local function SmoothLerp(a: number, b: number, t: number): number
    return if t < 0.001 then a elseif t > 0.999 then b else Lerp(a, b, (1 - math.cos(t * PI)) / 2)
end

--[[
    LerpTowards(n: number, g: number, t: number): number

    Linearly interpolates towards a target number with a given step size.
]]
local function LerpTowards(n: number, g: number, t: number): number
    if n < g then
        return math.clamp(n + t, n, g)
    else
        return math.clamp(n - t, g, n)
    end
end

--[[
    Wrap(num: number, min: number, max: number): number

    Wraps a number within a range.
]]
local function Wrap(num: number, min: number, max: number): number
    return min + (num - min) % (max - min)
end

--[[
    WrapIndex(num: number, length: number): number

    Wraps an index within a given length.
]]
local function WrapIndex(num: number, length: number): number
    return Wrap(num, 1, length + 1)
end

--[[
    Cubic_Interpolate(v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, x: number): Vector3

    Performs cubic interpolation between four vectors.
]]
local function Cubic_Interpolate(v0: Vector3, v1: Vector3, v2: Vector3, v3: Vector3, x: number): Vector3
    local P = (v3 - v2) - (v0 - v1)
    local Q = (v0 - v1) - P
    local R = v2 - v0
    local S = v1

    return P * x ^ 3 + Q * x ^ 2 + R * x + S
end

-- Vectors

--[[
    SlerpVector(a: Vector3, b: Vector3, t: number): Vector3

    Spherically interpolates between two vectors.
]]
local function SlerpVector(a: Vector3, b: Vector3, t: number): Vector3
    return (CFrame.lookAt(VECTOR3_ZERO, a):Lerp(CFrame.lookAt(VECTOR3_ZERO, b), t)).LookVector
end

-- Color3

--[[
    LerpColor3(a: Color3, b: Color3, t: number): Color3

    Linearly interpolates between two colors.
]]
local function LerpColor3(a: Color3, b: Color3, t: number): Color3
    local it = 1 - t

    return Color3.new(
        (a.R ^ 2 * it + b.R ^ 2 * t) ^ 0.5,
        (a.G ^ 2 * it + b.G ^ 2 * t) ^ 0.5,
        (a.B ^ 2 * it + b.B ^ 2 * t) ^ 0.5
    )
end

-- Other

--[[
    InPart(part: BasePart, pos: Vector3, sizemult: number): boolean

    Checks if a position is within the bounding box of a part.
]]
local function InPart(part: BasePart, pos: Vector3, sizemult: number?): boolean
    local rel = part.CFrame:PointToObjectSpace(pos)
    local size = part.Size * (sizemult or 1)
    size /= 2

    return math.abs(rel.X) <= size.X and math.abs(rel.Y) <= size.Y and math.abs(rel.Z) <= size.Z
end

--[[
    ReflectVector(vector: Vector3, normal: Vector3): Vector3

    Reflects a vector off a surface with the given normal.
]]
local function ReflectVector(vector: Vector3, normal: Vector3): Vector3
    local projection = (vector:Dot(normal) / normal.Magnitude ^ 2) * normal
    local reflection = vector - 2 * projection
    return reflection
end

--joint pivot, end point, length 1, length 2
--[[
    IK(a: Vector3, b: Vector3, l1: number, l2: number): (CFrame, number, number)

    Solves inverse kinematics for a two-bone chain.
]]
local function IK(a: Vector3, b: Vector3, l1: number, l2: number): (CFrame, number, number)
    local aToB = CFrame.lookAt(a, b)
    local aDistB = (a - b).Magnitude
    if aDistB >= l1 + l2 then
        return aToB, 0, 0
    end

    if aDistB < (math.max(l1, l2) - math.min(l1, l2)) then
        return aToB, 0, PI
    end

    b = aToB:PointToObjectSpace(b)

    local bZ = b.Z
    local x = (bZ ^ 2 - l2 ^ 2 + l1 ^ 2) / (2 * bZ)
    local y = math.sqrt(1 - (x / l1) ^ 2) * l1
    local a1 = -math.asin(y / ((x ^ 2 + y ^ 2) ^ 0.5))
    local a2 = if x < bZ
        then -PI + math.asin(-y / (((bZ - x) ^ 2 + y ^ 2) ^ 0.5))
        else -math.asin(-y / (((bZ - x) ^ 2 + y ^ 2) ^ 0.5))

    return aToB, a1, a2 - a1
end


--[[
    Vector3ToPixel(position: Vector3, camera: Camera, reference: Frame): (number, number)

    Converts a world position to screen coordinates relative to a UI reference frame.
]]
local function Vector3ToPixel(position: Vector3, camera: Camera, reference: Frame): (number, number)
    local screen_width = reference.AbsoluteSize.X
    local screen_height = reference.AbsoluteSize.Y
    local point = (camera.CFrame * CFrame.Angles(0, 0, -camera:GetRoll())):Inverse() * position
    local fovMult = 1 / math.tan(math.rad(camera.FieldOfView) / 2)
    local x = screen_width / 2 * (1 + point.X / -point.Z * fovMult * screen_height / screen_width)
    local y = screen_height / 2 * (1 + point.Y / -point.Z * fovMult)
    if point.Z > 0 then
        x = 20000
        y = 20000
    end

    return x, screen_height - y - 36
end


--[[
    LerpAngle(
        a: number,
        b: number,
        t: number
    ): number

    Linearly interpolates between two angles in degrees.
]]
local function LerpAngle(
    a: number,
    b: number,
    t: number
): number
    local ret

    if a - b < 180 then
        ret = a + (b - a) * t
    else
        ret = a + (360 + b - a) * t
    end

    return (ret - 180) % 360 - 180
end


--[[
    LerpRadAngle(a1: number, a2: number, percent: number): number

    Linearly interpolates between two angles in radians.
]]
local function LerpRadAngle(a1: number, a2: number, percent: number): number
    a1 = math.deg(a1)
    a2 = math.deg(a2)
    local difference = math.abs(a2 - a1)
    if difference > 180 then
        if a2 > a1 then
            a1 += 360
        else
            a2 += 360
        end
    end
    a1 = math.rad(a1)
    a2 = math.rad(a2)
    return Wrap(Lerp(a1, a2, percent), 0, TAU)
end


--[[
    LerpTowardsAngle(a1: number, a2: number, t: number): number

    Linearly interpolates towards a target angle with a given step size.
]]
local function LerpTowardsAngle(a1: number, a2: number, t: number): number
    local dist = math.abs(a2 - a1)
    if dist > 180 then
        if a1 > a2 then
            a1 += 360
        else
            a2 += 360
        end
    end
    return LerpTowards(a1, a2, t)
end


--[[
    LerpAngle2(a1: number, a2: number, percent: number): number

    Linearly interpolates between two angles in degrees with adjusted range.
]]
local function LerpAngle2(a1: number, a2: number, percent: number): number
    a1 += 180
    a2 += 180
    local difference = math.abs(a2 - a1)
    if difference > 180 then
        if a2 > a1 then
            a2 -= 360
        else
            a1 -= 360
        end
    end
    a1 = (a1 - 180)
    a2 = (a2 - 180)
    return Wrap(Lerp(a1, a2, percent), -180, 180)
end


--[[
    AngleDistance(a1: number, a2: number): number

    Calculates the shortest angular distance between two angles in degrees.
]]
local function AngleDistance(a1: number, a2: number): number
    a1 = math.deg(a1)
    a2 = math.deg(a2)
    local difference = math.abs(a2 - a1)
    if difference > 180 then
        if a1 > a2 then
            a2 += 360
        else
            a1 += 360
        end
    end
    return math.rad(a1 - a2)
end


--[[
    InterpolateCFrame(CF1: CFrame, CF2: CFrame, percent: number): CFrame

    Interpolates between two CFrames.
]]
local function InterpolateCFrame(CF1: CFrame, CF2: CFrame, percent: number): CFrame
    return if percent < 0.001 then CF1 elseif percent > 0.999 then CF2 else CF1:Lerp(CF2, percent)
end


return {
    GetWeighedRandom = GetWeighedRandom,

    SafeLerp = SafeLerp,

    -- Numbers
    FrameDelta = FrameDelta,

    PercentBetween = PercentBetween,
    Round = Round,
    RoundNumber = RoundNumber,

    Map = Map,

    Smooth = Smooth,
    Lerp = Lerp,
    SmoothLerp = SmoothLerp,
    LerpTowards = LerpTowards,

    Wrap = Wrap,
    WrapIndex = WrapIndex,

    Cubic_Interpolate = Cubic_Interpolate,

    -- Angles
    LerpAngle = LerpAngle,
    LerpAngle2 = LerpAngle2,
    LerpRadAngle = LerpRadAngle,
    LerpTowardsAngle = LerpTowardsAngle,

    AngleDistance = AngleDistance,

    -- Vectors
    RandomizeVector = RandomizeVector,
    SlerpVector = SlerpVector,
    ReflectVector = ReflectVector,
    IK = IK,

    -- Color3
    LerpColor3 = LerpColor3,

    -- Other
    InPart = InPart,
    Vector3ToPixel = Vector3ToPixel,

    -- CFrame
    InterpolateCFrame = InterpolateCFrame,
}
